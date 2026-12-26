# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.30.0

# llm - white-box tests for the chat topic. Spliced into llm_test.j via
# include.

# the weather tool's parameters
def const WEATHER_SCHEMA as string init '{"type": "object",' +
    ' "properties": {"city": {"type": "string"}}, "required": ["city"],' +
    ' "additionalProperties": false}';

# what the builders write for each vendor
def const BUILT as map of string to string init {
    "openai": '{"model":"gpt-5.4-mini","messages":[{"role":"system","content":"Be brief."},' +
        '{"role":"user","content":"Weather in Paris?"},{"role":"assistant",' +
        '"content":"Which unit?"},{"role":"user","content":"Celsius."}],' +
        '"max_completion_tokens":300,"temperature":0.5,"response_format":{"type":"json_schema",' +
        '"json_schema":{"name":"city","schema":{"type":"object",' +
        '"properties":{"city":{"type":"string"}},"required":["city"],' +
        '"additionalProperties":false},"strict":true}},"tools":[{"type":"function",' +
        '"function":{"name":"getWeather","description":"The weather now.",' +
        '"parameters":{"type":"object","properties":{"city":{"type":"string"}},' +
        '"required":["city"],"additionalProperties":false}}}]}',
    "anthropic": '{"model":"claude-opus-5-5","max_tokens":300,"messages":[{"role":"user",' +
        '"content":"Weather in Paris?"},{"role":"assistant","content":"Which unit?"},' +
        '{"role":"user","content":"Celsius."}],"system":"Be brief.","temperature":0.5,' +
        '"output_config":{"format":{"type":"json_schema","schema":{"type":"object",' +
        '"properties":{"city":{"type":"string"}},"required":["city"],' +
        '"additionalProperties":false}}},"tools":[{"name":"getWeather",' +
        '"description":"The weather now.","input_schema":{"type":"object",' +
        '"properties":{"city":{"type":"string"}},"required":["city"],' +
        '"additionalProperties":false}}]}',
    "gemini": '{"model":"models/gemini-3.8-flash","contents":[{"role":"user",' +
        '"parts":[{"text":"Weather in Paris?"}]},{"role":"model",' +
        '"parts":[{"text":"Which unit?"}]},{"role":"user","parts":[{"text":"Celsius."}]}],' +
        '"systemInstruction":{"parts":[{"text":"Be brief."}]},' +
        '"generationConfig":{"maxOutputTokens":300,"temperature":0.5,' +
        '"responseMimeType":"application/json","responseJsonSchema":{"type":"object",' +
        '"properties":{"city":{"type":"string"}},"required":["city"],' +
        '"additionalProperties":false}},"tools":[{"functionDeclarations":[{"name":"getWeather",' +
        '"description":"The weather now.","parametersJsonSchema":{"type":"object",' +
        '"properties":{"city":{"type":"string"}},"required":["city"],' +
        '"additionalProperties":false}}]}]}'
};

# the key header each vendor sends
def const KEY_HEADERS as map of string to string init {
    "openai": "Authorization",
    "anthropic": "x-api-key",
    "gemini": "x-goog-api-key"
};

/**
 * A request for a vendor with one user turn.
 *
 * @param c {Client} the client
 * @param text {string} the user's text
 * @return {Request} the request
 */
func asking(c as Client, text as string) {
    return addUserText(newRequest($c, MODELS[$c.vendor]), $text);
}

/**
 * Chat once against a fake with one reply.
 *
 * @param vendor {string} the vendor
 * @param body {string} the reply
 * @return {Reply} the normalised reply
 */
func chatOnce(vendor as string, body as string) {
    def f as Fake init fake([ok($body)]);
    def c as Client init clientOn($vendor, $f);
    def r as Reply init chat($c, asking($c, "Hi."));
    finish($f);
    return $r;
}

func testBuildersWriteEachVendorsFields() {
    for (def v in VENDORS) {
        def c as Client init connect($v, KEY);
        def r as Request init newRequest($c, MODELS[$v]);
        testing.assertEqual($r.vendor, $v);
        $r = withSystem($r, "Be brief.");
        $r = addUserText($r, "Weather in Paris?");
        $r = addAssistantText($r, "Which unit?");
        $r = addUserText($r, "Celsius.");
        $r = withMaxTokens($r, 300);
        $r = withTemperature($r, 0.5);
        $r = withJsonSchema($r, "city", json.decode(WEATHER_SCHEMA));
        $r = addTools($r, [tool("getWeather", "The weather now.", json.decode(WEATHER_SCHEMA))]);
        testing.assertEqual(json.encode($r.body), BUILT[$v]);
    }
}

func testBuildersCheckTheirArguments() {
    def r as Request init newRequest(connect("openai", KEY), "m");
    def bad as list of string init [];
    try {
        withMaxTokens($r, 0);
    } catch (e) {
        $bad[] = $e.kind;
    }
    try {
        withTemperature($r, 2.5);
    } catch (e) {
        $bad[] = $e.kind;
    }
    try {
        withJsonSchema($r, "a b", json.map());
    } catch (e) {
        $bad[] = $e.kind;
    }
    try {
        withJsonSchema($r, "ok", json.list());
    } catch (e) {
        $bad[] = $e.kind;
    }
    try {
        tool("1st", "", json.map());
    } catch (e) {
        $bad[] = $e.kind;
    }
    try {
        tool("ok", "", json.decode("null"));
    } catch (e) {
        $bad[] = $e.kind;
    }
    testing.assertEqual($bad, ["llm", "llm", "llm", "llm", "llm", "llm"]);
}

func testAVendorDeckRefusalIsAnLlmError() {
    try {
        newRequest(connect("anthropic", KEY), "Not A Model");
        missed("an LlmError");
    } catch (e) {
        def le as LlmError init $e;
        testing.assertEqual($le.vendor, "anthropic");
        testing.assertEqual($le.status, 0);
        testing.assertTrue(strings.startsWith($le.message, "anthropic: "));
    }
    try {
        withMaxTokens(newRequest(connect("anthropic", KEY), "claude-opus-5-5"), 300001);
        missed("an LlmError");
    } catch (e) {
        testing.assertEqual($e.kind, "llm");
    }
}

func testAZeroRequestHasNoVendor() {
    def r as Request;
    try {
        addUserText($r, "Hi.");
        missed("an LlmError");
    } catch (e) {
        testing.assertEqual($e.kind, "llm");
        testing.assertTrue(strings.contains($e.message, "no vendor"));
    }
}

func testChatReadsEveryVendorAlike() {
    for (def v in VENDORS) {
        def f as Fake init fake([ok(HELLO[$v])]);
        def c as Client init clientOn($v, $f);
        def r as Reply init chat($c, asking($c, "Hi."));
        def seen as list of Seen init finish($f);
        testing.assertEqual($r.vendor, $v);
        testing.assertEqual($r.text, "Hello.");
        testing.assertEqual($r.stop, "stop");
        testing.assertEqual(len($r.toolCalls), 0);
        testing.assertEqual(
            $r.usage,
            Usage{
                inputTokens: 10,
                outputTokens: 3,
                totalTokens: 13,
                cachedTokens: 0,
                reasoningTokens: 0
            });
        testing.assertEqual(json.encode($r.raw), json.encode(json.decode(HELLO[$v])));
        testing.assertEqual($seen[0].line, chatLine($v));
        testing.assertTrue(strings.contains($seen[0].headers[KEY_HEADERS[$v]], KEY));
        testing.assertTrue(strings.contains($seen[0].body, "Hi."));
    }
}

func testChatReadsToolCalls() {
    for (def v in VENDORS) {
        def r as Reply init chatOnce($v, CALL[$v]);
        testing.assertEqual($r.stop, "tools");
        testing.assertEqual($r.text, "");
        testing.assertEqual(len($r.toolCalls), 1);
        testing.assertEqual($r.toolCalls[0].id, CALL_IDS[$v]);
        testing.assertEqual($r.toolCalls[0].name, "getWeather");
        testing.assertEqual(json.encode($r.toolCalls[0].input), '{"city":"Paris"}');
        testing.assertEqual($r.usage.totalTokens, 25);
    }
}

func testStopReasons() {
    def lengths as map of string to string init {
        "openai": "length",
        "anthropic": "max_tokens",
        "gemini": "MAX_TOKENS"
    };
    for (def v in VENDORS) {
        def cut as Reply init chatOnce($v, CUT[$v]);
        testing.assertEqual($cut.stop, "length");
        testing.assertEqual($cut.vendorStop, $lengths[$v]);
        def no as Reply init chatOnce($v, REFUSED[$v]);
        testing.assertEqual($no.stop, "refused");
        testing.assertEqual($no.vendorStop, REFUSED_WORDS[$v]);
        testing.assertEqual($no.text, "");
    }
}

func testStopReasonMapping() {
    def other as Reply init replyOf(
        "anthropic",
        json.decode('{"content": [{"type": "text", "text": "..."}], "stop_reason": "pause_turn",' +
            ' "usage": {"input_tokens": 1, "output_tokens": 1}}'));
    testing.assertEqual($other.stop, "other");
    def filtered as Reply init replyOf(
        "openai",
        json.decode('{"choices": [{"index": 0, "message": {"role": "assistant", "content": ""},' +
            ' "finish_reason": "content_filter"}]}'));
    testing.assertEqual($filtered.stop, "refused");
    def stopped as Reply init replyOf(
        "gemini",
        json.decode('{"candidates": [{"content": {"role": "model", "parts": [{"text": "a"}]},' +
            ' "finishReason": "RECITATION"}]}'));
    testing.assertEqual($stopped.stop, "refused");
    testing.assertEqual($stopped.vendorStop, "RECITATION");
}

func testReasoningIsRead() {
    def a as Reply init replyOf(
        "anthropic",
        json.decode('{"content": [{"type": "thinking", "thinking": "Hmm.", "signature": "x"},' +
            ' {"type": "text", "text": "Yes."}], "stop_reason": "end_turn",' +
            ' "usage": {"input_tokens": 1, "output_tokens": 1}}'));
    testing.assertEqual($a.reasoning, "Hmm.");
    testing.assertEqual($a.text, "Yes.");
    def o as Reply init replyOf(
        "openai",
        json.decode('{"choices": [{"index": 0, "message": {"role": "assistant",' +
            ' "content": "Yes.", "reasoning_content": "Hmm."}, "finish_reason": "stop"}]}'));
    testing.assertEqual($o.reasoning, "Hmm.");
    def g as Reply init replyOf(
        "gemini",
        json.decode('{"candidates": [{"content": {"role": "model", "parts": [{"text": "Hmm.",' +
            ' "thought": true}, {"text": "Yes."}]}, "finishReason": "STOP"}]}'));
    testing.assertEqual($g.reasoning, "Hmm.");
    testing.assertEqual($g.text, "Yes.");
}

func testParsed() {
    for (def v in VENDORS) {
        testing.assertEqual(json.encode(parsed(chatOnce($v, JSON_ANSWER[$v]))), '{"city":"Paris"}');
        for (def body in [CUT[$v], REFUSED[$v], HELLO[$v]]) {
            def r as Reply init chatOnce($v, $body);
            try {
                parsed($r);
                missed("an LlmError");
            } catch (e) {
                testing.assertEqual($e.kind, "llm");
            }
        }
    }
}

func testARefusedRequestIsAnLlmError() {
    for (def v in VENDORS) {
        def f as Fake init fake([failing(429, {"retry-after": "2"}, LIMITED[$v])]);
        def c as Client init clientOn($v, $f);
        try {
            chat($c, asking($c, "Hi."));
            missed("an LlmError");
        } catch (e) {
            testing.assertEqual($e.kind, "llm");
            def le as LlmError init $e;
            testing.assertEqual($le.vendor, $v);
            testing.assertEqual($le.status, 429);
            testing.assertEqual($le.type, LIMITED_TYPES[$v]);
            testing.assertEqual($le.retryAfterMs, 2000);
            testing.assertTrue(strings.startsWith($le.message, $v + ": "));
            testing.assertTrue(strings.contains($le.message, "Rate limit reached."));
            testing.assertFalse(strings.contains($le.message, KEY));
        }
        finish($f);
    }
}

func testANetworkFailurePassesThrough() {
    for (def v in VENDORS) {
        def f as Fake init fake([]);
        finish($f);
        def c as Client init clientOn($v, $f);
        try {
            chat($c, asking($c, "Hi."));
            missed("a net error");
        } catch (e) {
            testing.assertEqual($e.kind, "net");
        }
    }
}

func testRequestsAndRepliesKeepTheirVendor() {
    def o as Client init connect("openai", KEY);
    def a as Client init connect("anthropic", KEY);
    try {
        chat($o, asking($a, "Hi."));
        missed("an LlmError");
    } catch (e) {
        testing.assertEqual($e.kind, "llm");
        testing.assertTrue(strings.contains($e.message, "made for \"anthropic\""));
    }
    def reply as Reply init replyOf("openai", json.decode(HELLO["openai"]));
    try {
        addReply(asking($a, "Hi."), $reply);
        missed("an LlmError");
    } catch (e) {
        testing.assertEqual($e.kind, "llm");
    }
}

func testAddReplyKeepsTheVendorsTurn() {
    def want as map of string to string init {
        "openai": '[{"role":"user","content":"Hi."},{"role":"assistant","content":"Hello."}]',
        "anthropic": '[{"role":"user","content":"Hi."},{"role":"assistant",' +
            '"content":[{"type":"text","text":"Hello."}]}]',
        "gemini": '[{"role":"user","parts":[{"text":"Hi."}]},{"role":"model",' +
            '"parts":[{"text":"Hello."}]}]'
    };
    def at as map of string to string init {
        "openai": "/messages",
        "anthropic": "/messages",
        "gemini": "/contents"
    };
    for (def v in VENDORS) {
        def c as Client init connect($v, KEY);
        def r as Request init addReply(asking($c, "Hi."), replyOf($v, json.decode(HELLO[$v])));
        testing.assertEqual(json.encode(json.get($r.body, $at[$v])), $want[$v]);
    }
}

func testGeminiUsageCountsThinkingAsOutput() {
    def r as Reply init replyOf(
        "gemini",
        json.decode('{"candidates": [{"content": {"role": "model", "parts": [{"text": "a"}]},' +
            ' "finishReason": "STOP"}], "usageMetadata": {"promptTokenCount": 10,' +
            ' "toolUsePromptTokenCount": 4, "candidatesTokenCount": 3, "thoughtsTokenCount": 5,' +
            ' "totalTokenCount": 22}}'));
    testing.assertEqual(
        $r.usage,
        Usage{
            inputTokens: 14,
            outputTokens: 8,
            totalTokens: 22,
            cachedTokens: 0,
            reasoningTokens: 5
        });
}
