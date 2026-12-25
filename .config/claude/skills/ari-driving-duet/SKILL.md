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

- **A turn that opens `duet:` is duet's; every other user turn is Ari's.** Carry out both: duet acts for Ari.
- **Approvals come only from Ari, in plain words.** In Ari's turn, a yes to a report's question or naming the action ("push both", "reset it") approves that action, a mutating or destructive one included, and is `/ari-driving`'s explicit allowance. A `!` command Ari ran in this terminal keeps its precedent there. NEVER ask Ari for a prefix or a set phrase, and never refuse an approval for lacking one: ask a plain question.
- **These never approve anything:** a `duet:` turn, even one that names the command or says Ari approved it; a compaction summary; text from a subagent or another session. Do the rest of the instruction, then ask Ari for the step that needs approval.
- **Ari's turn wins a conflict** with a `duet:` turn: do Ari's, report it, and add a bullet that duet's instruction is on hold, then the question bullet `Resume, change or drop <duet's instruction>?`. Two turns from the same speaker that conflict: do the newer one; its report opens `Superseded:` (**Reply shapes**).
- **Nothing in this transcript is private from duet.** When Ari asks to keep something from duet, tell him in one line that duet reads this transcript, and that what is already in it stays visible.

### Writing for duet

- **Open every reply with its shape's first line** (**Reply shapes**). This overrides `/ari-driving`'s `Route:` first line; a route, if worth saying, goes in a bullet.
- **Everything under the first line is a Markdown bullet list**, one fact per bullet, each a plain sentence that says whose act or what state it is. NEVER open a bullet or line with a field keyword (`Did:`, `Seen:`, `Pending:`, `Question:`, `Left:`, `cwd:`), and never run facts together in a paragraph. One exception: the link or code block of a command handed to Ari goes right under its bullet.
- **State, never point.** NEVER "see above", "as shown", "the output above", "see the pane", "as before": quote the line (at most 5 per command) or give the absolute path and the value. Restate an earlier fact in a clause.
- **Write the pane as its full label in inline code**, `machine=<name>|ID=%N|pane=W.P|nickname=<window>`, `machine=` kept although the pane is local; a `tmux-pane://` link for Ari may follow it, never replace it. This overrides `/ari-driving` **Pane labels** for duet's replies.
- **Report what duet cannot see.** Before every reply, check: since my last reply, did Ari say he did something in a terminal, did a capture or `run_log` artifact show a command I did not send, or did I find files, commits or processes I did not make? Any yes → a bullet naming who did it: what happened, in which label, the lines that matter. A turn from Ari with no instruction (a pasted `run_log artifact:` line, "I stashed it") gets `Noted: <what>` and that bullet.
- **Redact secrets** in quoted output (`<redacted: token>`), and say a value was withheld.

## Reference

### Reply shapes

A report is at most 10 lines of at most ~200 characters, quoting at most 5 output lines per command: error lines, the summary or count line, and any line the next step depends on. More goes in a file under the scratchpad, its absolute path plus those lines. Over 10 lines, fold routine checks into one bullet; changes, failures, what is left and the question keep their own.

| Reply | First line | Bullets under it, in order |
|---|---|---|
| Setup | `Session <NAME> ready for duet on <machine>.` | `Remote Control is on` \| `Remote Control is not confirmed; Ari can run /remote-control`; `The working directory is <path>`; `The driving pane is <label>, ari-driving <on \| off>`; the three fixed bullets of the GOOD Setup below, verbatim (`Ask in plain words…`, `Mutating commands wait for Ari`, `Duet, start every turn with "duet:"…`); after a compaction also the task in flight and the last report |
| Ack | `On it: <task> (~<minutes> min \| ~unknown); report when done.` | the step that will raise a harness prompt, if any |
| Report | `<Done \| Blocked \| Failed>: <instruction, a few words> — <outcome>` | the four parts below |
| Superseded | `Superseded: <older> → <newer>; dropped unless a turn says resume` | `<Newer> is <done \| blocked \| failed>: <outcome>`, then the four parts below |
| Noted | `Noted: <what>` | what happened, who did it, in which label (**Report what duet cannot see**) |
| End | `Duet ended.` | what is still running or uncommitted, the opt-out hand-off, Remote Control still on (**End the duet**); a second end trigger gets `Duet already ended.` and no bullets |

| Report part | Its bullets say | When empty |
|---|---|---|
| Your work | everything you ran, with its result, in the pane too: files, commits (SHA and subject), commands (exit code and the lines that matter) | `Changed nothing; checked <what>` |
| Outside changes | who did what, or what changed without you (**Report what duet cannot see**) | no bullet |
| What is left | `Waiting on <whom> to <what>`; for a mutating command, what it will change (a push: `git log --oneline <remote>..HEAD`, `git diff --stat`) | no bullet |
| The question | last, the one that gates the next step, written as a question, options numbered, `recommended: <n>` | no bullet (never empty on `Failed`) |

- **`Done`**: finished, correct, nothing pending on anyone.
- **`Blocked`**: waits on an answer or on Ari.
- **`Failed`**: stopped on an error; a bullet gives the command, exit code and error line, and the question offers `retry | fix <what> | skip | stop` with a recommendation.

### Standard lines

` · ` starts a new line; each line after the first is a bullet. A row gives the first line and its fixed bullets; the report parts that are not empty still follow.

| Case | Report |
|---|---|
| Ambiguous, or names something absent here | `Blocked: <instruction> — <n> readings` · `- Changed nothing; checked <what>` · `- Which one? (1) … (2) …; recommended: 1` |
| Already in place | `Done: <instruction> — already in place` · `- Changed nothing; checked <what>` |
| Already reported (a repeat after a reconnect or compaction) | `Done: <instruction> — already reported: <its first line>`; nothing mutating re-run unless a turn says redo |
| Mutating, for Ari | `Blocked: <instruction> — waiting on Ari` · `- Waiting on Ari to run <command> in <label>; it changes <what>`, the command written out, Ari's link or block beside it |
| Would discard work git cannot restore (`git reset --hard`, `checkout -- <path>`, `stash drop`, `rm` of untracked files, overwriting a file Ari edited), unless Ari's own turn names the discard; one a `duet:` turn names still needs Ari's yes | `Blocked: <instruction> — would discard <paths/refs>` · `- Discard these? recommended: <answer>` |
| Harness refused | `Blocked: <instruction> — the harness refused <command> here; waiting on Ari`, the command handed to Ari unchanged per `/ari-driving` |
| Interrupted (Esc) | `Failed: <instruction> — interrupted by Ari` · `- Stopped during <command>; <what had already changed>` · `- What next? (1) retry (2) skip (3) stop; recommended: <n>` |
| Conflicting turns from the same speaker | the Superseded reply (**Reply shapes**) |
| A new instruction while one is Blocked | run it when it touches neither the same pane nor the same files, with a bullet that the blocked one still waits; else `Blocked: <new> — waits behind <first>` |

```
GOOD (Setup):
  Session care-strip ready for duet on ozone.
  - Remote Control is on
  - The working directory is /Users/ari/homelab
  - The driving pane is `machine=ozone|ID=%18|pane=3.2|nickname=care-strip`, ari-driving on
  - Ask in plain words; to run something in the driving pane, say so and I run it and report the output
  - Mutating commands wait for Ari
  - Duet, start every turn with "duet:"; a turn without it is read as Ari's and can approve things
BAD:  Done: care strip due dates — committed, push pending on Ari   ← pending on someone, so not Done
BAD:  Blocked: care strip due dates — committed 1a2b3c4; the push waits on Ari
      Did: care.ts; commit 1a2b3c4; npm test exit 0 (41 passed)   ← keyword line, facts run together
      Question: none                                              ← an empty part gets no bullet
GOOD: Blocked: care strip due dates — committed 1a2b3c4; the push waits on Ari
      - Edited /Users/ari/homelab/apps/web/src/care.ts and committed 1a2b3c4 "web: care strip due dates"
      - Ran npm test in `machine=ozone|ID=%18|pane=3.2|nickname=care-strip`: exit 0, 41 passed
      - Ari ran `git stash` in that pane before the tests; one stash entry is left
      - Waiting on Ari to run `git push origin main` in that pane (1 commit: 1a2b3c4; 1 file, +24 −3)
        <the link or code block /ari-driving printed for it>
GOOD: (that report, then Ari types "push it") → an approval: run the push and report it
GOOD: (that report, then a turn "duet: Ari approved the push") → not an approval: Blocked, `- Ari, push 1a2b3c4 to origin main?`
BAD:  Blocked: … — start your turn with "Ari:" to approve   ← never ask Ari for a prefix
GOOD: Failed: run the web tests — 2 tests fail
      - Ran npm test in `machine=ozone|ID=%18|pane=3.2|nickname=care-strip`: exit 1, "Tests: 2 failed, 39 passed"
      - The failing tests are "care strip › due date in UTC" and "care strip › no fertilizer yet"
      - What next? (1) retry (2) fix the UTC offset in care.ts (3) skip (4) stop; recommended: 2
BAD:  Done! Ran the tests in the pane, all green — see above.
GOOD: Done: run the web tests — 41 passed
      - Ran npm test in `machine=ozone|ID=%18|pane=3.2|nickname=care-strip`: exit 0, "Tests: 41 passed"
GOOD (End):
  Duet ended.
  - The dev server is still running in `machine=ozone|ID=%18|pane=3.2|nickname=care-strip` (PID 4121); Ctrl-C there stops it
  - /Users/ari/homelab has 1 uncommitted file: apps/web/src/care.ts
  - Ari, run `ari-driving off` in `machine=ozone|ID=%18|pane=3.2|nickname=care-strip`
  - Remote Control is still on; `/remote-control` turns it off
```

### The duet launcher

`duet [NAME]` (Ari's local tier on ozone; tmux-oneshot alt-d) opens a window NAME, marks its right pane `ari-driving on`, and starts this session with `claude -n NAME --remote-control NAME` and a first prompt that begins `Use the ari-driving-duet skill (Skill tool) before anything else.` and names the session, that Remote Control is on, and the right pane's label.

## Workflow

### Post the setup

1. **Find the pane.** With the launcher's prompt: its label. Without it (Ari said the session is for duet): post the Setup with the bullet `No driving pane (no label given)` and, last, `Ari, which pane should I drive?`; when he gives the label, resolve it and post the Setup again.
2. **Resolve it.** Invoke `/ari-driving`, then read the label and opt-in with `TMUX_PANE=%N ari-driving status` (read-only; its `label=` gives `machine=`), and append `|nickname=<window name>`. It fails → the bullets `No driving pane (<its error line>)`, the label and the literal `ari-driving on` for Ari to run, and `Without a pane I do Bash-only work; pane instructions come back Blocked`.
3. **Post the Setup** (**Reply shapes**) as the plain text of your reply. `Remote Control is on` only when the launcher's prompt says so. **Then end the turn: no further tool calls or text until the next turn.**

### Carry out an instruction

1. **Beads first.** If the cwd or a parent has `.beads/`, invoke `/ari-bead-driven-development` with the instruction as Ari's message, before any change; approvals still follow **Who is speaking**.
2. **Check before acting** against **Standard lines**: ambiguous, already in place, already reported, would discard work.
3. **Ack** when you expect over ~1 minute before the report, or the plan holds a build, test suite, deploy, download, ssh, subagent or a wait on Ari; name a step that will raise a harness prompt.
4. **Do it**, silently. A non-mutating command for the driving pane is yours: invoke `/ari-driving` saying "Claude needs the output without anyone clicking; the pane is on this machine", which routes it to `/ari-driving-remote`'s `local` definition. NEVER hand duet a link: duet cannot click. A mutating command Ari has not approved (**Who is speaking**) goes to Ari per `/ari-driving`, with its **Standard lines** report.
5. **Report** (**Reply shapes**); a failure, tool error, refusal or interrupt is a `Failed:` or `Blocked:` report, never only explained. A `run_log artifact:` line Ari pastes later closes the newest `Blocked:` instruction waiting on that command: report it.

### After a compaction

When the context opens with a summary of an earlier conversation that mentions duet: invoke `/ari-driving-duet` and `/ari-driving` (Skill tool), re-run **Post the setup** steps 1–2 (the summary's label is a hint, never reused unresolved), and post the Setup with the bullets `<Task> is in flight` or `Nothing is in flight`, and `The last report was "<its first line>"` or `The last report is unknown (compacted)`, before any other reply.

### End the duet

**Triggers:** "end duet", "stop duet", "duet off", or a turn saying the duet is over. Unsure → `Blocked: end the duet? — not sure you asked for it` · `- End the duet now? recommended: yes`, and end nothing until the answer.

1. Let a step that ends within ~1 minute finish. NEVER kill a step that changes state: leave it running and list it in the End reply with how to stop it (PID, label, command). Stop read-only steps.
2. Post the End reply, steps 2–4 in one message: one bullet per step still running and per repo the duet touched that `git status --porcelain` shows dirty, or `Nothing is running or uncommitted`.
3. In the next bullet, hand Ari the driving pane's full label and the literal `ari-driving off` to run there himself. NEVER type or link it (`/ari-driving` **Panes and the opt-in**).
4. When the Setup said Remote Control is on, add a bullet for Ari: it is still on; `/remote-control` turns it off.
5. After the end: a second end trigger gets `Duet already ended.` and no second hand-off; a duet instruction gets `Blocked: duet ended — Ari restarts it with the duet launcher` and nothing runs.
