// Model list assembly: merges the Nix-declared models with what the engine
// reports (llama cache/temp models from /v1/models, ollama from /api/tags).

package main

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
)

type richModel struct {
	id        string
	nickname  string
	ctx       int
	target    string
	moe       bool
	ref       string
	declared  bool
	state     State
}

func stateFromStatus(status, source string, known map[string]bool, id string) State {
	switch status {
	case "loaded":
		return StRunning
	case "loading", "downloading":
		return StLoading
	case "incomplete":
		return StPartial
	}
	if source == "cache" {
		return StInstalled
	}
	if known[id] {
		return StInstalled
	}
	return StMissing
}

// tempModel records metadata for models added at runtime (read-only now that
// there is no interactive editor; entries still surface in `jai models`).
type tempModel struct {
	ID       string `json:"id"`
	Ref      string `json:"ref"`
	Nickname string `json:"nickname"`
	Ctx      int    `json:"ctx"`
	Backend  string `json:"backend"`
}

func tempPath() string {
	return filepath.Join(filepath.Dir(statePath()), "temp.json")
}

func tempModels() map[string]tempModel {
	m := map[string]tempModel{}
	if b, err := os.ReadFile(tempPath()); err == nil {
		_ = json.Unmarshal(b, &m)
	}
	return m
}

// splitRepoTag splits "org/repo:TAG" into its repo and tag parts.
func splitRepoTag(ref string) (repo, tag string) {
	if i := strings.LastIndex(ref, ":"); i >= 0 {
		return ref[:i], ref[i+1:]
	}
	return ref, ""
}

// normTag lets "UD-Q4_K_XL" match the router's "Q4_K_XL" cache tags.
func normTag(tag string) string {
	return strings.TrimPrefix(strings.ToUpper(tag), "UD-")
}

func richModels(c Config) ([]richModel, error) {
	known := readState()
	tmps := tempModels()

	if c.Backend == "llama" {
		// The GPU router and the CPU sidecar are separate endpoints; query
		// both and pick the right one per model target. A down sidecar must
		// not hide the GPU models (and vice versa).
		portModels := func(p int) (map[string]richModel, map[string]bool, bool) {
			byID := map[string]richModel{}
			cachedKeys := map[string]bool{}
			var t openAIModels
			if err := getJSON(host(p)+"/v1/models", &t); err != nil {
				return byID, cachedKeys, false
			}
			for _, x := range t.Data {
				byID[x.ID] = richModel{
					id:       x.ID,
					nickname: x.ID,
					ref:      x.ID,
					state:    stateFromStatus(x.Status.Value, x.Source, known, x.ID),
				}
				if repo, tag := splitRepoTag(x.ID); strings.Contains(repo, "/") {
					cachedKeys[repo+":"+normTag(tag)] = true
				}
			}
			return byID, cachedKeys, true
		}
		gpuByID, gpuCached, gpuOK := portModels(c.Port)
		cpuByID, cpuCached, cpuOK := portModels(c.CpuPort)
		if !gpuOK && !cpuOK {
			return nil, fmt.Errorf("llama servers offline on :%d and :%d", c.Port, c.CpuPort)
		}
		declaredRepos := map[string]bool{}
		for _, m := range c.Models {
			repo, _ := splitRepoTag(strings.TrimPrefix(m.Source, "hf.co/"))
			declaredRepos[repo] = true
		}
		var list []richModel
		for _, m := range c.Models {
			id := m.Nickname
			ref := strings.TrimPrefix(m.Source, "hf.co/")
			repo, tag := splitRepoTag(ref)
			dm := richModel{
				id:       id,
				nickname: m.Nickname,
				ctx:      m.NumCtx,
				target:   m.Target,
				moe:      m.Moe,
				ref:      ref,
				declared: true,
				state:    StMissing,
			}
			byID, cached := gpuByID, gpuCached
			if m.Target == "cpu" {
				byID, cached = cpuByID, cpuCached
			}
			if x, ok := byID[id]; ok {
				dm.state = x.state
				delete(byID, id)
			}
			// A cache entry for the declared source only appears when the
			// files are in that endpoint's HF cache, so it means installed.
			if dm.state == StMissing && cached[repo+":"+normTag(tag)] {
				dm.state = StInstalled
			}
			if dm.state == StMissing && known[id] {
				dm.state = StInstalled
			}
			list = append(list, dm)
		}
		var extras []richModel
		addExtras := func(byID map[string]richModel) {
			for id, x := range byID {
				if repo, _ := splitRepoTag(id); declaredRepos[repo] {
					continue // cache entry behind a declared preset alias
				}
				if tm, ok := tmps[id]; ok {
					x.nickname = tm.Nickname
					x.ctx = tm.Ctx
					x.ref = tm.Ref
				}
				extras = append(extras, x)
			}
		}
		addExtras(gpuByID)
		addExtras(cpuByID)
		sort.Slice(extras, func(i, j int) bool { return extras[i].id < extras[j].id })
		list = append(list, extras...)
		return list, nil
	}

	tags, err := ollamaNames(c.Port)
	if err != nil {
		return nil, err
	}
	if cpu, err := ollamaNames(c.CpuPort); err == nil {
		for k := range cpu {
			tags[k] = true
		}
	}
	running := map[string]bool{}
	if ps, err := getPS(c.Port); err == nil {
		for _, x := range ps.Models {
			running[x.Name] = true
		}
	}
	if ps, err := getPS(c.CpuPort); err == nil {
		for _, x := range ps.Models {
			running[x.Name] = true
		}
	}
	var list []richModel
	for _, m := range c.Models {
		id := m.Nickname + ":latest"
		st := StMissing
		if tags[id] {
			st = StInstalled
		}
		if running[id] {
			st = StRunning
		}
		list = append(list, richModel{
			id:       id,
			nickname: m.Nickname,
			ctx:      m.NumCtx,
			target:   m.Target,
			moe:      m.Moe,
			ref:      m.Source,
			declared: true,
			state:    st,
		})
	}
	var extras []richModel
	for id, tm := range tmps {
		if tm.Backend != "ollama" {
			continue
		}
		st := StMissing
		if tags[id] {
			st = StInstalled
		}
		if running[id] {
			st = StRunning
		}
		extras = append(extras, richModel{id: id, nickname: tm.Nickname, ctx: tm.Ctx, ref: tm.Ref, state: st})
	}
	sort.Slice(extras, func(i, j int) bool { return extras[i].id < extras[j].id })
	list = append(list, extras...)
	return list, nil
}
