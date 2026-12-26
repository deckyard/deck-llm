# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.30.0

# llm - tools: tool definitions, tool results and the tool loop. Spliced
# into llm.j via include.

# a tool or schema name every vendor takes (OpenAI's rule is the narrowest)
def const TOOL_NAME as string init '^[A-Za-z_][A-Za-z0-9_-]{0,63}$';

/**
 * A tool to offer the model, in no vendor's format yet; `addTool` writes
 * it into a request.
 *
 * @field name {string} the name the model calls it by
 * @field description {string} what it does and when to use it
 * @field schema {json.Value} a JSON Schema of its arguments, an object
 *   schema
 */
export def struct Tool {
    name as string,
    description as string,
    schema as json.Value
};

/**
 * The end of a tool loop.
 *
 * @field reply {Reply} the last reply: the one without tool calls, or the
 *   one the loop stopped at
 * @field request {Request} the conversation with every turn, the last
 *   reply included (after `"maxTurns"`, its tool results too); a Gemini
 *   reply without content, such as a blocked one, has no turn to add
 * @field turns {int} the requests sent
 * @field calls {int} the tool calls the handler ran
 * @field usage {Usage} the token counts of every reply, summed
 * @field stopped {string} "" when the model finished, `"maxTurns"` when
 *   the loop ran out of turns
 */
export def struct ToolRun {
    reply as Reply,
    request as Request,
    turns as int,
    calls as int,
    usage as Usage,
    stopped as string
};

/**
 * A tool definition. The schema goes to every vendor as JSON Schema
 * (Gemini's `parametersJsonSchema`); `strict` tool use is left to the
 * vendor decks, through `Request.body`.
 *
 * @param name {string} 1 to 64 letters, digits, `_` and `-`, starting with
 *   a letter or `_`
 * @param description {string} what it does, for the model
 * @param schema {json.Value} a JSON Schema of the arguments, an object
 *   schema
 * @return {Tool} the tool
 * @throws {LlmError} kind `"llm"` when the name or schema is malformed
 * @example
 *   def weather as llm.Tool init llm.tool("getWeather", "The weather in a city now.",
 *       json.decode('{"type": "object", "properties": {"city": {"type": "string"}}, ' +
 *           '"required": ["city"]}'));
 */
export func tool(name as string, description as string, schema as json.Value) as Tool {
    if (not regex.matches(TOOL_NAME, $name)) {
        fail(
            "",
            "a tool name is 1 to 64 letters, digits, _ and -, starting with a letter or _, got " +
                shown($name));
    }
    if (json.typeOf($schema) != "map") {
        fail(
            "",
            "the schema of " + shown($name) + " is a " + json.typeOf($schema) + ", not an object");
    }
    return Tool{name: $name, description: $description, schema: $schema};
}

/**
 * The request offering one more tool.
 *
 * @param req {Request} the request
 * @param t {Tool} the tool, from `tool`
 * @return {Request} the request
 * @throws {LlmError} kind `"llm"` when a tool of that name is offered
 *   already (Gemini) or the vendor deck refuses it
 */
export func addTool(req as Request, t as Tool) as Request {
    def v as json.Value init json.map();
    $v = json.set($v, "/name", $t.name);
    $v = json.set($v, "/description", $t.description);
    $v = json.set($v, "/schema", $t.schema);
    return apply($req, "tool", "", 0, 0.0, $v);
}

/**
 * The request offering several more tools, in order.
 *
 * @param req {Request} the request
 * @param tools {list of Tool} the tools
 * @return {Request} the request
 * @throws {LlmError} kind `"llm"` as `addTool`
 */
export func addTools(req as Request, tools as list of Tool) as Request {
    def r as Request init $req;
    for (def t in $tools) {
        $r = addTool($r, $t);
    }
    return $r;
}

/**
 * A result telling the model its tool call failed, for a handler to return
 * instead of throwing: the loop goes on and the model can try something
 * else. Anthropic gets it as an `is_error` result with the message, OpenAI
 * and Gemini as this object.
 *
 * @param message {string} what went wrong, for the model
 * @return {json.Value} `{"error": message}`
 * @example
 *   return llm.toolError("no city named " + json.asString($input, "/city"));
 */
export func toolError(message as string) as json.Value {
    return json.map({"error": $message});
}

/**
 * Text as a JSON string, for a handler that answers with text: sent to the
 * model as the text itself (Gemini: as `{"result": text}`).
 *
 * @param text {string} the text
 * @return {json.Value} the JSON string
 * @example
 *   return llm.toolText("18 degrees and sunny");
 */
export func toolText(text as string) as json.Value {
    return jsonText($text);
}

/**
 * The request with the results of a reply's tool calls, in the calls'
 * order, each with its call's id. Add the reply that made the calls first
 * (`addReply`). A result is sent as text when it is a JSON string, as its
 * JSON otherwise (Gemini: an object as it is, anything else as
 * `{"result": ...}`); a `toolError` is an error result.
 *
 * @param req {Request} the request
 * @param calls {list of ToolCall} the calls, from `Reply.toolCalls`
 * @param results {list of json.Value} one result per call
 * @return {Request} the request
 * @throws {LlmError} kind `"llm"` when the lists are empty or differ in
 *   length, or a call id is malformed
 */
export func addToolResults(
    req as Request,
    calls as list of ToolCall,
    results as list of json.Value) as Request {
    if (len($calls) == 0 or len($calls) != len($results)) {
        fail(
            $req.vendor,
            io.sprintf(
                "one result per call is needed, got %d calls and %d results",
                len($calls),
                len($results)));
    }
    def b as json.Value init $req.body;
    try {
        match ($req.vendor) {
            when "openai" {
                for (def i in 0..len($calls)) {
                    $b = openai.addToolResult($b, $calls[$i].id, $results[$i]);
                }
            }
            when "anthropic" {
                def blocks as list of json.Value init [];
                for (def i in 0..len($calls)) {
                    $blocks[] = anthropicResult($calls[$i].id, $results[$i]);
                }
                $b = anthropic.addUser($b, $blocks);
            }
            when "gemini" {
                def gcalls as list of gemini.ToolCall init [];
                for (def call in $calls) {
                    $gcalls[] = gemini.ToolCall{id: $call.id, name: $call.name, input: $call.input};
                }
                $b = gemini.addToolResults($b, $gcalls, $results);
            }
            else {
                fail(
                    $req.vendor,
                    "no vendor " + shown($req.vendor) + "; build the Request with newRequest");
            }
        }
    } catch (e) {
        if (passes($e.kind)) {
            throw $e;
        }
        failFrom($req.vendor, $e.kind, $e.message, 0, "", 0);
    }
    return Request{vendor: $req.vendor, body: $b};
}

/**
 * An Anthropic `tool_result` block for a result: a `toolError` as an error
 * result, a JSON string as text, anything else as its JSON.
 *
 * @param id {string} the `tool_use` id
 * @param result {json.Value} the result
 * @return {json.Value} the block
 */
func anthropicResult(id as string, result as json.Value) as json.Value {
    def t as string init json.typeOf($result);
    if ($t == "string") {
        return anthropic.toolResult($id, json.asString($result), false);
    }
    if ($t == "map" and json.length($result) == 1 and json.typeOf($result, "/error") == "string") {
        def why as string init json.asString($result, "/error");
        if ($why == "") {
            $why = "the tool failed";
        }
        return anthropic.toolResult($id, $why, true);
    }
    return anthropic.toolResult($id, json.encode($result), false);
}

/**
 * The tool loop: send the request; while the model asks for tools, run
 * each call through the handler, add the reply and every result, and send
 * again. Anthropic's `pause_turn` and `compaction` stops are sent back as
 * they are. The loop ends at any other stop (`stopped` ""), or after
 * `maxTurns` requests (`stopped` `"maxTurns"`, the last calls answered, so
 * `request` can go on with another `runTools`).
 *
 * The handler is `func(name as string, input as json.Value)` returning a
 * `json.Value`: `toolText` for text, `toolError` for a failure the model
 * can recover from, anything else as its JSON. A call whose input is over
 * the vendor deck's tool input cap (`withMaxToolInput`), or whose OpenAI
 * arguments are not a JSON object, is answered with a `toolError` without
 * calling the handler. A handler that throws ends the loop with its error,
 * unchanged. For context, use `runToolsWith` (Jennifer has no closures).
 *
 * @param c {Client} the client
 * @param req {Request} the request, with its tools
 * @param handler {func} the function that runs a tool
 * @param maxTurns {int} the most requests to send, 1 to 1000
 * @return {ToolRun} the last reply, the conversation, the counts and why it stopped
 * @throws {LlmError} kind `"llm"` when a request fails
 * @throws {Error} whatever the handler throws; the generic kinds from a request
 * @example
 *   def run as llm.ToolRun init llm.runTools($c, llm.addTool($req, $weather), runTool, 10);
 *   io.printf("%s\n", $run.reply.text);
 */
export func runTools(c as Client, req as Request, handler as func, maxTurns as int) as ToolRun {
    return loop($c, $req, $handler, json.decode("null"), false, $maxTurns);
}

/**
 * The tool loop of `runTools` with a context: the handler is
 * `func(name as string, input as json.Value, context as json.Value)` and
 * gets the same `context` with every call.
 *
 * @param c {Client} the client
 * @param req {Request} the request, with its tools
 * @param handler {func} the function that runs a tool, taking the context third
 * @param context {json.Value} what the handler needs
 * @param maxTurns {int} the most requests to send, 1 to 1000
 * @return {ToolRun} the last reply, the conversation, the counts and why it stopped
 * @throws {LlmError} kind `"llm"` when a request fails
 * @throws {Error} whatever the handler throws; the generic kinds from a request
 * @example
 *   def run as llm.ToolRun init llm.runToolsWith($c, $req, runTool,
 *       json.decode('{"unit": "celsius"}'), 10);
 */
export func runToolsWith(
    c as Client,
    req as Request,
    handler as func,
    context as json.Value,
    maxTurns as int) as ToolRun {
    return loop($c, $req, $handler, $context, true, $maxTurns);
}

/**
 * The largest tool input, in bytes of its JSON, the client's vendor deck
 * hands to a handler.
 *
 * @param c {Client} the client
 * @return {int} the cap
 */
func toolInputCap(c as Client) as int {
    match ($c.vendor) {
        when "openai" { return $c.openai.maxToolInput; }
        when "anthropic" { return $c.anthropic.maxToolInput; }
    }
    return $c.gemini.maxToolInput;
}

/**
 * Two token counts added.
 *
 * @param a {Usage} one
 * @param b {Usage} the other
 * @return {Usage} the sum
 */
func addUsage(a as Usage, b as Usage) as Usage {
    return Usage{
        inputTokens: $a.inputTokens + $b.inputTokens,
        outputTokens: $a.outputTokens + $b.outputTokens,
        totalTokens: $a.totalTokens + $b.totalTokens,
        cachedTokens: $a.cachedTokens + $b.cachedTokens,
        reasoningTokens: $a.reasoningTokens + $b.reasoningTokens
    };
}

/**
 * The answer to one tool call.
 *
 * @field result {json.Value} what goes back to the model
 * @field ran {int} 1 when the handler ran, else 0
 */
def struct Answer {
    result as json.Value,
    ran as int
};

/**
 * Answer one tool call: through the handler, or with a `toolError` when
 * its input is over the cap or missing.
 *
 * @param call {ToolCall} the call
 * @param handler {func} the handler
 * @param context {json.Value} passed to the handler when `withContext`
 * @param withContext {bool} whether the handler takes the context
 * @param most {int} the tool input cap, bytes
 * @return {Answer} the result and whether the handler ran
 */
func answer(
    call as ToolCall,
    handler as func,
    context as json.Value,
    withContext as bool,
    most as int) as Answer {
    if (json.typeOf($call.input) != "map") {
        return Answer{
            result: toolError("the arguments are not a JSON object; call the tool again with an " +
                "object"),
            ran: 0
        };
    }
    if (len(encoding.encode("utf-8", json.encode($call.input))) > $most) {
        return Answer{
            result: toolError(
                io.sprintf(
                    "the input is over %d bytes; call the tool again with a smaller input",
                    $most)),
            ran: 0
        };
    }
    if ($withContext) {
        return Answer{result: $handler($call.name, $call.input, $context), ran: 1};
    }
    return Answer{result: $handler($call.name, $call.input), ran: 1};
}

/**
 * The tool loop behind `runTools` and `runToolsWith`.
 *
 * @param c {Client} the client
 * @param req {Request} the request
 * @param handler {func} the handler
 * @param context {json.Value} passed to the handler when `withContext`
 * @param withContext {bool} whether the handler takes the context
 * @param maxTurns {int} the most requests to send
 * @return {ToolRun} the end of the loop
 */
func loop(
    c as Client,
    req as Request,
    handler as func,
    context as json.Value,
    withContext as bool,
    maxTurns as int) as ToolRun {
    checkVendor($c, $req.vendor, "request");
    if ($maxTurns < 1 or $maxTurns > 1000) {
        fail($c.vendor, "the most turns are 1 to 1000, got " + convert.toString($maxTurns));
    }
    if ($handler == null) {
        fail($c.vendor, "the handler is a null function");
    }
    def most as int init toolInputCap($c);
    def total as Usage init Usage{
        inputTokens: 0,
        outputTokens: 0,
        totalTokens: 0,
        cachedTokens: 0,
        reasoningTokens: 0
    };
    def calls as int init 0;
    def r as Request init $req;
    def reply as Reply;
    for (def turn in 1..$maxTurns + 1) {
        $reply = chat($c, $r);
        $total = addUsage($total, $reply.usage);
        if ($reply.vendor == "gemini" and
            json.typeOf($reply.raw, "/candidates/0/content/parts") != "list") {
            # blocked, or cut off before any content: there is no turn to add
            return ToolRun{
                reply: $reply,
                request: $r,
                turns: $turn,
                calls: $calls,
                usage: $total,
                stopped: ""
            };
        }
        $r = addReply($r, $reply);
        def again as bool init $reply.vendor == "anthropic" and
            ($reply.vendorStop == "pause_turn" or $reply.vendorStop == "compaction");
        if (len($reply.toolCalls) > 0 and $reply.stop == "tools") {
            def results as list of json.Value init [];
            for (def call in $reply.toolCalls) {
                def a as Answer init answer($call, $handler, $context, $withContext, $most);
                $results[] = $a.result;
                $calls = $calls + $a.ran;
            }
            $r = addToolResults($r, $reply.toolCalls, $results);
        } elseif (not $again) {
            return ToolRun{
                reply: $reply,
                request: $r,
                turns: $turn,
                calls: $calls,
                usage: $total,
                stopped: ""
            };
        }
    }
    return ToolRun{
        reply: $reply,
        request: $r,
        turns: $maxTurns,
        calls: $calls,
        usage: $total,
        stopped: "maxTurns"
    };
}
