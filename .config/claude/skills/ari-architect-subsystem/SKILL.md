---
name: ari-architect-subsystem
description: "Architect a subsystem as parts joined by cuts, with a contract tests can check: list the parts and, for each boundary, the thin client's surface; write one AWS-style API reference page per operation (request, response, errors, examples) from the shipped template; then plan the build as one focused subagent brief per side of each cut, each starting from unit tests written from the reference and run red first, and hand the briefs to subagents (/ari-parallel-play when there are several). Use when Ari asks to architect, cut up or plan a subsystem or service, to define the API between two services, or to split a build across subagents with tests first. Not for prose that argues a proposal (/ari-hemingway--structure-design-doc) or for explaining a system as it stands (/ari-hemingway--structure-subsystem-explainer)."
---

# Architect Subsystem

Turn a subsystem into parts joined by *cuts*, write each cut down as a contract, and hand the build to focused subagents that implement each side against tests derived from that contract. A *cut* is a boundary where one part calls another through a *thin client*; the contract is one AWS-style API reference page per operation (AWS's page layout, in whatever transport the cut uses). The output is a cut map, the reference pages and one brief per side of each cut, committed in the subsystem's repo; `/ari-parallel-play` runs several briefs at once. Arguing why the design is right is `/ari-hemingway--structure-design-doc`'s job; explaining a system as it stands is `/ari-hemingway--structure-subsystem-explainer`'s.

## Rules

- **The reference is the contract.** Write tests from the pages; make the code pass them. A behavior change edits the page first, then its tests, then the code. **Only this skill's thread edits a page, NEVER a brief's subagent:** a subagent that finds a page wrong or silent reports it (**When a brief stops**).
- **A client is thin.** One method per operation. It encodes the request, sends it, decodes the response, maps each documented error to a typed error, and applies the cut map's timeout. **NEVER give it state, a cache, a business rule, retries or a fallback**, even for an error marked `Retryable: yes`: that column tells the caller it may retry. Policy lives in the caller unless the page names it. `templates/brief.md` repeats this for the client's subagent; keep the two in step.
  ```
  BAD:  client.sendNotification(req) retries 3× with backoff, remembers sent ids to skip repeats, returns null when the recipient opted out
  GOOD: client.sendNotification(req) posts once with the timeout and throws RecipientUnreachableError on that page's 422
        (retries → the caller; repeats → the server's IdempotencyKey; opt-out → the part that owns preferences)
  ```
- **Cut where ownership changes.** A part owns its state, and only it writes that state. Make a cut where state ownership, deploy unit or lifetime changes, or where a test double makes the caller testable; merge a cut that meets none of these into its neighbor. If A calls B and B calls A, merge them or pull the shared state into a third part both call.
  ```
  api → notifier                cut: notifier owns the outbox and deploys apart
  notifier → template-renderer  merge: no state, same process, no test double needed
  notifier ↔ preferences        cycle: pull out delivery-policy, which both call
  ```
- **Operations are coarse and named `VerbNoun`.** One operation per thing the caller means to do, so the callee owns the rule behind it. Every operation states its idempotency. Method names follow the client's language (`SendNotification` → `sendNotification` in TypeScript, `send_notification` in Python).
  ```
  BAD:  OpenSession + WriteBody + Close          BAD:  UpdateOrder({Status: "cancelled"})
  GOOD: SendNotification                         GOOD: CancelOrder(OrderId, Reason) → OrderNotCancellableError
  ```
- **Mark every guess.** A fact Ari did not give and the code does not show (who owns a piece of state, an operation's idempotency, which of two cuts) gets a `> Assumed: <guess>` line where it lands, and every one is listed at **Commit and dispatch?**, where Ari overrules it.
- **One question: Commit and dispatch?** Write every file without asking and say one line at each step's end (`Cut: docs/notify/README.md — 4 parts, 3 cuts (1 merged); documenting 7 operations`). Committing and dispatching are consequences: **NEVER commit a file or start a subagent before Ari answers that question.**

## Input

The subsystem: a name and Ari's description of what it must do, or a path to code that already does some of it. The repo it lives in. Optional: the docs root (default `docs/`), the transport (default HTTP + JSON), and the `/ari-parallel-play` repo profile (default `<repo>/.parallel-play.md`).

## File storage

- `templates/cut.md` — the cut map.
- `templates/operation.md` — one operation's reference page.
- `templates/brief.md` — one side's subagent brief.

## Output

```
<docs root>/<subsystem>/
├── README.md                          # templates/cut.md
├── api/<callee part>/<Operation>.md   # templates/operation.md
└── build/<cut #>-<server|client>.md   # templates/brief.md
```

## Workflow

### Gather

1. **Existing design folder.** `<docs root>/<subsystem>/README.md` exists with a `## Cuts` table → *update*: edit the files in place, keep every cut's number and every unchanged example, and track the pages you change for the question. It exists without one → write the cut map to `<docs root>/<subsystem>/cuts.md` instead and say so. A file with uncommitted changes you did not make (`git status --short -- <file>`) is left alone and named at the question.
2. **Existing code.** Run `/ari-code-trace` from each entry point of the code the subsystem replaces or extends; its call graph is the first draft of the Parts table's Calls column. Record each piece of state and who writes it today in the Owns column. Run `/ari-hemingway--structure-subsystem-explainer` only when Ari also asks for a written explainer.
3. **Profile.** Find the `/ari-parallel-play` repo profile. None → you will draft one at **Build plan** when there are several briefs.

### Cut

Fill `templates/cut.md`. Apply **Cut where ownership changes** to every cut and merge each that fails it. Mark each operation `new` (no code yet), `exists` (code implements it today) or `external` (a service this repo cannot change). Draw the parts and cuts with `/ari-diagram-mermaid` (`--format markdown_svg`) into the Diagram section when there are three or more parts.

**No cut left → stop:** say `one part, no boundary: nothing to contract`, write nothing more, and suggest building it directly.

### Document

Fill `templates/operation.md` into `api/<callee part>/<Operation>.md` for each operation. Every field gets a type, whether it's required and its constraints; every error a name, a status, whether it's retryable and the condition that raises it. Every operation-specific error gets an example, and so does each distinct success response (a different set of response elements).

**Every example MUST be a complete, literal payload: no `...`, no `<placeholder>`, no comments.** A brief copies it byte for byte into a test.

**A transport other than HTTP + JSON** keeps every section of the page: Request and Response syntax show the call in that transport (for an in-process cut, the function signature and a JSON-shaped argument); the Status column holds the transport's error code (a gRPC code, an exception type), or `-` in process; the cut map's Construct line names what replaces endpoint and auth, and its Common errors table drops rows the transport cannot raise.

### Build plan

Fill `templates/brief.md` into `build/` for each side of each cut:

- **Server side** (`<cut #>-server.md`) owns the callee's handler files and the cut's shared request, response and error types. Its tests drive the handler in process.
- **Client side** (`<cut #>-client.md`) owns the client and its call sites in the caller, and imports the shared types. Its tests run the client against a stub transport fed the pages' examples. It Needs the server brief when it imports the types; it Needs nothing when the client defines its own.
- **Test count, both sides:** one test per example; one per common error per handler or client (server: skip errors the handler cannot cause, such as throttling).
- **Existing code:** a `new` operation is red first; an `exists` operation gets a conformance brief (tests from the page, run against today's code, each failure fixed in the code or reported as a page gap); an `external` callee gets a client brief only.
- **Disjoint files:** Owns lists are a plan that `/ari-parallel-play`'s `lane-overlap.zsh` checks at dispatch. Two briefs that would own one file become one brief, named `<cut #>+<cut #>-<side>.md`.
- **Several briefs, no profile:** draft `<repo>/.parallel-play.md` from `$HOME/.claude/skills/ari-parallel-play/templates/repo-profile.md`, with one Groups entry for the subsystem so its briefs land as one chain.

### Commit and dispatch?

Show, in this order: the cut map's path, its Parts and Cuts tables, each brief's path and Owns, the pages changed (update mode), every `> Assumed:` line, files left alone, and what `yes` starts. Then the question:

```
Commit and dispatch? (yes = commit on branch architect/<subsystem> and push, then <n> briefs + 1 end-to-end check;
commit = commit only; no = files stay uncommitted; recommended: yes)
```

- **no** → stop; name the paths.
- **commit**, or a `yes` → commit every file of the design folder (and a drafted profile) in one commit on a new branch `architect/<subsystem>`, per the repo's commit conventions, and push it: briefs start from that branch.
- **yes, one brief** → one general-purpose subagent with the brief's text and the gate (the profile's Gate section, else the repo's typecheck, lint and tests on touched files), then **Verify end to end** once it reports green.
- **yes, several** → hand them to `/ari-parallel-play`:
  1. In a repo with `.beads/`, file one child bead per brief under one epic for the subsystem (`/ari-bead-driven-development`); the `yes` is a directive, so no `needs-advisor`. The beads are the record; the working doc below is only parallel-play's queue.
  2. Create a `/ari-hemingway--structure-working-doc` folder (its Gather pointers). Per brief, `asks.zsh add --id <cut #>-<side> --owner agent:<cut #>-<side> [--needs <server id>]`: Ask quotes Ari's request, Context links the cut map and the bead, Brief is the brief's text.
  3. Add `e2e` with `--owner main --needs <every brief id>`; run `asks.zsh check`. Ari's `yes` accepted this table; do not ask again.
  4. Start `/ari-parallel-play` with the folder, the repo root and the profile.

### When a brief stops

A brief that reports a page gap: show Ari the page, the section and what is missing, and the briefs on that cut, with the recommended fix: amend the page, commit it, and re-dispatch both sides of the cut, naming the other side's tests that cite the changed example. The `e2e` ask stays blocked while any brief is stopped; say which.

### Verify end to end

After every brief is merged, call each operation in the cut map once through its real client against the real server, and record the result in the `e2e` ask (or the reply, for one brief). A failure names the operation and its page; file it as a fix ask for that cut's briefs.
