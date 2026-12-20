---
name: ari-bead-drain
description: "Drain a beads workspace in one command: set a session goal, snapshot the open beads, and work every one to an end state (closed with evidence, handed to a named session, held with a reason, or answered by Ari) in Ari's order from the bd memory ari-drain-order, asking him only in batches. Use when Ari types /ari-bead-drain, says \"drain the beads\", \"drain open beads\", \"work the backlog down\", or sets a /goal to drain. Loads /ari-bead-driven-development first; every bd rule stays there."
---

# Bead drain

`/ari-bead-drain [epic id | label | all]` works every open bead in a scope to an end state: closed with evidence, handed to a named session, held with a reason, or answered by Ari. It holds the session to that with a goal, works in Ari's order (bd memory `ari-drain-order`), and asks him only in batches. It is a thin driver over `/ari-bead-driven-development` (the *parent*): load the parent first; every bd rule, command and chat format is the parent's, cited here as (Parent: <section>), never restated.

## Input

| argument | scope | `drain_order.zsh` flag |
|---|---|---|
| a bead id (`bd show <arg> --json` returns it) | its descendants | `--root <id>` |
| a label (in the snapshot's labels) | beads carrying it | `--label <label>` |
| `all` | every open bead; another actor's claim shows as HELD | none |
| nothing | this session's roots (Parent: Scope) | one `--root` per root |

*Open* is any status but `closed` and `deferred`. An argument that is both an id and a label, or neither, gets one question; nothing runs before the answer.

## Rules

- **NEVER end a turn with an offer or question about continuing.** When a tier ends, start the next in the same turn. A turn ends only at Ask Ari, while the advisor is out with nothing else to do, at `PauseGoal`, or at End; this holds with or without a goal.
- **Ari's order comes from `ari-drain-order`.** `drain_order.zsh` implements it (Reference: Lanes and classes); when the memory says otherwise, the memory wins: say so in one line and reorder by hand.
- **Overrides of the parent, stated once.** The advisor is `fable`: `/ari-bead-drain` names it, so never ask which model (Parent: With an advisor, step 1). A question for Ari mid-bead waits for the tier's batch (Ask Ari). A DONE bead, Ari's own included, closes with evidence without asking; a STALE one is always asked.
- **Every Agent call passes `subagent_type: "general-purpose"` and its `model`** (Reference: Roles and the ledger). NEVER `subagent_type: "fork"`: a fork ignores `model`.
- **Only the main thread and the advisor run bd**, one command per call (Parent: Rules: Run one bd command per tool call). The advisor is *out* from a spawn or `SendMessage` until its reply; run no bd while it is out, and do only non-bd work (a driver, triage, checks).
- **Drivers and workers edit only a worktree, never the shared checkout** (Work a tier). Land per the project's CLAUDE.md; with no rule there, leave the branch unpushed and ask "land <id>?" in the tier's batch. NEVER deploy, write to a host, or push beyond that rule; a bead that needs one is ARI.
- **Peers: Parent: Rules: Ask a live peer before touching what it owns.** Record each peer from `ListAgents` as a Sessions row (what it claims in the snapshot plus what it says it owns), and work other units while it answers. A peer silent by the tier's end → HELD "peer <name> silent", asked in the batch as "take it over?". Hand a peer a bead only when Ari says (Split a branch).
- **Rerun each worker kind's checks until two in a row hold, then rerun every fourth.** A check holds when your rerun gives the same pass or fail and the diff matches the claimed commits; a mismatch resets the kind's Trust row to 0. Kinds: driver, haiku edit, sonnet edit.
- **Bead links come only from `bead_link.zsh`**, one call per chat block (Parent: Rules: Write every bead id in chat as a reference link). The ledger, briefs and bead text hold bare ids.
- **Say each phase in one line**, so Ari can stop a wrong move: the start, each triage, each tier's end (naming every DONE close and each landed commit, short sha and subject) and each pause.
  ```text
  P0 drained: closed [proj-a03] (seen 3f2e1aa), [proj-a07] (9b1c0de doctor: empty list passes); asked 1; held 1. Starting P1.
  ```

## Reference
### Lanes and classes

`drain_order.zsh` puts each unit in a lane; triage turns the lane into a class. Order in a tier: DONE, AUTO-S, AUTO-L, then the ARI and STALE batch; HELD is never worked. Epic units come after every tier.

| class | means | from lane |
|---|---|---|
| DONE | the outcome already holds; evidence: a commit, a file, an observed state | auto |
| AUTO-S | one commit in this machine's repo, nothing else, no Ari | auto |
| AUTO-L | anything else Claude can do alone, and every `needs-advisor` or `advisor-planned` bead | auto |
| ARI | needs his decision, hands, browser or phone; every `human` bead; work that failed twice | auto, ari |
| HELD | a live peer's claim, an open blocker, or out on a branch | held, auto (`blocked`) |
| STALE | the premise is gone or another bead covers it (name it) | auto |

Cases: one commit plus a restart on a host → ARI; two commits, no host → AUTO-L; the file to delete is already gone → DONE; another bead did the work → STALE, covered by it. Flags: `blocked` waits for its blocker; `mine` resumes from its notes first; `foreign` → ask its peer first; no peer, a no or silence → the batch with the parent's options (leave / file separate / session gone: release; Parent: Rules: Read, then claim, then release); `scope-root` closes last.

### Roles and the ledger

| role | model | does | bd |
|---|---|---|---|
| main thread | yours | bd, the ledger, Ari, AUTO-S work in its own worktree | yes |
| advisor | `fable` | plans AUTO-L beads and accepts their proof; one for the whole drain | yes |
| driver | `opus` | AUTO-L code, one at a time | no |
| triage | `haiku` | classifies ten beads per worker, read-only | no |
| epic edit | `haiku`, or `sonnet` when the edit needs judgment | an epic's file-by-file edits | no |

Briefs carry these lines verbatim. Triage: "Read <snapshot path> for <ids>. NEVER run bd; NEVER edit, create or delete a file. Reply only lines `<id> | <class> | <evidence a rerun can check>`, classes per this table: <the class table>." Driver or worker: "Work ONLY in <worktree>; NEVER touch <shared checkout>; NEVER run bd. Return your commits (sha and subject) and each check's command and output."

`drain_ledger.zsh` prints `ledger=` and `dir=`; snapshots go in `dir`. Tables: Triage (`id | P | class | evidence | state`), Branches, Sessions, Asked, Trust. Triage `state` is one of `triaged`, `claimed`, `driver`, `advisor round <n>`, `asked`, `closed <evidence>`, `HELD: <reason>`, `branched`, `Ari: <answer>`. A row: `| proj-a01 | 1 | DONE | 3f2e1aa adds the toggle; npm test graph 14/14 | closed 3f2e1aa |`; never `| proj-a01 | 1 | DONE | looks implemented | |`.

## Workflow
### Start

1. Load `/ari-bead-driven-development` (Skill tool) and run its Start a session; read `ari-drain-order` from `bd prime`'s memories (missing → "No ari-drain-order memory; using the skill's order."). Resolve the scope (Input).
2. Load the tools in one call: ToolSearch `select:SetGoal,GetGoal,PauseGoal,ListAgents,SendMessage,AskUserQuestion`. No `ListAgents` → the parent's "peers unknown" case. No `AskUserQuestion` → ask the batch as a numbered chat list.
3. Make the ledger. `created=false` → Read it and resume from its rows; a WARN about another scope → a second drain in this session: re-run with `--session <session id>-<scope slug>`.
   ```zsh
   zsh $HOME/.claude/skills/ari-bead-drain/bin/drain_ledger.zsh --init --scope "<scope>"
   ```
4. Take the first snapshot (Snapshot and order). No unit → one chat line ("[proj-zzz] is not open here" when `missing_roots=` names it, else "Nothing open in <scope>; Backlog holds N"), no goal, stop. Units and `missing_roots=` → "[proj-zzz] is closed; draining its open descendants."
5. `ListAgents`; fill Sessions; post the start line once the goal is set. Set the goal: keep a `GetGoal` goal that names this scope; otherwise `SetGoal` with `ask_user: false` and this condition, filled in. Refused or missing → print `/goal <the condition>` in a fenced block for Ari to type, and drain anyway.
   ```text
   The drain's final table is posted: every open bead in <scope> is closed, handed to a named session, HELD with a reason, or answered by Ari; none is AUTO or unasked. After a compaction: load /ari-bead-drain, Read <ledger path>.
   ```

### Snapshot and order

The parent's bead map (Parent: Read the frontier, step 1) without `--brief` (descriptions and notes come through), to a new file per tier (a failed read never replaces a good one), then the order. A bd refusal or a script exit 1: retry once, then report the parent's Partial frontier line and stop the tier.

```zsh
bd list -n 0 -s open,in_progress,blocked,deferred,hooked --json > <dir>/snapshot-<n>.json
zsh $HOME/.claude/skills/ari-bead-drain/bin/drain_order.zsh --snapshot <dir>/snapshot-<n>.json --root <id>
```

### Triage

Give the tier's units without a Triage state to `haiku` triage workers, ten per worker (Reference: Roles and the ledger). **Before a DONE or STALE row enters the ledger, `bd show <id> --json` and rerun its evidence yourself** (`git show --stat <sha>`, a Read, the observed-state command); it must meet every `- [ ]` line, else the row is AUTO-S. Post the triage line.

### Work a tier

- **Worktree:** `zsh $HOME/.claude/skills/ari-parallel-play/bin/worktree.zsh --action open --root <repo> --dir <scratchpad>/wt-<id> --branch drain/<id> --base origin/<default branch> --execute` after a `git fetch`; the repo is the one the bead or the project's CLAUDE.md names, else the bead is ARI. A failed fetch → HELD "fetch failed: <error>". Landed → `--action handoff … --execute`; abandoned work stays on its branch, named in the bead's note.
- **DONE:** close with the evidence you reran (Parent: Close with evidence).
- **AUTO-S:** claim, work in a worktree, close with evidence (Parent: Pick and claim).
- **AUTO-L**, in the parent's order (Parent: With an advisor): 1. claim; 2. spawn the advisor at the first AUTO-L bead, or `SendMessage` it the id (`review only` for `advisor-planned`); 3. while it is out, do non-bd work; 4. the `opus` driver works the plan in its worktree; 5. post the proof round; 6. close on `accepted`.
- **A question for Ari mid-bead:** note where the bead stands, unclaim it, set its row to ARI with the question, and take the next unit.
- **Failure:** two failed attempts, two rejected proof rounds or one failed landing → note, unclaim, ARI with the failing command and its last lines. A refused claim → HELD with bd's message.
- **Epic units**, after P4: triage each child with the same classes and work it as above, blockers first; its ARI and STALE children form the epic pass's batch. Before closing an epic, read `bd children <epic>`; close it with evidence only when every child is closed.
- **A new P0** (Ari names one, or a bd read this tier returns an in-scope P0 not in the snapshot) is worked next.
- **Tier done:** post its end line, Ask Ari, then a new snapshot, `ListAgents`, and Triage for the next tier; a bead new to the snapshot is triaged there. `PauseGoal` only when every unit left needs Ari's hands: "Paused: <ids> need your hands; say 'go' to resume."

### Ask Ari

The tier's ARI and STALE rows not yet in Asked, at most four per `AskUserQuestion` call. First post one chat block: each `[<id>]` with what it waits on (STALE: the evidence and the covering bead), and its definition lines. Each question names the bare id and title; the recommended option comes first, labelled `(recommended)`.

| answer | act (via the parent) | Triage state |
|---|---|---|
| keep | nothing | `Ari: keep` |
| backlog | defer | `Ari: backlog` |
| drop | close "dropped: <his words>"; STALE with a covering bead: duplicate or supersede | `Ari: drop` |
| done | close with his answer as evidence | `Ari: done` |
| decision bead | its own options; record the choice (Parent: Ask Ari a decision) | `Ari: <option>` |
| free text | as a directive (Parent: Take a directive) | `Ari: <his words>` |
| dismissed | nothing | `HELD: asked <date>, no answer` |

His answer is the confirmation Parent: Rules: Confirm first wants; never confirm again. Write the Asked row, and comment his words on the bead, before acting on the next answer. A bead with an Asked row is not asked again unless bd shows it changed.

### Split a branch

Only when Ari hands a bead to another session, a fork or a /branch (a driver's worktree is not a branch), before it leaves: 1. note on the bead where it stands, its worktree or session, and what the branch owns; 2. unclaim it (Parent: Work the bead; Rules: Write as the session › Fork or subagent); 3. add a Branches row. The receiver claims as itself. Never pick or write a bead with an open Branches row; when it returns, mark the row and chat "Scope now:". One bead per branch, one branch per bead.

### Resume after compaction

Load this skill and the parent and run the parent's Start a session; then run `zsh $HOME/.claude/skills/ari-bead-drain/bin/drain_ledger.zsh --path` and Read the ledger. `exists=false` (a new session id, a reboot) → say so, look for `/tmp/ari-bead-drain/*/ledger.md` with this scope, and re-run with `--session <its id>`; this drain's old claims then read as another session's: offer their release (Parent: Rules: Read, then claim, then release). Take each bead's state from bd, never the summary.

### End

When every unit has an end state: run `bead_link.zsh` once with every id, then post the final table and its definition lines; then the parent's Close the session, whose handoff names only what the table does not.

```text
| bead | P | class | outcome |
|---|---|---|---|
| [proj-a03] | 0 | DONE | closed: 3f2e1aa already in main |
| [proj-a04] | 0 | HELD | peer api-fix holds it |
| [proj-a02] | 0 | ARI | Ari: keep |
| [proj-a06] | 1 | AUTO-S | handed to session docs-pass |
[proj-a03]: <url>
```

## File storage

- `bin/drain_order.zsh` — read-only: orders a snapshot into units, its scope walk and claim holder from the parent's `lib/scope.jq`; `--help` for flags, output and a sample. `bin/drain_ledger.zsh` — makes or finds the ledger under `/tmp/ari-bead-drain/<session id>/` (`ARI_BEAD_DRAIN_ROOT` moves it when /tmp is not writable); no bd, no network.
- After any edit to either script, run both tests (fictional beads in `tests/fixtures/`): `zsh $HOME/.claude/skills/ari-bead-drain/tests/drain_order.test.zsh` and `zsh $HOME/.claude/skills/ari-bead-drain/tests/drain_ledger.test.zsh`.
