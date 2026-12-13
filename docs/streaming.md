<!-- SPDX-License-Identifier: LGPL-3.0-only -->
<!-- SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev> -->

# Streaming

A streamed reply arrives as it is generated. The deck streams through the
vendor decks' own streams (`openai.openStream`, `anthropic.openStream`,
`gemini.openStream`), so the vendor client's settings, checks and error
handling apply as for `chat`.

```jennifer
use io;
import "@deckyard/llm/" as llm;

def s as llm.Stream init llm.openStream($c, $req);
while (true) {
    def ch as llm.Chunk init llm.next($s);
    $s = $ch.stream;
    if ($ch.done) {
        break;
    }
    io.printf("%s", $ch.text);
}
def reply as llm.Reply init llm.streamReply($s);
$req = llm.addReply($req, $reply);
```

`openStream` returns once the API has accepted the request; a refusal is
an `LlmError` with its status, as from `chat`. Each `next` returns a
`Chunk` with the text (`text`) or reasoning (`reasoning`) that arrived;
events without text, such as tool input or signatures, are taken in on the
way. At the end of the reply a chunk is `done`, and `streamReply` gives the
whole reply: the vendor deck puts `raw` together in its own format, so the
reply's tool calls, thinking blocks and thought signatures go back with
`addReply` as a whole one would. The vendor deck's stream is in its field
of the `Stream` (`$s.anthropic`, ...) for anything the chunks leave out.

| Vendor | Request | End of the reply |
|---|---|---|
| OpenAI™ | `POST /chat/completions` with `stream` and `stream_options.include_usage` | `data: [DONE]` |
| Anthropic™ | `POST /v1/messages` with `stream` | `message_stop` |
| Gemini™ | `POST /v1beta/<model>:streamGenerateContent?alt=sse` | the end of the stream, after a finish reason |

| Situation | Result |
|---|---|
| the API refuses the request | `LlmError` with the status, the error's message and type, the `retry-after` wait |
| a 200 that is not an event stream | `LlmError` |
| an error event after the reply began (overloaded) | `LlmError` with the event's type, its status as the vendor deck reports it |
| a malformed event | `LlmError` |
| the stream ends before the reply did | kind `"closed"` |
| a stalled stream, one over the vendor client's cap | kind `"timeout"`, `"limit"` |

A stream is never retried. `closeStream` ends one early; from another task
it ends a `next` waiting there with kind `"closed"`. OpenAI and Gemini
stream the first choice or candidate only.
