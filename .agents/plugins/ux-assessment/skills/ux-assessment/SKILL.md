---
name: ux-assessment
description: Test an iOS app with simulated users before real people try it — recon, a short quiz, 3–7 personas played by subagents on the iOS Simulator through XcodeBuildMCP, triage and a UX report. Use when the user asks to run a UX assessment, usability test, simulated-user or persona test of their iOS app, or invokes /ux-assessment. Also runs unattended (claude -p).
---

# ux-assessment (M3)

Plugin root = two directories above this skill's base directory; call it `$PLUGIN`.
`$PLUGIN` is a placeholder: write the absolute path in its place in every command; it is not a
shell variable (PowerShell would expand it to nothing).
The helper scripts in `$PLUGIN/driver/` need Node.js 20 or later and the `yaml` package. When
`$PLUGIN/node_modules/yaml` is missing, install the plugin's dependencies once in `$PLUGIN`. If
that fails, stop and show the user the error. This holds in unattended mode too.

**iOS Simulator, not a browser.** This copy tests a native iOS app on the iOS Simulator through
XcodeBuildMCP, the MCP server the project's instructions name for building, running and checking
the app. There is no browser, no app URL and no harness server. Where the steps below once used the
browser harness, they now use XcodeBuildMCP (for simulator housekeeping it lacks, such as copying or
deleting a simulator, use the system's simulator tools), and the persona and verifier agents
keep their own step log, because nothing else records it. Check first that XcodeBuildMCP's tools
are available, including its UI automation tools (screenshot, UI snapshot, tap, swipe, type); if
they are not, stop and tell the user to enable them.

The steps below use Claude Code agents, questions and the plugin's agent types.

Pipeline: **state → app → recon → pack → intake → harness config → personas → plan → run
(parallel) → triage → decide → report → labels.** Knowledge files:
`$PLUGIN/knowledge/{intake,charter,personas,triage}.md`. Read
each one when its step comes, not all up front.

Talk to the user in **their** language, without UX vocabulary (SPEC §1). Internal files in English.
Everything lives in `<project>/.ux-assessment/` (the project = the current working directory).
Simulator tools are XcodeBuildMCP's; below they are named by what they do (build and run, screenshot,
tap, …), because the exact tool names depend on the installed XcodeBuildMCP version.

**The id rule.** Wherever you tell the user about a finding (a message, a question card, a report
section you write), write its id with its title: `F-03 · <title_local>`. `title_local` is the
title in the report language, from `findings.yaml` or the ledger; use `title` when a finding has
none. Never an id alone.

**Models per role** (SPEC D30). `node "$PLUGIN/driver/models.mjs" show <project>` prints the model
for each role from `.ux-assessment/config.yaml` (or the defaults) and prints warnings on stderr.
For each `ux-assessment:persona`, `verifier`, `recon`, `triage` and `decide` Agent call, pass `model` = that
role's `claude` line, and leave it out when it equals the agent's own model (persona and verifier
`sonnet`, recon, triage and decide `opus`). The Agent `model` parameter takes `sonnet`, `opus`, `haiku` or `fable`.
For any other value, including "the session model", leave it out and tell the user that the
agent's own model was used.

**Tokens** (SPEC D31). This copy has no token hook, so the per-role tokens in reports show as
"not measured"; the estimate before a run still works.

## Knowledge isolation — the rule that makes results worth anything

Personas are dispatched as `ux-assessment:persona` agents. They get **only** the briefing built
from `knowledge/personas.md` → "Briefing". Never put code, routes, component or button names, the
app-profile, the charter, hints, or other personas' results into a briefing. Scenario goals are in
user language ("make a short beat and keep it"), never UI language ("click Save"). Stop-before
labels and sample file names are persona-visible too: user language only. Never name a feature
("the built-in AI"), a limit or a safety rule in a briefing: limits are enforced by the harness
(`stop_before` `max`), and the persona learns of them from the STOP note, like a real user would.

## 0. State and mode

**Unattended** — decide first, before any question. It is on when any of these holds:
- the invocation arguments contain `unattended`;
- the user says they are away, or not to ask anything;
- AskUserQuestion is not among your tools (`claude -p` has none), or a call to it returns an error
  or no answer.

Once on, it stays on for the whole run. In unattended mode every "ask" below takes its
**recommended** answer and records it in the charter as `assumption (unattended)`; nothing else
changes unless a step says so. Unattended hard rules:
- The app must have exactly one app scheme, or the scheme must be in the arguments. Otherwise stop
  and say so. Only simulators, never a physical device.
- Never edit `.gitignore`. Never log in by hand (see step 6).
- The report starts with the assumption list (triage is told in step 9).

**State menu** (SPEC D20). No `.ux-assessment/` → full flow. It exists → ask:
**New run** (recommended; reuses app-profile, charter and personas if present — go to step 5) ·
**Label findings** (step 11) ·
**Verify fixes** (section V; only when some `runs/*/findings.yaml` exists) ·
**Re-run triage** on the last run (step 9) · **Start over** (redo
steps 2–6, overwriting app-profile, charter and personas; keep `runs/` and `feedback.md`) ·
**Show results** (the table of `node "$PLUGIN/driver/ledger.mjs" board <project>`; read
`$PLUGIN/skills/result/SKILL.md` and follow it) ·
**Decide** on the last run (read `$PLUGIN/skills/decide/SKILL.md` and follow it; only when some
`runs/*/findings.yaml` exists) ·
**Settings** (read `$PLUGIN/skills/settings/SKILL.md` and follow it).
Those three files hold the steps; `$PLUGIN` is already known, so skip their first paragraph.
Unattended: New run; Re-run triage when the arguments say `triage`; Verify fixes when they say
`verify`; Decide when they say `decide`; Show results when they say `result`. Label findings and
Settings need a person — say so and stop.

**Mode** (only when intake will run). From the arguments (`quick`, `guided`, `expert`), else ask:
**Guided** (recommended; six short rounds, 5–7 personas) · **Quick** (one or two cards, 3
personas) · **Expert** (I draft the charter, you edit it). Unattended: Guided, or Quick when the
arguments say `quick`.

**Run folder** (full flow, New run, Start over). Choose the run folder name now: the date part of
`node "$PLUGIN/driver/probe.mjs" now`, plus `-2`, `-3` if `runs/<date>` already exists. Write that
name as the only line of `<project>/.ux-assessment/active-run` (create `.ux-assessment/` first if
needed). In the full flow, do this at the start of step 2, once step 1 has confirmed the app is
running; New run and Start over already have the app confirmed, so they write it here. Step 8 uses
this folder. The token hook uses the file to assign this conversation and its
agents to the run. **Re-run triage:** write the existing run folder's name there before step 9, and delete that
run's `decisions.yaml`: the findings are about to change, and step 9b decides them again.

## 1. A running app

Find the app's Xcode project or workspace and its app scheme with XcodeBuildMCP. Ask which scheme
and which simulator device when there is more than one (recommended: the app scheme, and a current
iPhone simulator). Build it and run it on that simulator with XcodeBuildMCP, then take a screenshot
to confirm the app is on screen before going on. If the build fails, stop and show the user the
error. Note the scheme, the bundle id, the simulator's device type and runtime, and its id (the
**base simulator**): steps 2, 6, 8 and V use them. Unattended: the rules in step 0.

## 2. Recon

Dispatch `ux-assessment:recon` with: project root, the plugin root (`$PLUGIN`, absolute), output
`<project>/.ux-assessment/app-profile.md`, the depth, the scheme, bundle id and simulator device. Depth: Quick mode → `quick`; Guided and
Expert → `standard` (`deep` when the arguments say so). Model: the `claude recon` line of
`models.mjs show` (see "Models per role"). At quick depth, use its `quick depth` model when the line
shows one. Unattended follows its mode. Keep only its short summary in your context.

## 3. Pack

Read the app-profile's *Dimensions*, then `knowledge/charter.md` → "Choosing a pack", and write an
ad-hoc pack to `.ux-assessment/packs/<name>.md`, labelled *auto-generated, unreviewed*. When one
already exists from an earlier run, reuse it.

## 4. Intake

First tell the user in two sentences what this can and cannot find (`knowledge/charter.md`).
Then, by mode, using `knowledge/intake.md`:
- **Guided**: the six rounds, one AskUserQuestion card each. Round 1 asks for a product document
  (1.3) only when the project has none.
- **Quick**: the Quick subset (one or two cards).
- **Expert**: draft `.ux-assessment/charter.md` from recon, the pack and the intake defaults; tell
  the user to edit it directly; ask **I've edited it** · **Use it as is**; re-read it and continue.
- **Unattended**: no cards; the unattended defaults in `knowledge/intake.md`.

Write `.ux-assessment/charter.md` (template in `knowledge/charter.md`, including the intake record
and the harness config block) and `.ux-assessment/config.yaml`:

```yaml
adapter: xcodebuildmcp-simulator
max_parallel: 3          # one simulator per persona; 1 when server-side state is shared (step 8)
# models: {claude: {persona: sonnet}}   # only real overrides; defaults live in driver/models.mjs
mode: guided             # quick | guided | expert; add `unattended: true` when it is on
cap: 30
retention_runs: 5
# product_docs: [docs/, SPEC.md]   # what the decide step reads (step 9b); unset = the default list
# decide: off            # on | off; default on
```

When `config.yaml` already exists (Start over), keep its `product_docs`, `decide` and `models`
lines: the user set them (`$PLUGIN/skills/settings/SKILL.md`).

## 5. Harness config

From the charter, per `knowledge/charter.md` → "Charter → harness config", fix what every persona
session gets: the stop-before labels, `files` and `permissions`. Nothing intercepts the app's network
on the simulator, so stop-before rules hold only through the persona's briefing ("Stop before: …");
say so in the charter's "Not tested" when a side effect could still happen. When the app imports
files, create `<project>/.ux-assessment/files/` with small sample files of the accepted types
(absolute path → `files`); step 8 puts them on each persona's simulator.

## 6. Personas

Read `knowledge/personas.md` and the pack's archetypes. **Guided / Expert / unattended**: 5–7 cards
by the coverage rules; show a table (who, goal, device, patience, start state) and ask **Use
these** (recommended) · **Customise** (the two multi-select questions in `knowledge/personas.md`) ·
**Quick (3)**. **Quick**: core + casual + constrained; ask **Use these** (recommended) · **Change
something** (free text → edit and show again). Write the cards to `.ux-assessment/personas.md`.
New run with existing cards: reuse them without asking.

**Start states.** Newcomers start from a fresh install. Returning cards (`start_state: returning`)
start from a **state simulator**: a simulator that already holds that user's data or login, which
step 8 clones for the persona. For each state used:
1. Make a copy of the base simulator named `ux-state-<account>`, boot it, and install and launch
   the app on it.
2. Data only (the app has no accounts): put in realistic data a returning user would have, by using
   the app yourself with XcodeBuildMCP (this is setup, not a persona run), or with the project's own
   seeding when it has one. Match the amount to what the charter says real users have.
3. Password login: credentials live in `.ux-assessment/secrets.local.yaml` (format in
   `knowledge/personas.md`); log in yourself with XcodeBuildMCP until the app shows you are logged in.
4. Sign in with an outside provider / OTP / 2FA: ask the user to log in by hand in that simulator
   and answer **Logged in** · **Skip these personas**. Unattended: skip those personas and list them
   under "Not tested".
5. No credentials in the file: attended → ask the user to add them (recommended) or skip the
   persona; unattended → skip and list under "Not tested". Never invent credentials.

Then shut the state simulator down. Record its id in the plan.

## 7. Plan

Scenarios per SPEC D12 (Quick: one per persona) from the charter's success criteria, the worries
and the pack's scenario templates, in the persona's own words. Write `.ux-assessment/plans/<date>.md`:
the persona × scenario table, step caps, parallel or sequential, safety rules, the models per role
(`node "$PLUGIN/driver/models.mjs" show <project>`; show the user any warning it prints), and a
**token estimate** (SPEC D31):
`node "$PLUGIN/driver/usage.mjs" estimate --harness claude --personas <n> --cap <cap>`, plus
`--depth quick` after a quick recon, or `--depth none` when this run reused the app-profile. The
estimate prices the default role models; overrides in `config.yaml` are not reflected yet. Put its
table and its API-equivalent line in the plan. Tell the user three things: tokens are what the
vendors meter; larger models use up subscription limits faster, and no vendor publishes a formula
for that; and the main session's model drives the fixed part (the orchestrator row was measured
with a Sonnet main session).

Ask: **Run it** (recommended) · **Trim** · **Stop here**.

## 8. Run — parallel, up to `max_parallel`

Run folder: `<project>/.ux-assessment/runs/<name>/` (absolute path), where `<name>` is the line in
`<project>/.ux-assessment/active-run`. Do not pick a new date or suffix here.
**Sequential** (`max_parallel: 1`) when server-side state is shared — one test account for several
personas, or a shared backend personas could change for each other — as recon/charter flag it.
Otherwise take the personas in batches of `max_parallel` (default 3). Every persona gets its **own
simulator**: two personas on one simulator tap over each other and change each other's data. For
each batch:

1. For each persona, prepare its simulator and folder `<run folder>/<persona id>/`:
   - Make a copy named `ux-<persona id>`: of the state simulator of step 6 for a returning
     persona, otherwise of the base simulator, erased so no earlier data is left. Boot it.
   - Install and launch the app on it (the build from step 1).
   - Permissions per the charter: grant or deny them ahead for `grant` / `deny`; leave them alone
     for `prompt`, so the phone asks.
   - Sample files (`files`): put them where a user on that phone would find them (photos and videos
     in Photos, other files in the Files app's "On My iPhone"), named as a user would name them.
   - Take a screenshot to check the app is on its first screen.
   - Write `signals.jsonl` in the folder with the single line
     `{"type": "setup", "expectations": true, "adapter": "xcodebuildmcp-simulator"}`.
2. Issue all the batch's persona Agent calls **in one message** (`subagent_type:
   "ux-assessment:persona"`, prompt = the briefing only, with the line `Your device: simulator
   <sim id>` under the session id, `run_in_background: false`). Pass `run_in_background: false`
   explicitly — Claude Code may otherwise run the agent in the background and return at once,
   while the persona is still acting.
3. Only once a persona's Agent call has returned its final reply (never on an "agent launched"
   result, a progress note or a handback while it may still be acting), check that the reply ends
   with the `jsonl` step log and the `json` end record that `agents/persona.md` asks for. If either
   is missing, send that same agent **one** follow-up (SendMessage to its agent id; load
   SendMessage with ToolSearch if it is deferred): "Your reply is missing your step log or your end
   record, so your session does not count yet. Reply again with both blocks, complete." Nothing
   else: no hint about the app or the goal. Never send a second one; if they are still missing,
   `outcome` stays `null` and `harness_problems` gets `"no end record"`. Then:
   - Save the final reply verbatim to `<dir>/summary.md`.
   - Write `<dir>/log.jsonl`: each line of the step log, then the end record, one JSON object per
     line, each with `"screenshot": null` added (no harness saves the persona's screenshots).
   - Note its `context_tokens` and its duration (both calls together when there was a follow-up).
     `context_tokens` is the token figure in the Agent result: the agent's final context size, not
     the tokens it processed. The hook records the processed tokens.
4. Shut down and delete each persona's simulator — always, also if the persona failed. Copy `outcome`, `steps`,
   `frustration` and `stop_before` into `run.json` from the persona's end record. They are the
   persona's own count, not a harness measurement; triage is told so. If the app crashed or closed
   under the persona, add `"app closed"` to `harness_problems`.

If a session fails for a setup reason (the copy, boot or install failed), record it and
continue. Then write `<run folder>/run.json`:

```json
{"date": "…", "started_at": "…", "url": "ios-simulator://<bundle id>", "mode": "…", "unattended": false, "sessions": [{"persona": "…",
  "outcome": "…", "stop_before": null, "steps": 0, "frustration": 0, "context_tokens": 0, "tool_uses": 0,
  "duration_s": 0, "harness_problems": []}], "not_tested": []}
```

`started_at` is the ISO time the first batch started (`node "$PLUGIN/driver/probe.mjs" now`); the ledger
orders same-day runs by it.

## 9. Triage

First run `node "$PLUGIN/driver/ledger.mjs" sync <project>` (show any stderr warning to the user).
Dispatch `ux-assessment:triage` with: run folder, project root, `$PLUGIN/knowledge/triage.md`,
paths of charter, personas and plan, the ledger path `<project>/.ux-assessment/ledger.yaml`, the
report language (the user's), whether the run was unattended (then the report opens with the
charter's assumption list), that the adapter is `xcodebuildmcp-simulator` (triage.md §0), and **suppress**: the titles labelled `won't fix` in
`.ux-assessment/feedback.md` (none → "none"). It writes `findings.yaml`
and this run's section of `feedback.md`, and **returns the report as its final reply** (Claude Code
does not let subagents write report files): save that reply verbatim, as it is, to `<run folder>/report.md` with Write. Its first section,
"Summary", is what you tell the user in step 10. After saving `report.md`, run
`node "$PLUGIN/driver/usage.mjs" report <run folder>` and append its output verbatim to `report.md`
under a `### Tokens` heading at the end of its Run facts section ("not measured" is an answer too). The orchestrator figure is recorded only when the conversation's turn ends, so it may be missing here; say the user can run `node "$PLUGIN/driver/usage.mjs" report <run folder>` again afterwards for it.
Then run `ledger.mjs sync <project>` again.

## 9b. Decide

An agent proposes, per finding, whether to fix it, keep it or ask the developer (SPEC D35). Read
`$PLUGIN/skills/decide/SKILL.md` and follow its steps for this run folder (`$PLUGIN` is already
known). That file is the one place the steps are written. They end with
`node "$PLUGIN/driver/decide.mjs" record <project> --run <name>`, a ledger sync and the
`## Decisions` section of `report.md`. When its step 2 finds `enabled: false`, this step is
skipped, and steps 10 and 11 work without decisions. It asks nothing, so it runs unattended too.
A "Stop" in that file ends step 9b only: go on to step 10 either way. Afterwards run
`node "$PLUGIN/driver/usage.mjs" report <run folder>` again and replace the block under
`### Tokens` in `report.md` with its output, so the decide agent's tokens are in the report.

## 10. Tell the user

In their language: the top findings (one line each: `F-03 · <title_local>`, with severity), the
count per decision (to fix, kept, needs their answer) with each `ask` finding in one line, where
the report is, what was not tested, and the tokens used per model (the `### Tokens` table). Say
that the orchestrator row
keeps growing until this conversation ends, and that the plugin reports tokens, not a share of a
subscription. Then **offer** (ask, do not edit) to add to
`.gitignore` — unattended: never edit it, list the lines in the final message instead:

```
.ux-assessment/runs/*/*/log.jsonl
.ux-assessment/runs/*/*/signals.jsonl
.ux-assessment/secrets.local.yaml
.ux-assessment/usage.jsonl
.ux-assessment/docs/
.ux-assessment/active-run
```

Finally, attended: offer **Label findings now** · **Later**.

## 11. Label findings (SPEC D15, D35)

Read `.ux-assessment/feedback.md` and pick the lines with `label: ?`. First run
`node "$PLUGIN/driver/ledger.mjs" status <project>` and show each finding's ledger status next to
its title, in plain words (knowledge/verify.md → Statuses), for example
"F-03 · <title_local> (not seen this time)". Read each run's `decisions.yaml` for the agent's
decision on those findings. This step needs a person: an unattended run never reaches it, so it
never writes a label and never edits the charter. Then, in this order:

1. **The `ask` findings**, one question each, at most 4 per card: `F-03 · <title_local>`, a
   one-line what happened and the agent's `reason`. The choices are the agent's `options`, then
   **Not real**. The answer writes a label:
   - an option that changes the app → `label: valid`, with the chosen option as the note;
   - an option that starts with `Keep:` (the app stays as it is) → `label: won't fix`, with the
     chosen option as the note;
   - Not real → `label: not real`, and ask "why not real?" for the note;
   - free text via "Other" → the label that fits what they wrote, by the same three rules, with
     their text as the note. When it fits none, leave `label: ?` and write their text as the note.
2. **The `fix` and `keep` findings**, one card for all of them: show the two lists (to fix; kept,
   each with its source as `path:line`), then **Accept all** (recommended) · **Review one by one**.
   - **Accept all** writes nothing to `feedback.md`: the lines keep `label: ?`, and the agent's
     decisions stand in the ledger as `by: agent`. Because nothing is written, this card comes
     back on a later visit while those lines are still `?`; say so once.
   - **Review one by one** walks them with AskUserQuestion, at most 4 findings per card, one
     question each: `F-03 · <title_local>` and a one-line what happened; options **Valid** · **Not
     real** · **Known, won't fix** (free text via "Other" goes into the note; ask "why not real?" in
     the note for Not real). The recommended option is the agent's decision: Valid for `fix`,
     Known, won't fix for `keep`. Each answer writes a label.
3. **Findings with no decision** (step 9b was skipped, or the run is older than the decide step):
   Review one by one, with no recommended option.

Write each label back by changing only the `label:` and `note:` parts of its line; keep the title
and any `suggest:` part: `- F-03 <title_local> — suggest: … — label: valid|not real|won't fix — note: <text>`.
Then report, per run, precision = valid / (valid + not real), counted from the developer's labels
only (an accepted decision is not a label), and that won't-fix titles will be suppressed next time.
Then run `ledger.mjs sync <project>` so the labels reach the ledger.

**Intended behaviors.** Two offers, each **Add … to Intended behaviors** · **No**, appending to the
charter's `## Intended behaviors` (template in `knowledge/charter.md`; add the heading if missing):
- One card for all `keep` decisions that have a source, that the developer did not label
  `valid` or `not real`, and that have no `decide F-07` line for their id in the charter yet: **Add these to Intended behaviors** · **No**. Each added line is
  `- <behavior in user terms> — why: <the decision's reason> — source: decide F-07 (docs/prd.md:42)`.
- When a note says the behavior is on purpose (by design, intended, leads to sign-up, …), ask once
  per such finding. The line is
  `- <behavior in user terms> — why: <the note> — source: label F-07 (run <name>)`.

Later triage then lists such a behavior as working as intended unless it costs a persona the goal.
Labels persist across runs: a later `?` does not clear them; to undo "not real" or "won't fix", write `valid`.

## V. Verify fixes (SPEC D15 verify-only)

Rechecks the open findings of earlier runs against the app as it is now: one short verifier
session per finding. What it saw goes into `.ux-assessment/ledger.yaml`. Read
`$PLUGIN/knowledge/verify.md` first. Verifiers know the finding, and that is fine because they do
not discover. Nothing from a verifier ever goes into a persona briefing. You need a running app
(step 1, same unattended rules) and the harness config of step 5 from the existing charter. You do
not need recon, intake, personas or a plan.

**V1. Sync.** Run `node "$PLUGIN/driver/ledger.mjs" sync <project>`. For every stderr warning (for
example an unknown label in feedback.md), tell the user what it means before going on.

**V2. Pick.** `node "$PLUGIN/driver/ledger.mjs" open <project>` prints the findings to check as JSON.
If it prints none, say so and stop.
- Attended, ask: **All open** (recommended) · **High and medium only** · **Pick**. For Pick, use
  multi-select by `F-03 · <title_local>`, at most 4 per card; Pick may also offer the `needs_review` findings
  (`ledger.mjs open <project> --needs-review` lists them too).
- Unattended: all open.

**V3. Tokens.** Run `node "$PLUGIN/driver/usage.mjs" estimate --harness claude --verify <n>` and
give the result in one line: the verifier token range, the orchestrator row, and the API-equivalent
line. Attended: ask **Go** · **Cancel**.

**V4. Run.** The run folder is `<project>/.ux-assessment/runs/<date>-verify/` (absolute). Use
`-verify-2`, `-verify-3` if it already exists. Write its name (e.g. `2026-09-29-verify`) as the only
line of `<project>/.ux-assessment/active-run`. Take the findings in batches of
`max_parallel` (1 when server-side state is shared). For each finding in a batch:
1. **Returning start** (`session.start_state: returning`): the state simulator of step 6
   (`ux-state-<check.account>`) must still exist. If it does not and the run is attended, make it
   again as step 6 says. If it still does not exist, or the account needs a manual login, or the
   run is unattended: write `<run>/<id>/summary.md` containing **only** the fenced YAML preflight
   block from knowledge/verify.md — fences included, nothing else in the file — using the reason in
   the note. Skip the session.
2. Prepare the verifier's own simulator exactly as step 8.1 says (clone, erase for a newcomer,
   boot, install and launch, permissions, sample files), with the options in knowledge/verify.md →
   "Session options".
3. Issue all the batch's verifier calls **in one message**: `subagent_type: "ux-assessment:verifier"`,
   prompt = the Brief from knowledge/verify.md, with the line `Your device: simulator <sim id>`,
   `run_in_background: false` (as in step 8.2).
4. A verifier whose final reply has no `jsonl` step log or no verdict block gets the same single
   follow-up as a persona (step 8.3), under the same rule: only after its Agent call has returned.
   Save each final reply verbatim to `<run>/<id>/summary.md`, and write its step log to
   `<run>/<id>/log.jsonl` (one JSON object per line, each with `"screenshot": null` added). Write
   `<run>/<id>/session.json` as `{"context_tokens": …, "tool_uses": …, "duration_s": …}` from the
   Agent result.
5. Shut down and delete every verifier simulator, also when the verifier failed.

**V5. Record and report.**
1. Run `node "$PLUGIN/driver/verify.mjs" record <project> --run <run folder name, e.g. 2026-09-29-verify> --cli claude --url ios-simulator://<bundle id>`.
   It writes `verify.yaml`. Each id under `guards` is a verifier that did not back its claim; name
   those findings in the report.
2. Run `ledger.mjs sync <project>` (handle warnings as in V1). Then run
   `ledger.mjs table <project> --run <run folder name, e.g. 2026-09-29-verify>`.
3. Write `<run>/verify-report.md` with these sections:
   - **Summary** first, in the user's language: how many findings were checked, the count per
     verdict, and each status change in plain words. It names each finding as
     `F-03 · <title_local>`, and so do the two sections below.
   - The table, verbatim.
   - **Needs a look**: the `changed` findings, with their screenshot.
   - **Could not check**: the `unreachable` and guarded findings, with the reason.
   - **Run facts**: sessions, and the output of `node "$PLUGIN/driver/usage.mjs" report <run folder>`
     verbatim (tokens per role and model, with the API-equivalent line).
4. Tell the user the Summary. Say plainly that "not seen this time" is not "fixed": a finding
   counts as fixed only after two separate checks did not see it. Offer a second check later for
   the `not_seen` ones.
