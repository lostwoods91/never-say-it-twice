# never-say-it-twice

A Claude Code plugin that gives Claude a project memory. It keeps what was agreed and why, ends rules when they stop applying, brings a rule up only where it belongs, learns from failures, keeps the instructions short and clean, and blocks a rule that keeps getting broken.

> **Status: work in progress.** This README grows phase by phase; [ROADMAP.md](ROADMAP.md) has the design and the plan.

## Install

From Claude Code:

```
/plugin marketplace add loris-demarchi/never-say-it-twice
/plugin install never-say-it-twice@never-say-it-twice
```

To try it from a clone, without installing:

```bash
claude --plugin-dir /full/path/to/never-say-it-twice/solution
```

Use a full path: with a relative one, Claude Code loads no hooks once it starts in another folder.

## Requirements

- Claude Code.
- `bash` and the standard tools `awk`, `sed`, `grep` and `git`:
  - macOS: the bash 3.2 and awk that come with the system are enough;
  - Linux;
  - Windows: Git Bash, which Claude Code uses for hooks.
- Nothing else: no `jq`, `node` or `python`.

The plugin makes **no network calls and no model calls of its own**. Its hooks are small bash scripts that run locally.

## How it remembers

*Coming in phase 1.*

## What it writes, and where

*Coming in phase 2.* Everything it keeps stays inside your project, in files you can read and review in `git diff`.

## Development

- `bash tests/run.sh` runs the tests that need no Claude: the JSON readers on every awk found, and the hook dispatcher. GitHub Actions runs them on Linux, macOS (with its own bash 3.2 and awk) and Windows (Git Bash) on every push to main.
- `bash tests/time-hooks.sh [project]` times the hooks on this machine. Given a project folder, it also times `git ls-files` there.
- `bash tests/spike/run-spike.sh` checks the hook plumbing with a real, signed-in Claude in a throwaway project. It runs two short sessions on your usage.
- `NSIT_DEBUG_LOG=<folder>` makes the hooks save every raw payload into that folder. Payloads can hold anything Claude saw, so use it only in throwaway projects and delete the folder afterwards.
