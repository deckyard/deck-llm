<!-- SPDX-License-Identifier: LGPL-3.0-only -->
<!-- SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev> -->

# Design

## Scope

One chat API over the three model APIs the Deckyard decks cover, so a
program, an agent loop or a tool written once runs on OpenAI™ (and the
servers that speak its API), Anthropic™ and Gemini™: a client, a request
builder for what every vendor has, `chat`, a tool loop, streaming, one
normalised reply and one error.

The deck is a facade over `@deckyard/openai`, `@deckyard/anthropic` and
`@deckyard/gemini`, as `@deckyard/codehost` is over the forges. It covers
the common denominator only. Thinking and effort, prompt caching, images
and documents, safety settings, server tools, batches, embeddings, files
and token counting stay with the vendor decks, reached through
`Request.body` and the vendor client in the `Client`.

## Decisions

- **A facade over decks, not a fourth client.** The vendor decks handle
  authentication, retries, deadlines, reply caps, redaction and their error
  structs. The facade routes and normalises.
- **A conversation stays in its vendor's format.** `Request` is the
  vendor's request document plus the vendor's name; there is no neutral
  message list translated on every call. Translation would lose what the
  APIs require to be sent back unchanged (Anthropic's signed thinking
  blocks, Gemini's thought signatures) and every vendor feature. The cost:
  a conversation cannot move between vendors, and a request or reply used
  with another vendor's client is refused.
- **`Reply` keeps both readings.** The normalised fields are read once,
  when the reply arrives; `raw` is the vendor's document, which `addReply`
  sends back and the vendor deck's readers take.
- **Stop reasons** are mapped to five words (`STOP_REASONS`) with the
  vendor's own word in `vendorStop`. A Gemini reply that names function
  calls but stops with `STOP` is `tools`, as on the other two. A refusal
  (OpenAI's `refusal` or `content_filter`, Anthropic's `refusal`, a Gemini
  block) is `refused` with no text, never an error: the request succeeded.
- **`connect(vendor, apiKey)`** builds the vendor client inside the deck,
  so a program imports only this deck and the vendor can come from a
  configuration file. `fromOpenai`, `fromAnthropic` and `fromGemini` wrap a
  client built with settings `connect` does not take.
- **`vendor(c)`** names the vendor for a `match` that reaches vendor
  features; the vendor client is in its field of the `Client`.
- **The builders** cover what all three have: system text, user and
  assistant text, the length cap (OpenAI's `max_completion_tokens`, the
  current name; Anthropic's `max_tokens` keeps the anthropic deck's 16000
  default, as the API requires one), temperature (0.0 to 2.0, the widest
  range; the API refuses what it does not take), structured output and
  tools. One private `apply` routes every builder, so vendor deck failures
  become `LlmError` in one catch.
- **Tool schemas go to Gemini as `parametersJsonSchema`**
  (`gemini.jsonSchemaTool`), which takes JSON Schema like the other two,
  instead of `parameters` (`gemini.tool`, an OpenAPI subset that refuses
  `additionalProperties`). The same schema then works on every vendor.
- **The facade runs its own tool loop** over each vendor deck's `chat`,
  `addReply` and result builders, rather than calling the vendor decks'
  loops. The handler then sees the same `ToolCall` on every vendor, and
  `toolError` means the same everywhere: Anthropic's own `toolError` is a
  marker its loop recognises, which a handler shared across vendors could
  not return. The loop keeps the vendor loops' rules: a call over the
  vendor client's `maxToolInput` gets a `toolError` without the handler
  (the same words the vendor decks use), Anthropic's `pause_turn` and
  `compaction` are sent back, a handler that throws ends the loop with its
  error, and `"maxTurns"` leaves the last calls answered. OpenAI arguments
  that are not a JSON object are answered the same way instead of reaching
  the handler as `null`.
- **Streaming goes through the vendor decks.** Each has `openStream`,
  `next`, `closeStream` and `streamReply` and puts the whole reply together
  in its non-streamed shape. `Stream` holds the vendor's stream in a field
  of its type, as `Client` holds the client; `next` reads on until a piece
  with text or reasoning (or the end), so a caller sees the same `Chunk`
  on every vendor while Anthropic's typed events and the vendors' tool
  input deltas stay in the vendor streams. Requests, headers, caps,
  idle timeouts, the plain-http refusal and error events are the vendor
  decks'. A stream is never retried: a retry after the reply began would
  repeat text the caller has printed.

## Errors

Every failure is one struct, `LlmError{kind, message, status, vendor, type,
retryAfterMs}`, kind `"llm"` (`ERROR_KIND`). It is rebuilt from the vendor
deck's struct (`OpenaiError`, `AnthropicError`, `GeminiError`): the message
stays as the vendor deck wrote it, `type` is the vendor's error type or
Google's status name, `retryAfterMs` the wait the server asked for. A
failure of another kind inside a vendor deck gets the vendor and that kind
in front of its message. The deck's own checks start `llm: `.

The catch reads `status`, `type`, `googleStatus` and `retryAfterMs` each in
its own `try`, so a plain `Error` without them reads as 0 or `""`, and the
deck never declares a caught value as a vendor struct type. It stays inline
in each exported function that calls a vendor deck: a caught struct cannot
be passed to a helper (no `any` parameter, and `Error` refuses a struct).
Stream failures arrive the same way, from the vendor decks' streams.

The generic kinds `"limit"`, `"timeout"`, `"closed"`, `"cancelled"` and
`"net"` pass through unchanged, and so does whatever a tool handler throws.

## Security and limits

- Keys go only where the vendor decks send them, streams included.
- Caps, deadlines and retries of `chat`, and the caps and idle timeouts of
  a stream, are the vendor decks'.
- Server text in the deck's own messages is cut with control and bidi
  characters replaced.

## Testing and validation

- The suite is a conformance test: every call runs against a loopback
  `httpd` fake of each vendor, given that vendor's canned reply or event
  stream from its API reference, and must give the same normalised value,
  with the expected request line, key header and body.
- Builders: the exact request document of each vendor. Tool loop: two
  turns on every vendor, the result turns as each API wants them,
  `toolError` (Anthropic `is_error`), the context, a throwing handler,
  `maxTurns`, the input cap, malformed OpenAI arguments, Anthropic's
  `pause_turn`. Streaming: text and tool-call streams put together into
  the vendor's reply and sent back, Gemini's part joining and blocked
  prompts, a refused stream, a reply that is no stream, error events,
  malformed events, a stream cut short, plain http, Azure's deployment
  URL: the same cases on every vendor through the vendor decks' streams.
- Errors: a 429 with `retry-after` on every vendor, a vendor deck's local
  refusal, `"net"` from a closed port.
- No live API was called for this release; the canned replies follow the
  vendors' API references.
- The overlays pass from a bare copy of `src/` plus `vendor/`.

## Known limitations and open questions

- A conversation cannot move between vendors.
- Images, documents and other content parts are not in the neutral
  builders; add them on `Request.body` with the vendor deck.
- Streaming reads the first OpenAI choice and Gemini candidate only.
- `strict` tool mode is not set by `addTool` (Gemini has none); a program
  that wants it adds the vendor deck's tool to `Request.body`.

## Dependencies on the interpreter

Floor `>=0.30.0`, the floor of `@deckyard/openai` 0.4.0 (the vendor decks'
streams use the `sse` module and `http.openStream`, M30.9, of 0.29.0),
capability `net`. `[decks]`: `@deckyard/openai`,
`@deckyard/anthropic` and `@deckyard/gemini`, `>=0.4.0` each, the first
releases that stream (and gemini's `jsonSchemaTool`). They are vendored from their released tags, so unreleased changes
in them are invisible here until released. From Jennifer's milestones:
M28.57 (the error conventions), M28.65 (transport failures as
`net.NetError`, kind `"net"`, passed on), M30.9 (streaming HTTP responses
and server-sent events).
