# Requests stay in the vendor's format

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
