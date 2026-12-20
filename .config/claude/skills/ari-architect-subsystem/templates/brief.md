# Cut {{#}} {{server | client}} side: {{caller}} → {{callee}}

You build one side of one cut of {{Subsystem}}, in {{repo root}}, on branch {{architect/<subsystem> or its lane branch}}. The contract is the reference; read it first: {{docs root}}/{{subsystem}}/README.md (the cut map) and each page below.

## Owns

{{Files and directories this brief alone may create or edit; for new code, the paths you will create, following the repo's layout (e.g. src/notifier/handlers/send_notification.py).}} Touch nothing else; a needed change elsewhere goes in your Result.

**NEVER edit anything under {{docs root}}/{{subsystem}}/, and NEVER invent a field, error, status or default.**

## Implements

- [{{Operation}}]({{docs root}}/{{subsystem}}/api/{{callee}}/{{Operation}}.md) ({{new | exists}})

## The client is thin (client side only; delete on the server side)

- Exactly one method per operation: encode, send, decode, map each documented error to its typed error, apply the cut map's timeout. Nothing else.
- NEVER add retries, backoff, caching or fallbacks, even for an error marked `Retryable: yes`: that column tells the caller it may retry.
- NEVER keep state between calls beyond endpoint, auth and timeout.
- A retry or cache the caller needs goes in caller code you own, or in your Result.

## Tests first

**You MUST NOT write implementation code until step 3 is in your Result.** (An `exists` operation skips steps 1 and 3: run the tests against today's code and fix each failure, or report it as a page gap.)

1. Write a stub for every {{handler | client method}} that compiles and returns a wrong but well-typed value.
2. Write one test per example on each page, and one per error in the cut map's Common errors table ({{server: drive the handler in process; skip errors it cannot cause, such as throttling | client: run the client against a stub transport fed the page's examples and each error as `{"Error": "<Name>", "Message": "x"}`}}). Copy each payload byte for byte, and name the page and example in the test (`test_SendNotification__example_2_RecipientUnreachableError`).
3. Run them. Every test MUST fail on an assertion: a compile or import error means fix the stubs; a pass means the test is broken, so fix it. Record the run (command and summary, e.g. `6 failed, 0 errors`) in your Result.
4. Only now implement, until every test passes.

## When a page is wrong or silent

Stop that operation and finish the others. Add it to your Result under **Page gaps**: page path, section, what is missing, what you need. Run the gate on what you finished, and do not report the brief done.

## Done when

Every test passes, the gate is green, and the Result holds the red run, the green run, the files changed, and any page gaps.
