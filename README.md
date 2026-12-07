# working-notes

A Claude Code plugin that lets the agent keep working notes: what it learns while it works on
a task, in any repo, so the repo's instructions and code can be improved from it later. It
bundles two skills and one hook script:

| Piece | Does |
|---|---|
| [`observation-log`](skills/observation-log/SKILL.md) | Logs problems, opportunities and lessons the agent noticed, one file each, to `.observations/` |
| [`observation-review`](skills/observation-review/SKILL.md) | Works through the log in a batch and fixes causes, docs by rewriting, not appending |
| [`hooks/working-notes.sh`](hooks/working-notes.sh) | Loads `observation-log` at session start, and sweeps each turn |

It generalizes the AX testing ideas in
[Novia-RDI-Seafaring/ax-testing](https://github.com/Novia-RDI-Seafaring/ax-testing/tree/main)
into a plugin that works in any repo.

## Install

Once per machine. Clone the repo and add it as a marketplace from inside the clone:

```sh
git clone https://github.com/NoviaIntSysGroup/claude-working-notes
cd claude-working-notes
claude plugin marketplace add "$PWD"
claude plugin install working-notes@working-notes
claude plugin disable working-notes@working-notes
```

The last line keeps it off by default, so it runs only in the repos you turn it on in.

## Update

Claude Code runs a copy of the plugin made at install, stored under its version, not the clone
itself. So a change reaches your repos only after you refresh that copy, from inside the clone:

```sh
git pull
claude plugin marketplace update working-notes
claude plugin update working-notes@working-notes
```

Then start a new session, or `/clear` a running one: the hook loads the skill at session start,
so a session already open keeps the old text.

To publish a change, bump `version` in `.claude-plugin/plugin.json` in the same commit, then
push. With the version unchanged, the update can keep the old copy.

## Turn it on in a repo

Add this to the repo's `.claude/settings.local.json` (personal, not committed):

```json
{ "enabledPlugins": { "working-notes@working-notes": true } }
```

Put it in `.claude/settings.json` instead to turn it on for everyone working in that repo. To
have it on everywhere, skip the `disable` step at install, or run
`claude plugin enable working-notes@working-notes`.

## What it writes

Everything goes in `.observations/` at the repo root, which the hook adds to
`.git/info/exclude`, so no repo needs a `.gitignore` change:

```
.observations/
  <utc>--<subject>--<kind>.md     new entries, waiting for review
  applied/                        entries a review acted on
  dismissed/                      entries a review found needed no change
```

Every reply ends with an `Observations: <what was logged, or nothing>` line; when it is
missing, the hook stops the turn once and asks the agent to sweep it.

To review, ask the agent to work through the observations; it follows `observation-review`.

## Tailoring it to a repo

The plugin needs nothing from a repo, and reads the repo's own instructions for the rest:

- **Architecture rules** in its AGENTS.md or CLAUDE.md: code that breaks them is logged.
- **Writing rules** for its docs come before `observation-review`'s own.

## Why it works this way

Agents learn things the instructions do not say: a rule that misled them, code that took a
workaround, a fact they had to work out. There are three ways to keep that:

| Mechanism | When knowledge is captured | Cost |
|---|---|---|
| Online observation capture | During ordinary task execution | Very low marginal cost |
| End-of-trajectory distillation | By the executing agent, before it finishes | Reuses the context it already holds |
| Retrospective trajectory mining | By another agent, after execution | Retrieves and reprocesses old context |

The executing agent already knows the task, the decisions it made, what was hard, and what the
results meant. While that is still in its context, a short structured record costs little. A
later agent reconstructing the same from a transcript pays for all of it again, and still
guesses at what mattered. So the plugin uses the first two, and reviews the log instead of
mining transcripts:

- **Online capture.** On any signal the agent writes one entry with `observation-log`, then
  keeps working.
- **Distillation, per turn.** The Stop hook stops each turn once, unless its reply already
  ends with an `Observations:` line, and asks the agent to sweep the turn, and what it made
  clear about earlier turns, for anything it did not log. Per turn, not per session: sessions
  rarely end cleanly, and compaction drops the detail first.
- **Review, not mining.** `observation-review` works on the log, so it spends its effort
  checking claims against the code and finding shared causes, not re-reading old sessions.

Design choices:

- **Logging never fixes.** Patching a doc on the spot grows it one special case at a time.
  Capture and fix are separate; the fix is made in a batch, at the cause, by rewriting.
- **Recurrence is evidence.** An entry is logged even when it is already logged; how often a
  problem recurs is what the review weighs.
- **The file name is the index.** `<utc>--<subject>--<kind>.md`, so `ls` sorts and groups.
- **Hints wait.** `memory` and `opportunity` entries are acted on only when they recur or
  cluster; until then they stay in the log.
- **The archives are the test set.** Applied and dismissed entries are kept, so the logger can
  be judged against what proved worth logging.
- **Not Claude Code's memory.** Memory helps one agent recall; an entry is a request to fix
  the repo, so a lesson worth keeping ends up in the instructions every agent reads.

## Open ideas

- The sweep fires on every turn, quiet ones too, since feedback often arrives in a turn with no
  tool calls. It asks an open question rather than pointing at counted events, so the agent
  looks across the task instead of at one turn's calls; whether that misses what a measured
  prompt would catch is for the archives to show.
- Mining still has a role as an occasional audit: sample transcripts to find what the logger
  missed, as a measure of its recall rather than as the main source.
- Entries about the plugin itself (`working-notes › …`) are spread across repos; a review
  that gathers them from every repo would improve the plugin from its own output.
