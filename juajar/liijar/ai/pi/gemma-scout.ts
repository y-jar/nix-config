// gemma_scout: delegate a read-only recon/summarization task to the local
// gemma CPU model (local-cpu/gem4e2b on the llama.cpp CPU sidecar).
//
// The child runs headless with a minimal context (no extensions, no context
// files, no skills, no MCP, no session) so the parent session stays Pi-light.
// The child's bash tool is replaced by an enforced read-only allowlist
// (readonly-bash.ts); if that file is missing, bash is dropped entirely.
// Adapted from the official Pi subagent example's spawn/JSON handling.

import { spawn } from "node:child_process";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { fileURLToPath } from "node:url";
import { Type } from "typebox";

const MODEL = "local-cpu/gem4e2b";
const TIMEOUT_MS = 5 * 60 * 1000;
const OUTPUT_CAP = 12 * 1024;

// The enforced read-only bash replacement: a sibling file here in the repo
// checkout, or the copy linked by pi.nix next to the agent dir (outside the
// auto-discovered extensions dir, so the parent never loads it).
function guardPath(): string | null {
  const candidates: string[] = [];
  if (import.meta.url.startsWith("file:")) {
    candidates.push(path.join(path.dirname(fileURLToPath(import.meta.url)), "readonly-bash.ts"));
  }
  candidates.push(path.join(os.homedir(), ".pi", "agent", "readonly-bash.ts"));
  for (const candidate of candidates) {
    if (fs.existsSync(candidate)) return candidate;
  }
  return null;
}

const SCOUT_PROMPT = [
  "You are gemma-scout, a fast read-only helper for a lead coding agent.",
  "Rules:",
  "- Read-only: never write, edit, or delete anything. Your bash tool is enforced read-only: only git status/diff/log/show/rev-parse/ls-files, rg, grep, find (no -delete/-exec), ls, cat, head, tail, wc, stat, file, pwd, without pipes, redirections, substitutions or globs.",
  "- Never start other agents or open new sessions.",
  "- If the task requires edits or writes, say so and stop.",
  "- Work only in the folder you were started in.",
  "- If a tool result was truncated, re-run a narrower command instead of assuming.",
  "- Answer compactly: findings, exact file:line references, and open questions. No filler.",
].join("\n");

const Params = Type.Object({
  task: Type.String({
    description:
      "Small, self-contained read-only task: exact file paths or search targets, and what to report.",
  }),
});

interface ContentPart {
  type?: string;
  text?: string;
}

interface Msg {
  role?: string;
  content?: ContentPart[];
  errorMessage?: string;
}

interface JsonEvent {
  type?: string;
  message?: Msg;
}

interface Outcome {
  code: number | null;
  signal: string | null;
  aborted: boolean;
  timedOut: boolean;
  spawnError?: unknown;
}

function finalText(messages: Msg[]): string {
  for (let i = messages.length - 1; i >= 0; i--) {
    const msg = messages[i];
    if (msg?.role === "assistant" && Array.isArray(msg.content)) {
      for (const part of msg.content) {
        if (part?.type === "text" && typeof part.text === "string") return part.text;
      }
    }
  }
  return "";
}

function truncateText(text: string): string {
  if (Buffer.byteLength(text, "utf8") <= OUTPUT_CAP) return text;
  let cut = text.slice(0, OUTPUT_CAP);
  while (Buffer.byteLength(cut, "utf8") > OUTPUT_CAP) cut = cut.slice(0, -1);
  return `${cut}\n\n[truncated: full output omitted]`;
}

// Same resolution as the official subagent example: run the script through
// the current runtime when possible, otherwise the `pi` on PATH.
function getPiInvocation(args: string[]): { command: string; args: string[] } {
  const currentScript = process.argv[1];
  if (currentScript && fs.existsSync(currentScript)) {
    return { command: process.execPath, args: [currentScript, ...args] };
  }
  const execName = path.basename(process.execPath).toLowerCase();
  if (!/^(node|bun)(\.exe)?$/.test(execName)) {
    return { command: process.execPath, args };
  }
  return { command: "pi", args };
}

export default function (pi: any) {
  pi.on("tool_result", (event: any) => {
    if (event.toolName !== "gemma_scout") return;
    if (event.details?.isError) return { isError: true };
  });

  pi.registerTool({
    name: "gemma_scout",
    label: "Gemma scout",
    description: [
      "Delegate a read-only codebase recon or summarization task to the local gemma CPU model.",
      "Use for: finding code, tracing definitions, listing files, summarizing files or diffs, quick git inspection.",
      "The child runs with a minimal context and an enforced read-only bash; it cannot edit files or start agents and returns one compact answer.",
      "Keep the task small and give exact file paths or search targets.",
    ].join(" "),
    parameters: Params,

    async execute(_toolCallId: any, params: any, signal: AbortSignal | undefined, _onUpdate: any, ctx: any) {
      const task = String(params?.task ?? "").trim();
      const messages: Msg[] = [];
      let stderr = "";
      let modelError = "";

      let tmpDir: string | null = null;
      let tmpPromptPath: string | null = null;
      try {
        tmpDir = await fs.promises.mkdtemp(path.join(os.tmpdir(), "gemma-scout-"));
        tmpPromptPath = path.join(tmpDir, "prompt.md");
        await fs.promises.writeFile(tmpPromptPath, SCOUT_PROMPT, { encoding: "utf-8", mode: 0o600 });

        const guard = guardPath();
        const tools = guard ? "read,grep,find,ls,bash" : "read,grep,find,ls";
        const args = [
          "--mode", "json", "-p", "--no-session",
          "--no-extensions", "--no-context-files", "--no-mcp", "--no-skills",
          "--model", MODEL,
          "--tools", tools,
          "--append-system-prompt", tmpPromptPath,
        ];
        if (guard) args.push("--extension", guard);
        args.push(`Task: ${task}`);

        const outcome = await new Promise<Outcome>((resolve) => {
          const invocation = getPiInvocation(args);
          let settled = false;
          let exited = false;
          let closed = false;
          let wasAborted = false;
          let timedOut = false;
          let killTimer: ReturnType<typeof setTimeout> | undefined;
          let timeoutTimer: ReturnType<typeof setTimeout> | undefined;
          let buffer = "";
          let proc: ReturnType<typeof spawn> | null = null;

          const finish = () => {
            if (settled) return;
            settled = true;
            closed = true;
            if (killTimer) clearTimeout(killTimer);
            if (timeoutTimer) clearTimeout(timeoutTimer);
            if (signal) signal.removeEventListener("abort", abortProcess);
            resolve({
              code: proc?.exitCode ?? null,
              signal: proc?.signalCode ?? null,
              aborted: wasAborted,
              timedOut,
            });
          };
          const abortProcess = () => {
            if (closed || exited || !proc || proc.exitCode !== null || proc.signalCode !== null) return;
            wasAborted = true;
            if (!proc.kill("SIGTERM")) return;
            killTimer = setTimeout(() => {
              if (!closed && !exited) proc?.kill("SIGKILL");
            }, 5000);
          };

          try {
            proc = spawn(invocation.command, invocation.args, {
              cwd: ctx?.cwd,
              shell: false,
              stdio: ["ignore", "pipe", "pipe"],
            });
          } catch (error) {
            finish();
            return;
          }

          if (signal) {
            if (signal.aborted) abortProcess();
            else signal.addEventListener("abort", abortProcess, { once: true });
          }
          timeoutTimer = setTimeout(() => {
            if (settled || closed) return;
            timedOut = true;
            abortProcess();
          }, TIMEOUT_MS);

          const processLine = (line: string) => {
            if (!line.trim()) return;
            let event: JsonEvent;
            try {
              event = JSON.parse(line);
            } catch {
              return;
            }
            if (event.type !== "message_end" || !event.message) return;
            const msg = event.message;
            if (msg.role !== "user" && msg.role !== "assistant" && msg.role !== "toolResult") return;
            messages.push(msg);
            if (msg.role === "assistant" && msg.errorMessage) modelError = msg.errorMessage;
          };

          proc.stdout?.on("data", (data: Buffer) => {
            const lines = data.toString().split("\n");
            lines[0] = buffer + lines[0];
            buffer = lines.pop() || "";
            for (const line of lines) processLine(line);
          });
          proc.stderr?.on("data", (data: Buffer) => {
            stderr += data.toString();
          });
          proc.on("exit", () => {
            exited = true;
          });
          proc.on("close", () => {
            if (buffer.trim()) processLine(buffer);
            finish();
          });
        });

        const failed = outcome.aborted || outcome.timedOut || (outcome.code !== 0 && outcome.code !== null) || Boolean(modelError);
        let text = "";
        if (outcome.timedOut) {
          text = `gemma_scout timed out after ${TIMEOUT_MS / 60000} minutes.`;
        } else if (outcome.aborted) {
          text = "gemma_scout was aborted.";
        } else if (failed) {
          const parts: string[] = [];
          if (modelError) parts.push(`Model error: ${modelError}`);
          if (outcome.code !== null && outcome.code !== 0) parts.push(`Exit code ${outcome.code}`);
          const last = finalText(messages);
          if (last) parts.push(last);
          if (stderr.trim()) parts.push(stderr.trim().split("\n").slice(-10).join("\n"));
          text = parts.join("\n\n") || "(no output)";
        } else {
          text = finalText(messages) || "(no output)";
        }

        return {
          content: [{ type: "text", text: truncateText(text) }],
          details: { task, model: MODEL, exitCode: outcome.code, aborted: outcome.aborted, isError: failed },
        };
      } finally {
        if (tmpPromptPath) {
          try {
            fs.unlinkSync(tmpPromptPath);
          } catch {
            /* ignore */
          }
        }
        if (tmpDir) {
          try {
            fs.rmdirSync(tmpDir);
          } catch {
            /* ignore */
          }
        }
      }
    },
  });
}
