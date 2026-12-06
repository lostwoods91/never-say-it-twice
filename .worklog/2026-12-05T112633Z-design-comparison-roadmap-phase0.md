# Design comparison, roadmap and phase 0 spikes

## Their words

> ultracode
>
> before we start building anything I'd like to look at a few different ways of designing this plugin, so I can pick one.
> first read the repo: README.md and the docs it links, CLAUDE.md, and the other stuff.
> keep in mind the judges will run the plugin on a project we've never seen, probably on Mac or Linux, with nothing else loaded.
> I work on Windows and I'll test it with try-plugin from Git Bash on one of my Unreal projects, so hooks have to work on both.
> then explore two or three really different approaches with separate agents, then have them criticise each other.
> for each one I'd like to know:
> - how it handles the six jobs, with a concrete example
> - what it saves and where
> - what could go wrong (secrets, files that keep growing, blocks, slowness, expensiveness...)
> - how easy it is to test with try-plugin and to show in a short video
> at the end give me a comparison table and tell me which one you'd pick and why.
> don't write any code yet, we'll do it later together.

> some thoughts:
>
> * not sure what the 32-38h estimate means, but testing and tuning will take most of the time. let's get a minimal version of all six jobs working first, then improve
> * how do we parse hook json without jq/node/python? add a spike for that
> * capture is the biggest risk, move it right after the spike
> * warn instead of blocking for prompts with tokens and contradictions, false positives would hurt with the judges
>
> what do you think? let's update the plan accordingly.

> On selected text: "the Stop backstop." also count how often it fires when there was nothing to remember
> On selected text: "about 10 claude -p runs per cue phrase on a small fixture repo" cap these to 5-6 phrases x 5 runs each, more only if results are unclear
> On selected text: "denying the exact failing form;" test it with failures that are just flaky
> On selected text: "The README" write the readme a bit at each phase, and let's record a first video monday evening so tuesday has some margin

> add one more extension at phase 3: team vs personal rules.
> team decisions go in the committed files like now, but personal preferences ("I prefer...", "for me...") go in CLAUDE.local.md, which isn't committed.
> adding the plugin to the project's .claude/settings.json, so teammates get asked to install it, would be great

> On selected text: "team versus personal rules (an extension)" move to the end of the improvement list. the share skill goes last, drop it if we're short on time

> before starting coding, write the plan as ROADMAP.md in the repo root.
> phases with checkboxes and a clear "done when" for each
> no client project names or personal stuff in it, the repo is public.
> then work one phase at a time: when a phase is done, tick the boxes, update the roadmap if something changed, and stop so I can test it before we go on

## What I did

- **Research.** I read the repo: the README spec, CLAUDE.md, `try-plugin`, `check`, the plugin and marketplace manifests. A docs helper agent read the Claude Code docs on plugins, hooks, memory and skills, and reported the facts with their sources. A web helper agent read the five Proxify guide pages and summarised them.
- **Three designs.** Three planning agents each designed one approach against the same six scenarios: A, native files that Claude curates; B, a rule ledger with a hook engine; C, a second model as librarian. Each then criticised the other two. All three said they would bet on an A-based hybrid.
- **The plan.** I wrote the comparison table and recommended "A+", A with the best of B and C. I revised the plan through these rounds of feedback:
  - phases instead of hours;
  - a JSON-parsing spike;
  - capture moved right after the spikes;
  - warn instead of block, except three cases;
  - false fires of the backstop measured;
  - capture runs capped at 5–6 phrases × 5;
  - flaky-failure tests;
  - the README written per phase and a first video on Monday evening;
  - team vs personal rules, with the share skill last.
- **Roadmap.** After approval I wrote `ROADMAP.md`, with no client names or personal details.
- **Phase 0, the plugin.**
  - A hooks file.
  - A bash dispatcher, `bin/nsit`.
  - Two JSON readers: tier 1 with bash regex, tier 2 with awk.
  - A spike mode that answers magic words with code words.
- **Phase 0, the tests.** About 100 fixture checks across gawk's modes, a timing script, and a spike runner for a signed-in shell.
- **The nested Claude.** I tried to run the spike sessions with a nested `claude -p`. It couldn't sign in from inside the desktop app, so I stopped there and left those questions to the spike runner. The hooks still fired and gave real payload shapes; I deleted those logs afterwards.
- **Measurements.** About 25 ms per hook call in Git Bash. The builtin `read` is slow on large payloads, so large hooks read with `cat`.
- **Paperwork.** I recorded the answers and changes in the roadmap, added `.gitattributes` for LF endings, and replaced the challenge brief in README.md with a first draft.
- **Checks.** `./check` passes, apart from the work-log warning that this entry fixes.

## Files changed

- `ROADMAP.md` (new)
- `README.md` (the challenge brief, replaced by a draft)
- `.gitattributes` (new)
- `solution/hooks/hooks.json`, `solution/bin/nsit`, `solution/lib/json.sh`, `solution/lib/json.awk`, `solution/lib/spike.sh` (new)
- `tests/run.sh`, `tests/time-hooks.sh`, `tests/spike/run-spike.sh` (new)
- `tests/fixtures/hooks/` (9 new JSON fixtures)

## Where it stands

**Phase 0 is done on my side; it is waiting for them.** Six 0a questions need a real Claude run, from a shell where `claude` is signed in: `bash tests/spike/run-spike.sh`. The Unreal timing needs `bash tests/time-hooks.sh <project>`. Nothing is committed yet. I'm waiting for their test results and their OK on a commit.
