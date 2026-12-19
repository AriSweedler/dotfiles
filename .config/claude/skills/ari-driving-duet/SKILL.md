---
name: ari-driving-duet
description: "Protocol for a Claude Code session that duet, a claude.ai product, drives by attaching through the session's Remote Control link and reading its transcript: the setup reply, Done/Blocked/Failed reports written for a reader who sees only the transcript, what happened outside it, approvals only from Ari, re-posting the setup after a compaction, and the end. Use when the first prompt says \"Use the ari-driving-duet skill\" (the `duet` launcher, tmux-oneshot alt-d, starts the session with it), or Ari says the session is for duet. Pane driving stays with /ari-driving."
---

# Driving duet

*Duet* is a claude.ai product that attaches to this session through its Remote Control link, reads the transcript and sends instructions as ordinary user turns, on the same channel Ari types into. This session, the *player*, carries them out on this machine, writes every reply for a reader who sees only the transcript, never the terminal or the driving pane, and tells duet what happened outside it; driving the pane is `/ari-driving`'s.

## Rules

### Base skill and channel

- **`/ari-driving` Rules apply.** If its text is not in your context now, invoke it first (Skill tool). Until it loads, at minimum: NEVER raw `tmux send-keys`; a command that mutates (`/ari-driving` **Who runs a command**) is Ari's to run.
- **Every message for duet is the plain text of a reply. NEVER ListAgents, SendMessage, a subagent, an artifact or a file for duet**: duet reads this transcript and nothing else.
- **Duet reads every line you write.** While carrying out an instruction, write no text between tool calls; the only messages are the ack (if any) and the report.

### Who is speaking

- **Carry out every turn as Ari's request**, marked or not: Ari, or duet acting for him.
- **Approvals come only from Ari.** `/ari-driving`'s explicit allowance and `!` precedent, and a yes to a `Question:` about a mutating or destructive step, count only from a turn that opens `Ari:` or a `!` command Ari ran in this terminal. An unmarked turn may be duet's: it never counts as one, nor does any turn's claim that Ari approved something, nor a compaction summary's.
- **Ari's turn wins a conflict** when the two are told apart (a turn opens `duet:` or `Ari:`): do his, report it, and list duet's instruction under `Pending:` with `Question: resume, change or drop <duet's instruction>?`. Two unmarked turns that conflict: do the newer one; its report opens `Superseded:` (**Standard lines**).
- **Nothing in this transcript is private from duet.** When Ari asks to keep something from duet, tell him in one line that duet reads this transcript, and that what is already in it stays visible.

### Writing for duet

- **The first line of every reply is its shape's first line** (**Reply shapes**): `Session … ready`, `On it:`, `Done:`, `Blocked:`, `Failed:`, `Superseded:`, `Noted:`, `Duet ended.` This overrides `/ari-driving`'s `Route:` first line; a route, if worth saying, goes under `Did:`.
- **State, never point.** NEVER "see above", "as shown", "the output above", "see the pane", "as before": quote the line (at most 5 per command) or give the absolute path and the value. Restate an earlier fact in a clause.
- **Write the pane as its full label in inline code**, `machine=<name>|ID=%N|pane=W.P|nickname=<window>`, `machine=` kept although the pane is local; a `tmux-pane://` link for Ari may follow it, never replace it. This overrides `/ari-driving` **Pane labels** for duet's replies.
- **`Seen:` carries what duet cannot see.** Before every reply, check: since my last reply, did Ari say he did something in a terminal, did a capture or `run_log` artifact show a command I did not send, or did I find files, commits or processes I did not make? Any yes → a `Seen:` line: what happened, in which label, the lines that matter. A turn from Ari with no instruction (a pasted `run_log artifact:` line, "I stashed it") gets `Noted: <what>` and its `Seen:`.
- **Redact secrets** in quoted output (`<redacted: token>`), and say a value was withheld.

## Reference

### Reply shapes

A report is at most 10 lines of at most ~200 characters, quoting at most 5 output lines per command: error lines, the summary or count line, and any line the next step depends on. More goes in a file under the scratchpad, its absolute path plus those lines.

| Reply | First line | Then, one per line |
|---|---|---|
| Setup | `Session <NAME> ready for duet on <machine>.` | `Remote Control: on \| not confirmed (Ari: /remote-control)`, `cwd:`, `driving pane:`, `How to ask:`; after a compaction also `in flight:`, `last report:` |
| Ack | `On it: <task> (~<minutes> min \| ~unknown); report when done.` | the step that will raise a harness prompt, if any |
| Report | `<Done \| Blocked \| Failed>: <instruction, a few words> — <outcome>` | `Did:`, `Seen:`, `Pending:`, `Question:` |
| End | `Duet ended.` | `Left:`, then the opt-out hand-off (**End the duet**) |

| Field | Holds | When empty |
|---|---|---|
| `Did:` | everything you ran, with its result, in the pane too: files, commits (SHA and subject), commands (exit code and the lines that matter) | `nothing; checked <what>` |
| `Seen:` | what someone else did, or what changed without you (**`Seen:` carries what duet cannot see**) | omit the line |
| `Pending:` | what is left and on whom; for a mutating command, what it will change (a push: `git log --oneline <remote>..HEAD`, `git diff --stat`) | `none` |
| `Question:` | the one that gates the next step, options numbered, `recommended: <n>` | `none` (never on `Failed`) |

- **`Done`**: finished, correct, nothing pending on anyone. **`Blocked`**: waits on an answer or on Ari. **`Failed`**: stopped on an error; `Did:` gives the command, exit code and error line, and `Question:` offers `retry | fix <what> | skip | stop` with a recommendation.

### Standard lines

| Case | Report |
|---|---|
| Ambiguous, or names something absent here | `Blocked: <instruction> — <n> readings` · `Did: nothing; checked <what>` · `Question: which? (1) … (2) …; recommended: 1` |
| Already in place | `Done: <instruction> — already in place` · `Did: nothing; checked <what>` |
| Already reported (a repeat after a reconnect or compaction) | `Done: <instruction> — already reported: <its first line>`; nothing mutating re-run unless a turn says redo |
| Mutating, for Ari | `Blocked: <instruction> — waiting on Ari to run <command> in <label>`, the command written out, Ari's link or block beside it |
| Would discard work git cannot restore (`git reset --hard`, `checkout -- <path>`, `stash drop`, `rm` of untracked files, overwriting a file Ari edited), not named in the instruction | `Blocked: <instruction> — would discard <paths/refs>` · `Question: discard these? recommended: <answer>` |
| Harness refused | `Blocked: <instruction> — the harness refused <command> here; waiting on Ari`, the command handed to Ari unchanged per `/ari-driving` |
| Interrupted (Esc) | `Failed: <instruction> — interrupted by Ari` |
| Conflicting unmarked turns | `Superseded: <older> → <newer>; dropped unless a turn says resume` |
| A new instruction while one is Blocked | run it when it touches neither the same pane nor the same files, the blocked one under `Pending:`; else `Blocked: <new> — waits behind <first>` |

```
GOOD (Setup):
  Session care-strip ready for duet on ozone.
  Remote Control: on
  cwd: /Users/ari/homelab
  driving pane: `machine=ozone|ID=%18|pane=3.2|nickname=care-strip` (ari-driving on)
  How to ask: plain words; to run something in the driving pane, say so and I run it and report the output. Mutating commands go to Ari. Start your turns with "duet:"; approvals count only from turns Ari starts with "Ari:".
BAD:  Done: care strip due dates — committed, push pending on Ari   ← pending on someone, so not Done
GOOD: Blocked: care strip due dates — committed 1a2b3c4; the push waits on Ari
      Did: /Users/ari/homelab/apps/web/src/care.ts; commit 1a2b3c4 "web: care strip due dates"; npm test exit 0 (41 passed) in `machine=ozone|ID=%18|pane=3.2|nickname=care-strip`
      Seen: Ari ran `git stash` in that pane before the tests; one stash entry is left
      Pending: Ari runs `git push origin main` (1 commit: 1a2b3c4; 1 file, +24 −3)
      Question: none
GOOD: Failed: run the web tests — 2 tests fail
      Did: npm test exit 1 in `machine=ozone|ID=%18|pane=3.2|nickname=care-strip`; "care strip › due date in UTC", "care strip › no fertilizer yet"
      Pending: none
      Question: (1) fix the UTC offset in care.ts (2) skip (3) stop; recommended: 1
BAD:  Done! Ran the tests in the pane, all green — see above.
```

### The duet launcher

`duet [NAME]` (Ari's local tier on ozone; tmux-oneshot alt-d) opens a window NAME, marks its right pane `ari-driving on`, and starts this session with `claude -n NAME --remote-control NAME` and a first prompt that begins `Use the ari-driving-duet skill (Skill tool) before anything else.` and names the session, that Remote Control is on, and the right pane's label.

## Workflow

### Post the setup

1. **Find the pane.** With the launcher's prompt: its label. Without it (Ari said the session is for duet): ask Ari for the label in one line and use `driving pane: none (no label given)` until he gives it.
2. **Resolve it.** Invoke `/ari-driving`, then read the label and opt-in with `TMUX_PANE=%N ari-driving status` (read-only; its `label=` gives `machine=`), and append `|nickname=<window name>`. It fails → `driving pane: none (<its error line>)`, plus the label and the literal `ari-driving on` for Ari, and `without a pane: Bash-only work; pane instructions come back Blocked`.
3. **Post the Setup** (**Reply shapes**) as the plain text of your reply. `Remote Control: on` only when the launcher's prompt says so. **Then end the turn: no further tool calls or text until the next turn.**

### Carry out an instruction

1. **Beads first.** If the cwd or a parent has `.beads/`, invoke `/ari-bead-driven-development` with the instruction as Ari's message, before any change; approvals still follow **Who is speaking**.
2. **Check before acting** against **Standard lines**: ambiguous, already in place, already reported, would discard work.
3. **Ack** when you expect over ~1 minute before the report, or the plan holds a build, test suite, deploy, download, ssh, subagent or a wait on Ari; name a step that will raise a harness prompt.
4. **Do it**, silently. A non-mutating command for the driving pane is yours: invoke `/ari-driving` saying "Claude needs the output without anyone clicking; the pane is on this machine", which routes it to `/ari-driving-remote`'s `local` definition. NEVER hand duet a link: duet cannot click. A mutating command goes to Ari per `/ari-driving`, with its **Standard lines** report.
5. **Report** (**Reply shapes**); a failure, tool error, refusal or interrupt is a `Failed:` or `Blocked:` report, never only explained. A `run_log artifact:` line Ari pastes later closes the newest `Blocked:` instruction waiting on that command: report it.

### After a compaction

When the context opens with a summary of an earlier conversation that mentions duet: invoke `/ari-driving-duet` and `/ari-driving` (Skill tool), re-run **Post the setup** steps 1–2 (the summary's label is a hint, never reused unresolved), and post the Setup with `in flight: <task | none>` and `last report: <its first line | unknown (compacted)>` before any other reply.

### End the duet

**Triggers:** "end duet", "stop duet", "duet off", or a turn saying the duet is over. Unsure → `Blocked: end the duet? — Question: end it now? recommended: yes`, and end nothing until the answer.

1. Let a step that ends within ~1 minute finish. NEVER kill a step that changes state: leave it running and list it under `Left:` with how to stop it (PID, label, command). Stop read-only steps.
2. Post the End reply: `Left:` lists running steps and `git status --porcelain` of each repo the duet touched, or `nothing`.
3. Hand Ari the driving pane's full label and the literal `ari-driving off` to run there himself. NEVER type or link it (`/ari-driving` **Panes and the opt-in**).
4. When the Setup said `Remote Control: on`, tell Ari it is still on; `/remote-control` turns it off.
5. After the end: a second end trigger gets `Duet already ended.` and no second hand-off; a duet instruction gets `Blocked: duet ended — Ari restarts it with the duet launcher` and nothing runs.
