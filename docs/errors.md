# Errors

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
