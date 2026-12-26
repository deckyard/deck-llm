# Replies

`chat` returns a `Reply`: the normalised reading and the vendor's own
document in `raw`.

| Field | Read from |
|---|---|
| `text` | the first choice's content, the text blocks, the first candidate's text parts |
| `reasoning` | `reasoning_content` (compatible servers), thinking blocks, thought parts |
| `toolCalls` | `tool_calls`, `tool_use` blocks, `functionCall` parts |
| `stop` | normalised, below |
| `vendorStop` | `finish_reason`, `stop_reason`, `finishReason` or the block reason |
| `usage` | the token counts, alike on every vendor: Gemini's thinking counts as output, its tool-use prompt as input |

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
