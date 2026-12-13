<!-- SPDX-License-Identifier: LGPL-3.0-only -->
<!-- SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev> -->

# @deckyard/llm

One chat API over OpenAI™, Anthropic™ and Google™ Gemini™, so a program
builds a request, chats, runs a tool loop or streams a reply the same way on
any of them, and the vendor can come from a configuration file. The deck is
a facade over [`@deckyard/openai`](https://github.com/deckyard/deck-openai),
[`@deckyard/anthropic`](https://github.com/deckyard/deck-anthropic) and
[`@deckyard/gemini`](https://github.com/deckyard/deck-gemini), which do the
talking: authentication, retries, deadlines, caps and errors stay theirs.

| Guide | Covers |
|---|---|
| this page | clients, requests, replies, errors, vendor features |
| [Tools](tools.md) | tool definitions, the tool loop, results by hand |
| [Streaming](streaming.md) | replies read as they are generated |
| [Cheatsheet](cheatsheet.md) | every export |
| [Design](design.md) | decisions and why |

## Conventions

Snippets assume this import:

```jennifer
import "@deckyard/llm/" as llm;
```

## A first request

```jennifer
use io;
use os;
import "@deckyard/llm/" as llm;

def c as llm.Client init llm.connect("anthropic", os.getEnv("ANTHROPIC_API_KEY"));
def req as llm.Request init llm.newRequest($c, "claude-opus-5-5");
$req = llm.withSystem($req, "Answer in one sentence.");
$req = llm.addUserText($req, "Why is the sky blue?");
def reply as llm.Reply init llm.chat($c, $req);
io.printf("%s\n", $reply.text);
```

`connect(vendor, apiKey)` takes `openai`, `anthropic` or `gemini` and builds
the vendor deck's client with its defaults. For anything else (another base
URL, Azure™ OpenAI, a local OpenAI-compatible server such as Ollama™, a CA
certificate, timeouts, retries) build the client with the vendor deck and
wrap it:

```jennifer
import "@deckyard/openai/" as openai;
import "@deckyard/llm/" as llm;

def local as llm.Client init llm.fromOpenai(openai.withBaseUrl(openai.client(""), "http://127.0.0.1:11434/v1"));
```

## Requests stay in the vendor's format

A `Request` is the vendor's own request document (`body`) and the vendor it
was made for. The builders write each vendor's fields:

| Builder | OpenAI | Anthropic | Gemini |
|---|---|---|---|
| `withSystem` | first `system` message | `system` | `systemInstruction` |
| `addUserText`, `addAssistantText` | `messages[]` | `messages[]` | `contents[]` (`model` role) |
| `withMaxTokens` | `max_completion_tokens` | `max_tokens` (16000 by default) | `generationConfig.maxOutputTokens` |
| `withTemperature` | `temperature` | `temperature` | `generationConfig.temperature` |
| `withJsonSchema` | `response_format`, `strict` | `output_config.format` | `responseJsonSchema` |
| `addTool` | function tool | tool with `input_schema` | `parametersJsonSchema` |

`addReply` puts a reply back into the conversation unchanged: Anthropic's
thinking blocks and Gemini's thought signatures, which the next request must
carry, stay where the API wants them. A request or reply of one vendor used
with another's client is refused.

## Replies

`chat` returns a `Reply`: the normalised reading and the vendor's own
document in `raw`.

| Field | Read from |
|---|---|
| `text` | the first choice's content, the text blocks, the first candidate's text parts |
| `reasoning` | `reasoning_content` (compatible servers), thinking blocks, thought parts |
| `toolCalls` | `tool_calls`, `tool_use` blocks, `functionCall` parts |
| `stop` | normalised, below |
| `vendorStop` | `finish_reason`, `stop_reason`, `finishReason` or the block reason |
| `usage` | the vendor deck's `usage`, cached and reasoning tokens included |

| `stop` | OpenAI | Anthropic | Gemini |
|---|---|---|---|
| `stop` | `stop` | `end_turn`, `stop_sequence` | `STOP` |
| `length` | `length` | `max_tokens`, `model_context_window_exceeded` | `MAX_TOKENS` |
| `tools` | `tool_calls` | `tool_use` | `STOP` with function calls |
| `refused` | `content_filter`, a `refusal` | `refusal` | a blocked prompt or answer (`SAFETY`, `RECITATION`, ...) |
| `other` | anything else | `pause_turn`, `compaction`, ... | anything else |

A Gemini block is a reply with `stop` `refused`, not an error, as on the
other two. `parsed(reply)` reads the text of a `withJsonSchema` request as
JSON and throws when the reply was refused or cut off.

## Vendor features

Thinking, effort, prompt caching, safety settings, images, documents,
server tools and the rest stay with the vendor decks. Set them on
`Request.body` with the vendor deck; the client of the vendor is in its
field of the `Client`:

```jennifer
import "@deckyard/anthropic/" as anthropic;
import "@deckyard/gemini/" as gemini;
import "@deckyard/llm/" as llm;

match (llm.vendor($c)) {
    when "anthropic" { $req.body = anthropic.withThinking($req.body, "summarized"); }
    when "gemini" { $req.body = gemini.withThinkingLevel($req.body, "high"); }
}
def n as int init anthropic.countTokens($c.anthropic, $req.body);
```

`models(c)` lists the model ids the key may use.

## Errors

Every failure is an `LlmError` (kind `"llm"`):

| Field | Holds |
|---|---|
| `message` | the vendor deck's message (`openai: `, `anthropic: `, `gemini: `), or `llm: ` for the deck's own checks |
| `status` | the HTTP status; 0 when no answer was read and for a local check |
| `vendor` | the vendor |
| `type` | the vendor's error type: `rate_limit_error`, `overloaded_error`, `RESOURCE_EXHAUSTED`, ... |
| `retryAfterMs` | the wait the server asked for |

The generic kinds `"limit"` (a reply over the vendor deck's cap),
`"timeout"`, `"closed"`, `"cancelled"` and `"net"` (a `net.NetError`) pass
through unchanged. The vendor decks have retried what they retry before an
error reaches the caller.

```jennifer
use io;
import "@deckyard/llm/" as llm;

try {
    io.printf("%s\n", llm.chat($c, $req).text);
} catch (e) {
    if ($e.kind != "llm") {
        throw $e;
    }
    def le as llm.LlmError init $e;
    io.printf("%s failed with HTTP %d (%s)\n", $le.vendor, $le.status, $le.type);
}
```

## Trademarks

OpenAI™ is a trademark of OpenAI OpCo, LLC. Anthropic™ and Claude™ are
trademarks of Anthropic, PBC. Google™ and Gemini™ are trademarks of Google
LLC. Azure™ is a trademark of the Microsoft group of companies. Other
product and company names, such as Ollama™, may be trademarks of their
respective owners. They are used only to identify the products this deck
works with. This deck is an independent project, not affiliated with,
sponsored or endorsed by OpenAI, Anthropic, Google or Microsoft.
