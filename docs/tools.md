# Tools

A tool is a function the model may ask the program to run. `tool(name,
description, schema)` defines one with a JSON Schema of its arguments;
`addTool` offers it in a request, written in the vendor's format (OpenAI™
function tools, Anthropic™ `input_schema`, Gemini™ `parametersJsonSchema`).

## The tool loop

```jennifer
use json;
use maps;
import "@deckyard/llm/" as llm;

def const WEATHER as map of string to string init {"Paris": "18 C, sunny"};

func runTool(name as string, input as json.Value) as json.Value {
    def city as string init json.asString($input, "/city");
    if (not maps.has(WEATHER, $city)) {
        return llm.toolError("no weather for " + $city);
    }
    return llm.toolText(WEATHER[$city]);
}

def schema as json.Value init json.decode('{"type": "object", "properties": {"city": {"type": "string"}}, "required": ["city"]}');
$req = llm.addTool($req, llm.tool("getWeather", "The weather in a city now.", $schema));
def run as llm.ToolRun init llm.runTools($c, $req, runTool, 10);
```

`runTools` sends the request; while the reply asks for tools, it runs each
call through the handler, adds the reply and every result, and sends again.
It ends at a reply without tool calls (`stopped` `""`) or after `maxTurns`
requests (`stopped` `"maxTurns"`; the last calls are answered, so
`$run.request` can go on with another `runTools`). Anthropic's `pause_turn`
and `compaction` stops (server tools, compaction) are sent back as they
are and count as turns. A Gemini reply without content (a blocked prompt)
ends the loop too: read `$run.reply.stop`; `$run.request` is then the
conversation without it.

| Handler returns | The model gets |
|---|---|
| `toolText(text)` | the text (Gemini: `{"result": text}`) |
| `toolError(message)` | an error result: Anthropic's `is_error` with the message; `{"error": message}` on the others |
| any other JSON | its JSON (Gemini: an object as it is, anything else as `{"result": ...}`) |
| a throw | nothing: the loop ends with that error, unchanged |

A call whose input is over the vendor deck's tool input cap
(`withMaxToolInput`, 1 MiB by default), or whose OpenAI arguments are not a
JSON object, is answered with a `toolError` without calling the handler.
`$run.calls` counts the calls the handler ran; `$run.usage` sums every
reply's tokens.

Jennifer has no closures: the handler is a top-level function. For
settings, use `runToolsWith(c, req, handler, context, maxTurns)`, whose
handler takes a third argument, the same `json.Value` on every call.

## Results by hand

For a loop of the program's own, read `$reply.toolCalls` and answer them
with `addToolResults`, after the reply itself:

```jennifer
import "@deckyard/llm/" as llm;

def reply as llm.Reply init llm.chat($c, $req);
if ($reply.stop == "tools") {
    def results as list of json.Value init [];
    for (def call in $reply.toolCalls) {
        $results[] = runTool($call.name, $call.input);
    }
    $req = llm.addToolResults(llm.addReply($req, $reply), $reply.toolCalls, $results);
    $reply = llm.chat($c, $req);
}
```

All results of one reply go into one turn, in the calls' order, as every
API wants.

## Schemas

The schema goes to every vendor as JSON Schema. OpenAI's and Anthropic's
`strict` tool mode is not set by `addTool`. For it, build the tool with the
vendor deck and add it to `Request.body` there:

```jennifer
import "@deckyard/openai/" as openai;

$req.body = openai.addTool($req.body, openai.withStrict(openai.tool("getWeather", "The weather now.", $schema)));
```

For structured output from the reply itself, see `withJsonSchema` on the
[introduction](index.md).
