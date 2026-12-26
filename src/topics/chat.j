# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.30.0

# llm - chat: Request and Reply, the request builders, chat and the
# normalised reply. Spliced into llm.j via include.

/** The normalised reasons a reply stopped, `Reply.stop`. */
export def const STOP_REASONS as list of string init [
    "stop",
    "length",
    "tools",
    "refused",
    "other"
];

/**
 * A request in its vendor's own format. Build it with `newRequest` and the
 * builders; set anything else on `body` with the vendor deck.
 *
 * @field vendor {string} the vendor it was made for
 * @field body {json.Value} the vendor's request document (OpenAI Chat
 *   Completions, Anthropic Messages, Gemini `generateContent`), the
 *   conversation included
 */
export def struct Request {
    vendor as string,
    body as json.Value
};

/**
 * The token counts of a reply, or of a tool loop summed.
 *
 * @field inputTokens {int} the whole prompt, cached tokens included
 * @field outputTokens {int} what the model generated, reasoning included
 * @field totalTokens {int} input and output together
 * @field cachedTokens {int} the part of `inputTokens` read from a cache
 * @field reasoningTokens {int} the part of `outputTokens` spent reasoning
 */
export def struct Usage {
    inputTokens as int,
    outputTokens as int,
    totalTokens as int,
    cachedTokens as int,
    reasoningTokens as int
};

/**
 * A tool call the model asked for.
 *
 * @field id {string} the call's id, which its result names; "" when the
 *   vendor sent none (Gemini, sometimes)
 * @field name {string} the tool
 * @field input {json.Value} the arguments, an object; JSON `null` when
 *   OpenAI's arguments were not a JSON object or over the vendor deck's
 *   tool input cap
 */
export def struct ToolCall {
    id as string,
    name as string,
    input as json.Value
};

/**
 * A model's reply: the normalised reading and the vendor's own document.
 *
 * @field vendor {string} the vendor that answered
 * @field text {string} the answer's text, "" when the model only called
 *   tools or was refused
 * @field reasoning {string} the reasoning the vendor returned as text
 *   (Anthropic thinking, Gemini thought summaries, `reasoning_content` of
 *   OpenAI-compatible servers); "" for none
 * @field toolCalls {list of ToolCall} the tool calls, in the model's order
 * @field stop {string} why it stopped, one of `STOP_REASONS`
 * @field vendorStop {string} the vendor's own word for it
 *   (`finish_reason`, `stop_reason`, `finishReason` or the block reason)
 * @field usage {Usage} the token counts
 * @field raw {json.Value} the vendor's reply as it came (for a stream, as
 *   the vendor would have sent it whole)
 */
export def struct Reply {
    vendor as string,
    text as string,
    reasoning as string,
    toolCalls as list of ToolCall,
    stop as string,
    vendorStop as string,
    usage as Usage,
    raw as json.Value
};

# --- building ---------------------------------------------------------------

/**
 * A new request for the client's vendor: the model and no turns yet.
 * Anthropic's carries the anthropic deck's default `max_tokens` (16000).
 *
 * @param c {Client} the client
 * @param model {string} the model id, such as `gpt-5.4-mini`,
 *   `claude-opus-5-5` or `gemini-3.8-flash`
 * @return {Request} the request
 * @throws {LlmError} kind `"llm"` when the vendor deck refuses the model id
 * @example
 *   def req as llm.Request init llm.newRequest($c, "claude-opus-5-5");
 */
export func newRequest(c as Client, model as string) as Request {
    if (not lists.contains(VENDORS, $c.vendor)) {
        noVendor($c);
    }
    def r as Request init Request{vendor: $c.vendor, body: json.map()};
    return apply($r, "new", $model, 0, 0.0, json.decode("null"));
}

/**
 * The request with the system instructions as text, replacing any set
 * before.
 *
 * @param req {Request} the request
 * @param text {string} the instructions
 * @return {Request} the request
 */
export func withSystem(req as Request, text as string) as Request {
    return apply($req, "system", $text, 0, 0.0, json.decode("null"));
}

/**
 * The request with a user turn of text appended.
 *
 * @param req {Request} the request
 * @param text {string} what the user says
 * @return {Request} the request
 */
export func addUserText(req as Request, text as string) as Request {
    return apply($req, "user", $text, 0, 0.0, json.decode("null"));
}

/**
 * The request with an assistant (model) turn of text appended, for a
 * conversation written by hand or a few-shot example. A reply goes back
 * with `addReply`, which keeps what text alone would lose.
 *
 * @param req {Request} the request
 * @param text {string} what the model said
 * @return {Request} the request
 */
export func addAssistantText(req as Request, text as string) as Request {
    return apply($req, "assistant", $text, 0, 0.0, json.decode("null"));
}

/**
 * The request with a reply appended as the model's turn, unchanged: its
 * tool calls, Anthropic's thinking blocks and Gemini's thought signatures
 * included, as the APIs require for the next turn.
 *
 * @param req {Request} the request
 * @param reply {Reply} a reply of the same vendor, from `chat`,
 *   `streamReply` or a `ToolRun`
 * @return {Request} the request
 * @throws {LlmError} kind `"llm"` when the reply is of another vendor
 */
export func addReply(req as Request, reply as Reply) as Request {
    if ($reply.vendor != $req.vendor) {
        fail(
            $req.vendor,
            "the reply came from " + shown($reply.vendor) + ", the request is for " +
                shown($req.vendor));
    }
    return apply($req, "reply", "", 0, 0.0, $reply.raw);
}

/**
 * The request with a cap on the reply's length: OpenAI's
 * `max_completion_tokens`, Anthropic's `max_tokens`, Gemini's
 * `maxOutputTokens`.
 *
 * @param req {Request} the request
 * @param n {int} the most tokens, 1 or more (Anthropic: at most 300000)
 * @return {Request} the request
 * @throws {LlmError} kind `"llm"` when `n` is below 1 or the vendor deck
 *   refuses it
 */
export func withMaxTokens(req as Request, n as int) as Request {
    if ($n < 1) {
        fail($req.vendor, "the most tokens are 1 or more, got " + convert.toString($n));
    }
    return apply($req, "maxTokens", "", $n, 0.0, json.decode("null"));
}

/**
 * The request with a sampling temperature. The vendors' ranges differ
 * (Anthropic 0 to 1, OpenAI and Gemini 0 to 2) and some reasoning models
 * refuse the field; the API says so.
 *
 * @param req {Request} the request
 * @param t {float} the temperature, 0.0 to 2.0
 * @return {Request} the request
 * @throws {LlmError} kind `"llm"` when `t` is outside 0.0 to 2.0
 */
export func withTemperature(req as Request, t as float) as Request {
    if ($t < 0.0 or $t > 2.0) {
        fail($req.vendor, "a temperature is 0.0 to 2.0, got " + convert.toString($t));
    }
    return apply($req, "temperature", "", 0, $t, json.decode("null"));
}

/**
 * The request asking for JSON output that matches a JSON Schema
 * (structured output): OpenAI's `response_format` with `strict`,
 * Anthropic's `output_config.format`, Gemini's `responseJsonSchema`. A
 * schema every vendor takes is an object schema with
 * `additionalProperties: false` and every property in `required`. Read the
 * answer with `parsed`.
 *
 * @param req {Request} the request
 * @param name {string} the schema's name, 1 to 64 letters, digits, `_`
 *   and `-` (only OpenAI sends it)
 * @param schema {json.Value} the JSON Schema, an object
 * @return {Request} the request
 * @throws {LlmError} kind `"llm"` when the name or schema is malformed
 */
export func withJsonSchema(req as Request, name as string, schema as json.Value) as Request {
    if (not regex.matches(TOOL_NAME, $name)) {
        fail($req.vendor, "a schema name is 1 to 64 letters, digits, _ and -, got " + shown($name));
    }
    if (json.typeOf($schema) != "map") {
        fail($req.vendor, "a JSON Schema is an object, got a " + json.typeOf($schema));
    }
    return apply($req, "schema", $name, 0, 0.0, $schema);
}

/**
 * Run one builder on the vendor's request, every vendor deck failure
 * turned into an LlmError in one place.
 *
 * @param req {Request} the request
 * @param op {string} the builder: new, system, user, assistant, reply,
 *   maxTokens, temperature, schema, tool
 * @param text {string} its text argument
 * @param n {int} its int argument
 * @param f {float} its float argument
 * @param v {json.Value} its JSON argument
 * @return {Request} the request
 */
func apply(
    req as Request,
    op as string,
    text as string,
    n as int,
    f as float,
    v as json.Value) as Request {
    def b as json.Value init $req.body;
    try {
        match ($req.vendor) {
            when "openai" { $b = openaiApply($b, $op, $text, $n, $f, $v); }
            when "anthropic" { $b = anthropicApply($b, $op, $text, $n, $f, $v); }
            when "gemini" { $b = geminiApply($b, $op, $text, $n, $f, $v); }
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
 * A builder on an OpenAI request.
 *
 * @param b {json.Value} the request document
 * @param op {string} the builder
 * @param text {string} its text argument
 * @param n {int} its int argument
 * @param f {float} its float argument
 * @param v {json.Value} its JSON argument
 * @return {json.Value} the document
 */
func openaiApply(
    b as json.Value,
    op as string,
    text as string,
    n as int,
    f as float,
    v as json.Value) as json.Value {
    match ($op) {
        when "new" { return openai.newRequest($text); }
        when "system" { return openai.withSystem($b, $text); }
        when "user" { return openai.addUserText($b, $text); }
        when "assistant" { return openai.addMessage($b, "assistant", $text); }
        when "reply" { return openai.addReply($b, $v); }
        when "maxTokens" { return json.set($b, "/max_completion_tokens", $n); }
        when "temperature" { return json.set($b, "/temperature", $f); }
        when "schema" { return openai.setSchema($b, $text, $v, true); }
        when "tool" {
            return openai.addTool(
                $b,
                openai.tool(
                    json.asString($v, "/name"),
                    json.asString($v, "/description"),
                    json.get($v, "/schema")));
        }
    }
    fail("openai", "no builder " + shown($op));
}

/**
 * A builder on an Anthropic request.
 *
 * @param b {json.Value} the request document
 * @param op {string} the builder
 * @param text {string} its text argument
 * @param n {int} its int argument
 * @param f {float} its float argument
 * @param v {json.Value} its JSON argument
 * @return {json.Value} the document
 */
func anthropicApply(
    b as json.Value,
    op as string,
    text as string,
    n as int,
    f as float,
    v as json.Value) as json.Value {
    match ($op) {
        when "new" { return anthropic.newRequest($text); }
        when "system" { return anthropic.withSystem($b, $text); }
        when "user" { return anthropic.addUserText($b, $text); }
        when "assistant" { return anthropic.addAssistant($b, jsonText($text)); }
        when "reply" { return anthropic.addReply($b, $v); }
        when "maxTokens" { return anthropic.withMaxTokens($b, $n); }
        when "temperature" { return json.set($b, "/temperature", $f); }
        when "schema" { return anthropic.withFormat($b, $v); }
        when "tool" {
            return anthropic.addTool(
                $b,
                anthropic.tool(
                    json.asString($v, "/name"),
                    json.asString($v, "/description"),
                    json.get($v, "/schema")));
        }
    }
    fail("anthropic", "no builder " + shown($op));
}

/**
 * A builder on a Gemini request.
 *
 * @param b {json.Value} the request document
 * @param op {string} the builder
 * @param text {string} its text argument
 * @param n {int} its int argument
 * @param f {float} its float argument
 * @param v {json.Value} its JSON argument
 * @return {json.Value} the document
 */
func geminiApply(
    b as json.Value,
    op as string,
    text as string,
    n as int,
    f as float,
    v as json.Value) as json.Value {
    match ($op) {
        when "new" { return gemini.newRequest($text); }
        when "system" { return gemini.withSystem($b, $text); }
        when "user" { return gemini.addUserText($b, $text); }
        when "assistant" { return gemini.addText($b, "model", $text); }
        when "reply" { return gemini.addReply($b, $v); }
        when "maxTokens" {
            return gemini.withConfig(
                $b,
                "maxOutputTokens",
                json.get(json.set(json.map(), "/n", $n), "/n"));
        }
        when "temperature" {
            return gemini.withConfig(
                $b,
                "temperature",
                json.get(json.set(json.map(), "/t", $f), "/t"));
        }
        when "schema" { return gemini.withJsonSchema($b, $v); }
        when "tool" {
            return gemini.addTool(
                $b,
                gemini.jsonSchemaTool(
                    json.asString($v, "/name"),
                    json.asString($v, "/description"),
                    json.get($v, "/schema")));
        }
    }
    fail("gemini", "no builder " + shown($op));
}

/**
 * Text as a JSON string value.
 *
 * @param s {string} the text
 * @return {json.Value} the JSON string
 */
func jsonText(s as string) as json.Value {
    return json.get(json.set(json.map(), "/s", $s), "/s");
}

# --- chatting ---------------------------------------------------------------

/**
 * Send a request and return the reply, read whole. The vendor deck retries
 * what it retries (408, 409, 429, 5xx, a network failure before the
 * request was sent) and applies its deadline and reply cap.
 *
 * @param c {Client} the client
 * @param req {Request} the request, of the client's vendor
 * @return {Reply} the reply
 * @throws {LlmError} kind `"llm"` when the API refuses the request or the
 *   reply is malformed; `status` and `type` say why
 * @throws {Error} kind `"limit"`, `"timeout"`, `"closed"`, `"cancelled"`
 *   or `"net"` from the vendor deck, unchanged
 * @example
 *   def reply as llm.Reply init llm.chat($c, llm.addUserText(llm.newRequest($c, $model), "Hi."));
 *   io.printf("%s (%d tokens)\n", $reply.text, $reply.usage.totalTokens);
 */
export func chat(c as Client, req as Request) as Reply {
    checkVendor($c, $req.vendor, "request");
    def b as json.Value init $req.body;
    try {
        match ($c.vendor) {
            when "openai" { return replyOf("openai", openai.chat($c.openai, $b)); }
            when "anthropic" { return replyOf("anthropic", anthropic.chat($c.anthropic, $b)); }
            when "gemini" { return replyOf("gemini", gemini.chat($c.gemini, $b)); }
        }
    } catch (e) {
        if (passes($e.kind)) {
            throw $e;
        }
        def status as int init 0;
        def type as string init "";
        def wait as int init 0;
        try {
            $status = $e.status;
        } catch (none) {
            $status = 0;
        }
        try {
            $type = $e.type;
        } catch (none) {
            $type = "";
        }
        if ($type == "") {
            try {
                $type = $e.googleStatus;
            } catch (none) {
                $type = "";
            }
        }
        try {
            $wait = $e.retryAfterMs;
        } catch (none) {
            $wait = 0;
        }
        failFrom($c.vendor, $e.kind, $e.message, $status, $type, $wait);
    }
    noVendor($c);
}

/**
 * The reply's text read as JSON, for a request made with
 * `withJsonSchema`.
 *
 * @param reply {Reply} the reply
 * @return {json.Value} the document
 * @throws {LlmError} kind `"llm"` when the reply was refused, cut off at
 *   its length cap, or its text is not JSON
 */
export func parsed(reply as Reply) as json.Value {
    if ($reply.stop == "refused") {
        fail($reply.vendor, "the reply was refused (" + cleaned($reply.vendorStop, 64) + ")");
    }
    if ($reply.stop == "length") {
        fail($reply.vendor, "the reply was cut off at its length cap, so its JSON is incomplete");
    }
    try {
        return json.decode($reply.text);
    } catch (e) {
        if ($e.kind == "limit") {
            throw $e;
        }
        fail($reply.vendor, "the reply's text is not JSON: " + cleaned($e.message, 200));
    }
}

# --- reading a reply --------------------------------------------------------

/**
 * The normalised reading of a vendor's reply.
 *
 * @param vendor {string} the vendor
 * @param raw {json.Value} its reply
 * @return {Reply} the reply
 */
func replyOf(vendor as string, raw as json.Value) as Reply {
    match ($vendor) {
        when "openai" { return openaiReply($raw); }
        when "anthropic" { return anthropicReply($raw); }
    }
    return geminiReply($raw);
}

/**
 * An OpenAI reply, its first choice.
 *
 * @param raw {json.Value} the reply
 * @return {Reply} the reply
 */
func openaiReply(raw as json.Value) as Reply {
    def calls as list of ToolCall init [];
    for (def t in openai.toolCalls($raw)) {
        $calls[] = ToolCall{id: $t.id, name: $t.name, input: $t.input};
    }
    def finish as string init openai.finishReason($raw);
    def stop as string init "other";
    match ($finish) {
        when "stop" { $stop = "stop"; }
        when "length" { $stop = "length"; }
        when "tool_calls", "function_call" { $stop = "tools"; }
        when "content_filter" { $stop = "refused"; }
    }
    if (openai.refusal($raw) != "") {
        $stop = "refused";
    }
    if ($stop == "stop" and len($calls) > 0) {
        $stop = "tools";
    }
    def reasoning as string init "";
    for (def field in ["reasoning_content", "reasoning"]) {
        if (json.typeOf($raw, "/choices/0/message/" + $field) == "string") {
            $reasoning = json.asString($raw, "/choices/0/message/" + $field);
            break;
        }
    }
    def u as openai.Usage init openai.usage($raw);
    return Reply{
        vendor: "openai",
        text: openai.text($raw),
        reasoning: $reasoning,
        toolCalls: $calls,
        stop: $stop,
        vendorStop: $finish,
        usage: Usage{
            inputTokens: $u.inputTokens,
            outputTokens: $u.outputTokens,
            totalTokens: $u.totalTokens,
            cachedTokens: $u.cachedTokens,
            reasoningTokens: $u.reasoningTokens
        },
        raw: $raw
    };
}

/**
 * An Anthropic reply.
 *
 * @param raw {json.Value} the reply
 * @return {Reply} the reply
 */
func anthropicReply(raw as json.Value) as Reply {
    def calls as list of ToolCall init [];
    for (def t in anthropic.toolCalls($raw)) {
        $calls[] = ToolCall{id: $t.id, name: $t.name, input: $t.input};
    }
    def reason as string init anthropic.stopReason($raw);
    def stop as string init "other";
    match ($reason) {
        when "end_turn", "stop_sequence" { $stop = "stop"; }
        when "max_tokens", "model_context_window_exceeded" { $stop = "length"; }
        when "tool_use" { $stop = "tools"; }
        when "refusal" { $stop = "refused"; }
    }
    def thinking as list of string init [];
    if (json.typeOf($raw, "/content") == "list") {
        for (def i in 0..json.length($raw, "/content")) {
            def p as string init "/content/" + convert.toString($i);
            if (json.typeOf($raw, $p + "/type") == "string" and json.asString($raw, $p + "/type") ==
                "thinking" and
                json.typeOf($raw, $p + "/thinking") == "string") {
                $thinking[] = json.asString($raw, $p + "/thinking");
            }
        }
    }
    def u as anthropic.Usage init anthropic.usage($raw);
    return Reply{
        vendor: "anthropic",
        text: anthropic.text($raw),
        reasoning: strings.join($thinking, ""),
        toolCalls: $calls,
        stop: $stop,
        vendorStop: $reason,
        usage: Usage{
            inputTokens: $u.inputTokens,
            outputTokens: $u.outputTokens,
            totalTokens: $u.totalTokens,
            cachedTokens: $u.cachedTokens,
            reasoningTokens: $u.reasoningTokens
        },
        raw: $raw
    };
}

/**
 * A Gemini reply, its first candidate. A blocked prompt or answer is
 * `refused` with no text, not an error.
 *
 * @param raw {json.Value} the reply
 * @return {Reply} the reply
 */
func geminiReply(raw as json.Value) as Reply {
    def block as string init gemini.blockReason($raw);
    def finish as string init gemini.finishReason($raw);
    def calls as list of ToolCall init [];
    def text as string init "";
    def stop as string init "other";
    if ($block != "") {
        $stop = "refused";
        $finish = $block;
    } else {
        for (def t in gemini.toolCalls($raw)) {
            $calls[] = ToolCall{id: $t.id, name: $t.name, input: $t.input};
        }
        if (json.typeOf($raw, "/candidates/0") == "map") {
            $text = gemini.text($raw);
        }
        match ($finish) {
            when "STOP" { $stop = "stop"; }
            when "MAX_TOKENS" { $stop = "length"; }
        }
        if (len($calls) > 0 and ($stop == "stop" or $finish == "")) {
            $stop = "tools";
        }
    }
    def u as gemini.Usage init gemini.usage($raw);
    return Reply{
        vendor: "gemini",
        text: $text,
        reasoning: gemini.thoughts($raw),
        toolCalls: $calls,
        stop: $stop,
        vendorStop: $finish,
        usage: Usage{
            # Gemini counts tool-use prompts and thinking on their own
            inputTokens: $u.inputTokens + $u.toolUseTokens,
            outputTokens: $u.outputTokens + $u.reasoningTokens,
            totalTokens: $u.totalTokens,
            cachedTokens: $u.cachedTokens,
            reasoningTokens: $u.reasoningTokens
        },
        raw: $raw
    };
}
