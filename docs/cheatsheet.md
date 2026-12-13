<!-- SPDX-License-Identifier: LGPL-3.0-only -->
<!-- SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev> -->

# llm cheatsheet

Every export of `@deckyard/llm`. Guides are listed in
[the introduction](index.md).

```jennifer
import "@deckyard/llm/" as llm;
```

A `c` argument is a `Client`, a `req` a `Request`, a `reply` a `Reply`, a
`s` a `Stream`. Every failure is an `LlmError` (kind `"llm"`, with the HTTP
`status`, the `vendor`, the vendor's error `type` and the `retryAfterMs` the
server asked for); the generic kinds `"limit"`, `"timeout"`, `"closed"`,
`"cancelled"` and `"net"` (a `net.NetError`) pass through unchanged, and so
does whatever a tool handler throws.

## Constants

| Constant | Value | Meaning |
|---|---|---|
| `ERROR_KIND` | `"llm"` | the `kind` of every error of the deck's own |
| `VENDORS` | `["openai", "anthropic", "gemini"]` | the vendors a `Client` can hold |
| `STOP_REASONS` | `["stop", "length", "tools", "refused", "other"]` | the normalised `Reply.stop` |

## The client

| Function | Returns | Does |
|---|---|---|
| `connect(vendor, apiKey)` | `Client` | a client by vendor name with the vendor deck's defaults |
| `fromOpenai(c)` | `Client` | wrap an `openai.Client` (Azure, a compatible server, timeouts, ...) |
| `fromAnthropic(c)` | `Client` | wrap an `anthropic.Client` |
| `fromGemini(c)` | `Client` | wrap a `gemini.Client` |
| `vendor(c)` | `string` | `openai`, `anthropic` or `gemini`; `""` for a zero `Client` |
| `models(c)` | `list of string` | the model ids the key may use (Gemini's without `models/`) |

## Requests

| Function | Returns | Does |
|---|---|---|
| `newRequest(c, model)` | `Request` | a request for the client's vendor, no turns yet |
| `withSystem(req, text)` | `Request` | the system instructions |
| `addUserText(req, text)` | `Request` | a user turn of text |
| `addAssistantText(req, text)` | `Request` | an assistant turn of text |
| `addReply(req, reply)` | `Request` | a reply as the model's turn, unchanged |
| `withMaxTokens(req, n)` | `Request` | the reply's length cap: `max_completion_tokens`, `max_tokens`, `maxOutputTokens` |
| `withTemperature(req, t)` | `Request` | the sampling temperature, 0.0 to 2.0 |
| `withJsonSchema(req, name, schema)` | `Request` | structured output following a JSON Schema |

## Chatting

| Function | Returns | Does |
|---|---|---|
| `chat(c, req)` | `Reply` | send the request, read the reply whole |
| `parsed(reply)` | `json.Value` | the reply's text as JSON; throws on a refusal, a cut-off reply or non-JSON |

## Tools

| Function | Returns | Does |
|---|---|---|
| `tool(name, description, schema)` | `Tool` | a tool definition with a JSON Schema of its arguments |
| `addTool(req, t)` | `Request` | offer one tool |
| `addTools(req, tools)` | `Request` | offer several tools |
| `toolText(text)` | `json.Value` | a handler's answer as text |
| `toolError(message)` | `json.Value` | a handler's failure the model can recover from: `{"error": message}` |
| `addToolResults(req, calls, results)` | `Request` | one result per call, in order, as one turn |
| `runTools(c, req, handler, maxTurns)` | `ToolRun` | the tool loop; `handler(name, input)` returns a `json.Value` |
| `runToolsWith(c, req, handler, context, maxTurns)` | `ToolRun` | the same, `handler(name, input, context)` |

## Streaming

| Function | Returns | Does |
|---|---|---|
| `openStream(c, req)` | `Stream` | send the request with streaming on, return when the reply begins |
| `next(s)` | `Chunk` | the next text or reasoning; `done` at the end |
| `closeStream(s)` | `null` | end a stream early (safe twice) |
| `streamReply(s)` | `Reply` | the whole reply of a done stream, as `chat` returns it |

## Types

### `Client`

| Field | Meaning |
|---|---|
| `vendor as string` | `openai`, `anthropic` or `gemini` |
| `openai as openai.Client` | the OpenAI™ (or compatible) client |
| `anthropic as anthropic.Client` | the Anthropic™ client |
| `gemini as gemini.Client` | the Gemini™ client |

### `LlmError`

| Field | Meaning |
|---|---|
| `kind as string` | always `"llm"` |
| `message as string` | what failed, starting with `openai: `, `anthropic: `, `gemini: ` or `llm: ` |
| `status as int` | the HTTP status; 0 when no answer was read and for a local check; 200 for an error event in a stream |
| `vendor as string` | the vendor; `""` for a check that needs none |
| `type as string` | the vendor's error type (`rate_limit_error`, `RESOURCE_EXHAUSTED`, ...), `""` for none |
| `retryAfterMs as int` | the wait the server asked for, ms; 0 when none |

### `Request`

| Field | Meaning |
|---|---|
| `vendor as string` | the vendor it was made for |
| `body as json.Value` | the vendor's request document, the conversation included |

### `Usage`

| Field | Meaning |
|---|---|
| `inputTokens as int` | the whole prompt, cached tokens included |
| `outputTokens as int` | generated, reasoning included |
| `totalTokens as int` | input and output together |
| `cachedTokens as int` | the part of `inputTokens` read from a cache |
| `reasoningTokens as int` | the part of `outputTokens` spent reasoning |

### `ToolCall`

| Field | Meaning |
|---|---|
| `id as string` | the call's id; `""` when the vendor sent none |
| `name as string` | the tool |
| `input as json.Value` | the arguments, an object; JSON `null` when they were not one or over the cap |

### `Reply`

| Field | Meaning |
|---|---|
| `vendor as string` | the vendor that answered |
| `text as string` | the answer's text, `""` for none |
| `reasoning as string` | the reasoning returned as text, `""` for none |
| `toolCalls as list of ToolCall` | the tool calls, in order |
| `stop as string` | one of `STOP_REASONS` |
| `vendorStop as string` | the vendor's own word for it |
| `usage as Usage` | the token counts |
| `raw as json.Value` | the vendor's reply document |

### `Tool`

| Field | Meaning |
|---|---|
| `name as string` | the name the model calls it by |
| `description as string` | what it does, for the model |
| `schema as json.Value` | a JSON Schema of its arguments |

### `ToolRun`

| Field | Meaning |
|---|---|
| `reply as Reply` | the last reply |
| `request as Request` | the conversation, ready for the next turn |
| `turns as int` | the requests sent |
| `calls as int` | the tool calls the handler ran |
| `usage as Usage` | the token counts of every reply, summed |
| `stopped as string` | `""` when the model finished, `"maxTurns"` when the loop ran out of turns |

### `Stream`

| Field | Meaning |
|---|---|
| `vendor as string` | the vendor |
| `openai as openai.Stream` | the OpenAI stream |
| `anthropic as anthropic.Stream` | the Anthropic stream |
| `gemini as gemini.Stream` | the Gemini stream |
| `done as bool` | whether the reply has ended |

### `Chunk`

| Field | Meaning |
|---|---|
| `text as string` | answer text that arrived |
| `reasoning as string` | reasoning text that arrived |
| `done as bool` | whether the reply has ended |
| `stream as Stream` | the stream to read on from |
