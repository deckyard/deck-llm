# @deckyard/llm

One chat API over OpenAI™, Anthropic™ and Google™ Gemini™, so a program
builds a request, chats, runs a tool loop or streams a reply the same way on
any of them, and the vendor can come from a configuration file. The deck is
a facade over [`@deckyard/openai`](https://github.com/deckyard/deck-openai),
[`@deckyard/anthropic`](https://github.com/deckyard/deck-anthropic) and
[`@deckyard/gemini`](https://github.com/deckyard/deck-gemini), which do the
talking: authentication, retries, deadlines, caps and errors stay theirs.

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

## Guides

| Page | What it covers |
|---|---|
| [Requests stay in the vendor's format](requests.md) | the builders per vendor, and vendor features on top |
| [Replies](replies.md) | the normalised reading and the vendor's own reply |
| [Tools](tools.md) | tool definitions, the tool loop, results by hand |
| [Streaming](streaming.md) | replies read as they are generated |
| [Errors](errors.md) | `LlmError` and what each vendor's failures become |

## Trademarks

OpenAI™ is a trademark of OpenAI OpCo, LLC. Anthropic™ and Claude™ are
trademarks of Anthropic, PBC. Google™ and Gemini™ are trademarks of Google
LLC. Azure™ is a trademark of the Microsoft group of companies. Other
product and company names, such as Ollama™, may be trademarks of their
respective owners. They are used only to identify the products this deck
works with. This deck is an independent project, not affiliated with,
sponsored or endorsed by OpenAI, Anthropic, Google or Microsoft.
