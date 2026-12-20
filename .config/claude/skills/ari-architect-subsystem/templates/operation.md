# {{Operation}}

{{One sentence: what the operation does.}} Part: {{callee}}. Client method: `{{ClientName}}.{{operationName}}`.

Idempotent: {{one of the two lines below; delete the other}}
- yes — a repeat with the same `IdempotencyKey` returns the first response; `IdempotencyKey` is a required request parameter.
- no — each call {{its side effect}}.

## Request syntax

```http
{{METHOD}} /{{path}} HTTP/1.1
Content-Type: application/json

{
  "{{FieldName}}": "{{string}}"
}
```

## Request parameters

| Name | Type | Required | Constraints | Description |
|---|---|---|---|---|
| `{{FieldName}}` | {{String}} | {{yes}} | {{1–256 characters}} | {{what it means}} |

## Response syntax

```http
HTTP/1.1 {{200}}
Content-Type: application/json

{
  "{{FieldName}}": "{{string}}"
}
```

## Response elements

| Name | Type | Always present | Description |
|---|---|---|---|
| `{{FieldName}}` | {{String}} | {{yes}} | {{what it means}} |

## Errors

Besides the [common errors](../../README.md#common-errors):

| Error | Status | Retryable | When |
|---|---|---|---|
| `{{NotFoundError}}` | {{404}} | {{no}} | {{the exact condition}} |

## Examples

Complete, literal payloads: no `...`, no placeholders, no comments. The briefs copy each one into a test.

### Example 1: {{a success}}

```http
{{METHOD}} /{{path}} HTTP/1.1
Content-Type: application/json

{"{{FieldName}}": "{{value}}"}
```

```http
HTTP/1.1 {{200}}
Content-Type: application/json

{"{{FieldName}}": "{{value}}"}
```

### Example 2: {{an operation-specific error}}

```http
{{METHOD}} /{{path}} HTTP/1.1
Content-Type: application/json

{"{{FieldName}}": "{{value that triggers it}}"}
```

```http
HTTP/1.1 {{404}}
Content-Type: application/json

{"Error": "{{NotFoundError}}", "Message": "{{message}}"}
```

## See also

- [Cut map](../../README.md) · {{related operations}}
