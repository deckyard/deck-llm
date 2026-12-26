# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.30.0

# llm - white-box tests for the tools topic. Spliced into llm_test.j via include.

# the tool result each vendor's second request ends with, for {"tempC": 18}
def const RESULT_TURNS as map of string to string init {
    "openai": '{"role":"tool","tool_call_id":"call_1","content":"{\"tempC\":18}"}',
    "anthropic": '{"role":"user","content":[{"type":"tool_result","tool_use_id":"toolu_1",' +
        '"content":"{\"tempC\":18}"}]}',
    "gemini": '{"role":"user","parts":[{"functionResponse":{"id":"fc_1","name":"getWeather",' +
        '"response":{"tempC":18}}}]}'
};

# the tool error each vendor's second request ends with
def const ERROR_TURNS as map of string to string init {
    "openai": '{"role":"tool","tool_call_id":"call_1","content":"{\"error\":\"no such city\"}"}',
    "anthropic": '{"role":"user","content":[{"type":"tool_result","tool_use_id":"toolu_1",' +
        '"content":"no such city","is_error":true}]}',
    "gemini": '{"role":"user","parts":[{"functionResponse":{"id":"fc_1","name":"getWeather",' +
        '"response":{"error":"no such city"}}}]}'
};

# where each vendor keeps the conversation
def const TURNS_AT as map of string to string init {
    "openai": "/messages",
    "anthropic": "/messages",
    "gemini": "/contents"
};

/**
 * A tool handler: the weather in a city.
 *
 * @param name {string} the tool
 * @param input {json.Value} its input
 * @return {json.Value} the result
 */
func weather(name as string, input as json.Value) {
    if ($name != "getWeather" or json.asString($input, "/city") != "Paris") {
        throw Error{kind: "test", message: "unexpected call " + $name};
    }
    return json.decode('{"tempC": 18}');
}

/**
 * A tool handler that always fails softly.
 *
 * @param name {string} the tool
 * @param input {json.Value} its input
 * @return {json.Value} a tool error
 */
func noCity(name as string, input as json.Value) {
    return toolError("no such city");
}

/**
 * A tool handler that throws.
 *
 * @param name {string} the tool
 * @param input {json.Value} its input
 * @return {json.Value} never
 */
func broken(name as string, input as json.Value) {
    throw Error{kind: "broken", message: "the handler broke"};
}

/**
 * A tool handler with a context: the unit it was given.
 *
 * @param name {string} the tool
 * @param input {json.Value} its input
 * @param context {json.Value} the context
 * @return {json.Value} the result
 */
func withUnit(name as string, input as json.Value, context as json.Value) {
    return toolText(json.asString($context, "/unit"));
}

/**
 * The last turn of a request's conversation, as JSON.
 *
 * @param r {Request} the request
 * @return {string} the turn
 */
func lastTurn(r as Request) {
    def at as string init TURNS_AT[$r.vendor];
    return json.encode(json.get(
        $r.body,
        $at + "/" + convert.toString(json.length($r.body, $at) - 1)));
}

/**
 * The weather request for a vendor.
 *
 * @param c {Client} the client
 * @return {Request} the request
 */
func weatherRequest(c as Client) {
    return addTool(
        asking($c, "Weather in Paris?"),
        tool("getWeather", "The weather now.", json.decode(WEATHER_SCHEMA)));
}

func testRunToolsOnEveryVendor() {
    for (def v in VENDORS) {
        def f as Fake init fake([ok(CALL[$v]), ok(HELLO[$v])]);
        def c as Client init clientOn($v, $f);
        def run as ToolRun init runTools($c, weatherRequest($c), weather, 10);
        def seen as list of Seen init finish($f);
        testing.assertEqual($run.stopped, "");
        testing.assertEqual($run.turns, 2);
        testing.assertEqual($run.calls, 1);
        testing.assertEqual($run.reply.text, "Hello.");
        testing.assertEqual($run.usage.totalTokens, 38);
        testing.assertEqual($run.usage.inputTokens, 30);
        testing.assertEqual(len($seen), 2);
        testing.assertEqual($seen[1].line, chatLine($v));
        def sent as Request init Request{vendor: $v, body: json.decode($seen[1].body)};
        testing.assertEqual(lastTurn($sent), RESULT_TURNS[$v]);
        def at as string init TURNS_AT[$v];
        testing.assertEqual(json.length($run.request.body, $at), 4);
    }
}

func testAToolErrorReachesTheModel() {
    for (def v in VENDORS) {
        def f as Fake init fake([ok(CALL[$v]), ok(HELLO[$v])]);
        def c as Client init clientOn($v, $f);
        def run as ToolRun init runTools($c, weatherRequest($c), noCity, 10);
        def seen as list of Seen init finish($f);
        testing.assertEqual($run.calls, 1);
        testing.assertEqual(
            lastTurn(Request{vendor: $v, body: json.decode($seen[1].body)}),
            ERROR_TURNS[$v]);
    }
}

func testRunToolsWithPassesTheContext() {
    def want as map of string to string init {
        "openai": '{"role":"tool","tool_call_id":"call_1","content":"celsius"}',
        "anthropic": '{"role":"user","content":[{"type":"tool_result","tool_use_id":"toolu_1",' +
            '"content":"celsius"}]}',
        "gemini": '{"role":"user","parts":[{"functionResponse":{"id":"fc_1","name":"getWeather",' +
            '"response":{"result":"celsius"}}}]}'
    };
    for (def v in VENDORS) {
        def f as Fake init fake([ok(CALL[$v]), ok(HELLO[$v])]);
        def c as Client init clientOn($v, $f);
        def run as ToolRun init runToolsWith(
            $c,
            weatherRequest($c),
            withUnit,
            json.decode('{"unit": "celsius"}'),
            10);
        def seen as list of Seen init finish($f);
        testing.assertEqual($run.calls, 1);
        testing.assertEqual(
            lastTurn(Request{vendor: $v, body: json.decode($seen[1].body)}),
            $want[$v]);
    }
}

func testAHandlerThatThrowsEndsTheLoop() {
    for (def v in VENDORS) {
        def f as Fake init fake([ok(CALL[$v])]);
        def c as Client init clientOn($v, $f);
        try {
            runTools($c, weatherRequest($c), broken, 10);
            missed("the handler's error");
        } catch (e) {
            testing.assertEqual($e.kind, "broken");
            testing.assertEqual($e.message, "the handler broke");
        }
        finish($f);
    }
}

func testTheLoopStopsAtMaxTurns() {
    for (def v in VENDORS) {
        def f as Fake init fake([ok(CALL[$v])]);
        def c as Client init clientOn($v, $f);
        def run as ToolRun init runTools($c, weatherRequest($c), weather, 1);
        finish($f);
        testing.assertEqual($run.stopped, "maxTurns");
        testing.assertEqual($run.turns, 1);
        testing.assertEqual($run.calls, 1);
        testing.assertEqual(lastTurn($run.request), RESULT_TURNS[$v]);
    }
}

func testTheLoopChecksItsArguments() {
    def c as Client init connect("openai", KEY);
    for (def turns in [0, 1001]) {
        try {
            runTools($c, weatherRequest($c), weather, $turns);
            missed("an LlmError");
        } catch (e) {
            testing.assertEqual($e.kind, "llm");
        }
    }
    def none as func;
    try {
        runTools($c, weatherRequest($c), $none, 1);
        missed("an LlmError");
    } catch (e) {
        testing.assertEqual($e.kind, "llm");
    }
}

func testAnOversizedInputIsRefusedWithoutTheHandler() {
    def big as string init "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx" +
        "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx";
    def city as string init "";
    for (def i in 0..11) {
        $city = $city + $big;
    }
    def calls as map of string to string init {
        "openai": strings.replace(CALL["openai"], "Paris", $city),
        "anthropic": strings.replace(CALL["anthropic"], "Paris", $city),
        "gemini": strings.replace(CALL["gemini"], "Paris", $city)
    };
    def want as map of string to string init {
        "openai": '{"role":"tool","tool_call_id":"call_1",' +
            '"content":"{\"error\":\"the input is over 1024 bytes; call the tool again with a ' +
            'smaller input\"}"}',
        "anthropic": '{"role":"user","content":[{"type":"tool_result","tool_use_id":"toolu_1",' +
            '"content":"the input is over 1024 bytes; call the tool again with a smaller input",' +
            '"is_error":true}]}',
        "gemini": '{"role":"user","parts":[{"functionResponse":{"id":"fc_1","name":"getWeather",' +
            '"response":{"error":"the input is over 1024 bytes; call the tool again with a ' +
            'smaller input"}}}]}'
    };
    for (def v in VENDORS) {
        def f as Fake init fake([ok($calls[$v]), ok(HELLO[$v])]);
        def c as Client init clientOn($v, $f);
        match ($v) {
            when "openai" { $c.openai = openai.withMaxToolInput($c.openai, 1024); }
            when "anthropic" { $c.anthropic = anthropic.withMaxToolInput($c.anthropic, 1024); }
            else { $c.gemini = gemini.withMaxToolInput($c.gemini, 1024); }
        }
        def run as ToolRun init runTools($c, weatherRequest($c), broken, 10);
        def seen as list of Seen init finish($f);
        testing.assertEqual($run.calls, 0);
        testing.assertEqual(
            lastTurn(Request{vendor: $v, body: json.decode($seen[1].body)}),
            $want[$v]);
    }
}

func testMalformedArgumentsAreRefusedWithoutTheHandler() {
    def reply as string init strings.replace(
        CALL["openai"],
        '"{\"city\": \"Paris\"}"',
        '"not json"');
    def f as Fake init fake([ok($reply), ok(HELLO["openai"])]);
    def c as Client init clientOn("openai", $f);
    def run as ToolRun init runTools($c, weatherRequest($c), broken, 10);
    def seen as list of Seen init finish($f);
    testing.assertEqual($run.calls, 0);
    testing.assertEqual(
        lastTurn(Request{vendor: "openai", body: json.decode($seen[1].body)}),
        '{"role":"tool","tool_call_id":"call_1",' +
            '"content":"{\"error\":\"the arguments are not a JSON object; call the tool again ' +
            'with an object\"}"}');
}

func testAnAnthropicPauseIsSentBack() {
    def paused as string init '{"type": "message", "role": "assistant",' +
        ' "content": [{"type": "server_tool_use", "id": "srvtoolu_1", "name": "web_search",' +
        ' "input": {"query": "Paris"}}], "stop_reason": "pause_turn",' +
        ' "usage": {"input_tokens": 5, "output_tokens": 1}}';
    def f as Fake init fake([ok($paused), ok(HELLO["anthropic"])]);
    def c as Client init clientOn("anthropic", $f);
    def run as ToolRun init runTools($c, weatherRequest($c), broken, 10);
    def seen as list of Seen init finish($f);
    testing.assertEqual($run.turns, 2);
    testing.assertEqual($run.calls, 0);
    testing.assertEqual($run.reply.text, "Hello.");
    testing.assertTrue(strings.contains($seen[1].body, "srvtoolu_1"));
}

func testAddToolResultsNeedsOneResultPerCall() {
    def c as Client init connect("gemini", KEY);
    def call as ToolCall init ToolCall{id: "", name: "getWeather", input: json.map()};
    for (def results in [[], [toolText("a"), toolText("b")]]) {
        try {
            addToolResults(asking($c, "Hi."), [$call], $results);
            missed("an LlmError");
        } catch (e) {
            testing.assertEqual($e.kind, "llm");
        }
    }
    def r as Request init addToolResults(asking($c, "Hi."), [$call], [toolText("sunny")]);
    testing.assertEqual(
        lastTurn($r),
        '{"role":"user","parts":[{"functionResponse":{"name":"getWeather",' +
            '"response":{"result":"sunny"}}}]}');
}

func testAReplyWithoutContentEndsTheLoop() {
    def bodies as map of string to string init {
        "refused": '{"promptFeedback": {"blockReason": "SAFETY"}}',
        "length": '{"candidates": [{"finishReason": "MAX_TOKENS", "index": 0}]}'
    };
    for (def stop in $bodies) {
        def f as Fake init fake([ok($bodies[$stop])]);
        def c as Client init clientOn("gemini", $f);
        def req as Request init weatherRequest($c);
        def run as ToolRun init runTools($c, $req, weather, 3);
        finish($f);
        testing.assertEqual($run.reply.stop, $stop);
        testing.assertEqual($run.stopped, "");
        testing.assertEqual(json.encode($run.request.body), json.encode($req.body));
    }
}
