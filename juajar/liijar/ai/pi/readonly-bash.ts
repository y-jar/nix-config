// readonly-bash: an enforced read-only replacement for the built-in bash
// tool. Loaded only in the gemma-scout child via --extension, never in the
// parent session.
//
// The child's model can only run an allowlist of non-mutating commands;
// everything else is refused before execution. Commands run without a shell
// (execFile), so redirections, pipes and substitutions cannot happen at all.

import { execFile } from "node:child_process";
import { Type } from "typebox";

const ALLOWED: Record<string, true> = {
  git: true,
  rg: true,
  grep: true,
  find: true,
  ls: true,
  cat: true,
  head: true,
  tail: true,
  wc: true,
  stat: true,
  file: true,
  pwd: true,
};

// git can mutate; only these subcommands are read-only.
const GIT_SUB: Record<string, true> = {
  status: true,
  diff: true,
  log: true,
  show: true,
  "rev-parse": true,
  "ls-files": true,
};

const FIND_DENY = [
  "-delete",
  "-exec",
  "-execdir",
  "-ok",
  "-okdir",
  "-fprint",
  "-fprintf",
  "-fprint0",
  "-fls",
];

const DENY_META = /[|;&><`$]/;

function splitWords(input: string): string[] | null {
  const out: string[] = [];
  let cur = "";
  let started = false;
  let i = 0;
  while (i < input.length) {
    const c = input[i];
    if (c === "\\" && i + 1 < input.length) {
      cur += input[i + 1];
      started = true;
      i += 2;
      continue;
    }
    if (c === "'") {
      const end = input.indexOf("'", i + 1);
      if (end < 0) return null;
      cur += input.slice(i + 1, end);
      started = true;
      i = end + 1;
      continue;
    }
    if (c === '"') {
      const end = input.indexOf('"', i + 1);
      if (end < 0) return null;
      cur += input.slice(i + 1, end);
      started = true;
      i = end + 1;
      continue;
    }
    if (c === " " || c === "\t" || c === "\n") {
      if (started) {
        out.push(cur);
        cur = "";
        started = false;
      }
      i += 1;
      continue;
    }
    cur += c;
    started = true;
    i += 1;
  }
  if (started) out.push(cur);
  return out;
}

function denyReason(input: string): string | null {
  if (DENY_META.test(input)) {
    return "no pipes, redirections or substitutions";
  }
  const words = splitWords(input);
  if (!words || words.length === 0) return "could not parse command";
  const cmd = words[0];
  if (!ALLOWED[cmd]) return `command not allowed: ${cmd}`;
  if (cmd === "git") {
    let sub: string | undefined;
    for (const w of words.slice(1)) {
      if (w === "--" || w.startsWith("-")) continue;
      sub = w;
      break;
    }
    if (!sub || !GIT_SUB[sub]) return `git subcommand not allowed: ${sub ?? "(none)"}`;
  }
  if (cmd === "find") {
    for (const w of words) {
      if (FIND_DENY.includes(w)) return `find flag not allowed: ${w}`;
    }
  }
  for (const w of words.slice(1)) {
    if (/[*?[\]]/.test(w)) return `glob not allowed in arguments (${w}); use rg or find instead`;
  }
  return null;
}

export default function (pi: any) {
  pi.registerTool({
    name: "bash",
    label: "Bash (read-only)",
    description: [
      "Run a read-only shell command. Only non-mutating commands are allowed:",
      "git status/diff/log/show/rev-parse/ls-files, rg, grep, find (no -delete/-exec), ls, cat, head, tail, wc, stat, file, pwd.",
      "No pipes, redirections, substitutions or globs; writes and mutating commands are refused.",
    ].join(" "),
    parameters: Type.Object({
      command: Type.String({
        description: "The read-only command to run, e.g. `git status` or `rg -n foo src/`.",
      }),
    }),
    async execute(_toolCallId: any, params: any, _signal: any, _onUpdate: any, ctx: any) {
      const command = String(params?.command ?? "");
      const deny = denyReason(command);
      if (deny) {
        return {
          content: [
            {
              type: "text",
              text: `Refused (${deny}). Allowed read-only commands: git status/diff/log/show/rev-parse/ls-files, rg, grep, find (no -delete/-exec), ls, cat, head, tail, wc, stat, file, pwd.`,
            },
          ],
        };
      }
      const words = splitWords(command);
      if (!words) {
        return { content: [{ type: "text", text: "Refused: could not parse command." }] };
      }
      return await new Promise((resolve) => {
        execFile(
          words[0],
          words.slice(1),
          { cwd: ctx?.cwd, timeout: 30000, maxBuffer: 1024 * 1024, encoding: "utf8" },
          (error, stdout, stderr) => {
            const out = [String(stdout).trim(), String(stderr).trim()].filter(Boolean).join("\n");
            const text =
              out || (error ? `exit code ${(error as NodeJS.ErrnoException)?.code ?? "unknown"}` : "(no output)");
            resolve({ content: [{ type: "text", text }] });
          },
        );
      });
    },
  });
}
