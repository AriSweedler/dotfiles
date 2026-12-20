# {{Subsystem}}

{{One paragraph: what the subsystem does, who calls it, and what it must never do.}}

## Parts

| Part | Owns (state) | Runs as | Calls |
|---|---|---|---|
| {{part}} | {{the state only this part writes, or none}} | {{process, job, library}} | {{parts it calls, or -}} |

## Diagram

{{The /ari-diagram-mermaid markdown_svg line, for three or more parts; else delete this section.}}

## Cuts

| # | Caller → Callee | Transport | Client | Operations (new / exists / external) |
|---|---|---|---|---|
| 1 | {{caller}} → {{callee}} | {{HTTP + JSON}} | {{ClientName}} | [{{Operation}}](api/{{callee}}/{{Operation}}.md) ({{new}}) |

## Clients

### {{ClientName}} (cut {{#}}: {{caller}} → {{callee}})

- **Construct:** `{{ClientName}}({{endpoint}}, {{auth}}, timeout={{seconds}}s)` — or, for another transport, what replaces endpoint and auth.
- **Methods:** one per operation, request in, response or typed error out:
  - `{{operationName}}({{Operation}}Request) → {{Operation}}Response` — [{{Operation}}](api/{{callee}}/{{Operation}}.md)
- **Holds:** no state, cache, business rule, retries or fallback.

## Common errors

Every operation can return these; pages list only their own. Drop a row the transport cannot raise.

| Error | Status | Retryable | When |
|---|---|---|---|
| `ValidationError` | 400 | no | A field is missing, mistyped or out of its constraints. |
| `UnauthorizedError` | 401 | no | The credentials are missing or invalid. |
| `ThrottlingError` | 429 | yes | The caller exceeded its rate. |
| `InternalError` | 500 | yes | The callee failed. |
