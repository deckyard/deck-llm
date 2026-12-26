# @deckyard/llm

[![test](https://github.com/deckyard/deck-llm/actions/workflows/test.yml/badge.svg)](https://github.com/deckyard/deck-llm/actions/workflows/test.yml)
[![Documentation](https://img.shields.io/badge/docs-github%20pages-blue)](https://deckyard.github.io/deck-llm/)
[![release](https://img.shields.io/github/v/release/deckyard/deck-llm)](https://github.com/deckyard/deck-llm/releases/latest)

One chat API over OpenAI™, Anthropic™ and Google™ Gemini™ for
[Jennifer](https://jennifer-lang.dev/) programs: the same code builds a
request, chats, runs a tool loop or streams a reply on any of them. It is a
facade over [`@deckyard/openai`](https://github.com/deckyard/deck-openai),
[`@deckyard/anthropic`](https://github.com/deckyard/deck-anthropic) and
[`@deckyard/gemini`](https://github.com/deckyard/deck-gemini): a
conversation stays in its vendor's format, replies are read into one
normalised shape (text, reasoning, tool calls, stop reason, token counts),
every failure is one `LlmError`, and the vendor client stays at hand for
what only one vendor has.

This deck is part of [Deckyard](https://github.com/deckyard), community decks for [Jennifer](https://jennifer-lang.dev/).

**[Documentation](https://deckyard.github.io/deck-llm/)**

## Install

```sh
jvc add @deckyard/llm
```

This vendors the deck to `vendor/deckyard/llm/`, and its three vendor decks
beside it. Without `jvc`, unpack the `src/` subtree of each release archive
(`deckyard-<deck>-<version>.tar.gz`) to `vendor/deckyard/<deck>/`.

## Usage

```jennifer
use io;
use os;
import "@deckyard/llm/" as llm;

def c as llm.Client init llm.connect(os.getEnv("LLM_VENDOR"), os.getEnv("LLM_API_KEY"));
def req as llm.Request init llm.newRequest($c, os.getEnv("LLM_MODEL"));
$req = llm.addUserText($req, "Why is the sky blue?");
def reply as llm.Reply init llm.chat($c, $req);
io.printf("%s\n[%s, %d tokens]\n", $reply.text, $reply.stop, $reply.usage.totalTokens);

# a streamed reply
def s as llm.Stream init llm.openStream($c, llm.addUserText(llm.addReply($req, $reply), "Shorter?"));
while (true) {
    def ch as llm.Chunk init llm.next($s);
    $s = $ch.stream;
    if ($ch.done) {
        break;
    }
    io.printf("%s", $ch.text);
}
```

`connect(vendor, apiKey)` takes `openai`, `anthropic` or `gemini`; for
Azure™ OpenAI, a local OpenAI-compatible server, timeouts or retries, build
the client with the vendor deck and wrap it with `fromOpenai`,
`fromAnthropic` or `fromGemini`. `runTools` runs the tool loop with one
handler on every vendor.

## Requirements

Jennifer 0.30.0 or newer, with the `net` capability (it talks HTTPS to the
model APIs); not usable on
`jennifer-tiny`. Depends on `@deckyard/openai`, `@deckyard/anthropic` and
`@deckyard/gemini` (`>=0.5.0` each, the releases that keep the API key and
URL secrets out of error messages); run
`tools/vendor-deps.sh` once before the gate.

## Development

```sh
tools/check-all.sh                   # the full gate, as CI runs it
jennifer test src/llm_test.j         # the test overlay
tools/check-docs.sh                  # docs against the code
tools/pack.sh dist                   # build the release archive
```

## Trademarks

OpenAI™ is a trademark of OpenAI OpCo, LLC. Anthropic™ and Claude™ are
trademarks of Anthropic, PBC. Google™ and Gemini™ are trademarks of Google
LLC. Azure™ is a trademark of the Microsoft group of companies. Other
product and company names may be trademarks of their respective owners.
They are used only to identify the products this deck works with. This deck
is an independent project, not affiliated with, sponsored or endorsed by
OpenAI, Anthropic, Google or Microsoft.

## Licence

LGPL-3.0-only, see [LICENSE](LICENSE). Copyright (C) 2026 mplx &lt;mplx@jennifer-lang.dev&gt;.

`tools/check-headers.sh` checks every source file's SPDX header against
`deck.toml`.
