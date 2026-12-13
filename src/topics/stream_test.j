# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.29.0

# llm - white-box tests for the stream topic. Spliced into llm_test.j via include.

# the request line of each vendor's stream
def const STREAM_LINES as map of string to string init {
    "openai": "POST /v1/chat/completions",
    "anthropic": "POST /v1/messages",
    "gemini": "POST /v1beta/models/gemini-3.8-flash:streamGenerateContent?alt=sse"
};

# the reply each vendor's CALL_STREAM puts together
def const CALL_RAW as map of string to string init {
    "openai": '{"id":"chatcmpl-2","object":"chat.completion","created":1,"model":"gpt-5.4-mini","choices":[{"index":0,"message":{"role":"assistant","content":null,"reasoning_content":"Need weather.","tool_calls":[{"id":"call_1","type":"function","function":{"name":"getWeather","arguments":"{\"city\": \"Paris\"}"}}]},"finish_reason":"tool_calls"}],"usage":{"prompt_tokens":20,"completion_tokens":5,"total_tokens":25}}',
    "anthropic": '{"id":"msg_2","type":"message","role":"assistant","model":"claude-opus-5-5","stop_reason":"tool_use","stop_sequence":null,"usage":{"input_tokens":20,"output_tokens":5},"content":[{"type":"thinking","thinking":"Need weather.","signature":"c2lnMQ=="},{"type":"tool_use","id":"toolu_1","name":"getWeather","input":{"city":"Paris"}}]}',
    "gemini": '{"usageMetadata":{"promptTokenCount":20,"candidatesTokenCount":5,"totalTokenCount":25},"candidates":[{"finishReason":"STOP","content":{"role":"model","parts":[{"text":"Need weather.","thought":true},{"functionCall":{"id":"fc_1","name":"getWeather","args":{"city":"Paris"}},"thoughtSignature":"c2lnMQ=="}]}}]}'
};

/**
 * Read a stream to its end.
 *
 * @param s {Stream} the stream
 * @return {list of string} each chunk as `text|reasoning`, then the stream's reply as the last entry's stream
 */
func readAll(s as Stream) {
    def st as Stream init $s;
    def got as list of string init [];
    while (true) {
        def ch as Chunk init next($st);
        $st = $ch.stream;
        if ($ch.done) {
            break;
        }
        $got[] = $ch.text + "|" + $ch.reasoning;
    }
    return $got;
}

/**
 * Read a stream to its end and return it.
 *
 * @param s {Stream} the stream
 * @return {Stream} the stream, done
 */
func drained(s as Stream) {
    def st as Stream init $s;
    while (not $st.done) {
        $st = next($st).stream;
    }
    return $st;
}

func testStreamEveryVendorAlike() {
    for (def v in VENDORS) {
        def f as Fake init fake([events(HELLO_STREAM[$v])]);
        def c as Client init clientOn($v, $f);
        def s as Stream init openStream($c, asking($c, "Hi."));
        testing.assertEqual(readAll($s), ["Hel|", "lo.|"]);
        def seen as list of Seen init finish($f);
        def done as Stream init drained(openStreamAgain($v, HELLO_STREAM[$v]));
        def r as Reply init streamReply($done);
        testing.assertEqual($r.text, "Hello.");
        testing.assertEqual($r.stop, "stop");
        testing.assertEqual(
            $r.usage,
            Usage{
                inputTokens: 10,
                outputTokens: 3,
                totalTokens: 13,
                cachedTokens: 0,
                reasoningTokens: 0
            });
        testing.assertEqual($seen[0].line, STREAM_LINES[$v]);
        testing.assertEqual($seen[0].headers["Accept"], "text/event-stream");
        testing.assertTrue(strings.contains($seen[0].headers[KEY_HEADERS[$v]], KEY));
        def body as json.Value init json.decode($seen[0].body);
        if ($v == "gemini") {
            testing.assertFalse(json.has($body, "/model"));
        } else {
            testing.assertTrue(json.asBool($body, "/stream"));
        }
        if ($v == "openai") {
            testing.assertTrue(json.asBool($body, "/stream_options/include_usage"));
        }
    }
}

/**
 * Open a stream against a fresh fake with one event body.
 *
 * @param vendor {string} the vendor
 * @param body {string} the events
 * @return {Stream} the stream
 */
func openStreamAgain(vendor as string, body as string) {
    def f as Fake init fake([events($body)]);
    def c as Client init clientOn($vendor, $f);
    def s as Stream init openStream($c, asking($c, "Hi."));
    finish($f);
    return $s;
}

func testAStreamedToolCallIsPutTogether() {
    for (def v in VENDORS) {
        def s as Stream init openStreamAgain($v, CALL_STREAM[$v]);
        testing.assertEqual(readAll($s), ["|Need weather."]);
        def r as Reply init streamReply(drained(openStreamAgain($v, CALL_STREAM[$v])));
        testing.assertEqual($r.stop, "tools");
        testing.assertEqual($r.reasoning, "Need weather.");
        testing.assertEqual(len($r.toolCalls), 1);
        testing.assertEqual($r.toolCalls[0].id, CALL_IDS[$v]);
        testing.assertEqual(json.encode($r.toolCalls[0].input), '{"city":"Paris"}');
        testing.assertEqual($r.usage.totalTokens, 25);
        testing.assertEqual(sorted($r.raw), sorted(json.decode(CALL_RAW[$v])));
        # the reply goes back into the conversation like a whole one
        def c as Client init connect($v, KEY);
        def req as Request init addReply(asking($c, "Weather?"), $r);
        $req = addToolResults($req, $r.toolCalls, [json.decode('{"tempC": 18}')]);
        testing.assertEqual(lastTurn($req), RESULT_TURNS[$v]);
    }
}

func testGeminiTextPartsJoin() {
    def body as string init 'data: {"candidates": [{"content": {"role": "model", "parts": [{"text": "a"}]}}]}

data: {"candidates": [{"content": {"role": "model", "parts": [{"text": "b"}, {"text": "c", "thoughtSignature": "s"}]}}]}

data: {"candidates": [{"content": {"role": "model", "parts": [{"text": "d"}]}, "finishReason": "STOP"}]}

';
    def r as Reply init streamReply(drained(openStreamAgain("gemini", $body)));
    testing.assertEqual(
        json.encode(json.get($r.raw, "/candidates/0/content/parts")),
        '[{"text":"ab"},{"text":"c","thoughtSignature":"s"},{"text":"d"}]');
    testing.assertEqual($r.text, "abcd");
}

func testABlockedGeminiPromptStreamsNoCandidate() {
    def body as string init 'data: {"promptFeedback": {"blockReason": "SAFETY"}, "usageMetadata": {"promptTokenCount": 3, "totalTokenCount": 3}}

';
    def r as Reply init streamReply(drained(openStreamAgain("gemini", $body)));
    testing.assertEqual($r.stop, "refused");
    testing.assertEqual($r.vendorStop, "SAFETY");
    testing.assertEqual($r.text, "");
}

func testARefusedStreamIsAnLlmError() {
    for (def v in VENDORS) {
        def f as Fake init fake([failing(429, {"retry-after": "2"}, LIMITED[$v])]);
        def c as Client init clientOn($v, $f);
        try {
            openStream($c, asking($c, "Hi."));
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
        }
        finish($f);
    }
}

func testAReplyThatIsNoStreamIsAnLlmError() {
    for (def v in VENDORS) {
        def f as Fake init fake([ok(HELLO[$v])]);
        def c as Client init clientOn($v, $f);
        try {
            openStream($c, asking($c, "Hi."));
            missed("an LlmError");
        } catch (e) {
            testing.assertEqual($e.kind, "llm");
            def le as LlmError init $e;
            testing.assertEqual($le.vendor, $v);
            testing.assertTrue(strings.contains($le.message, "event stream"));
        }
        finish($f);
    }
}

func testAnErrorEventIsAnLlmError() {
    for (def v in VENDORS) {
        def s as Stream init openStreamAgain($v, ERROR_STREAM[$v]);
        try {
            next($s);
            missed("an LlmError");
        } catch (e) {
            testing.assertEqual($e.kind, "llm");
            def le as LlmError init $e;
            testing.assertEqual($le.type, ERROR_STREAM_TYPES[$v]);
            testing.assertTrue($le.status >= 200);
        }
    }
}

func testAStreamCutShortIsClosed() {
    for (def v in ["openai", "anthropic"]) {
        def s as Stream init openStreamAgain($v, CUT_STREAM[$v]);
        def ch as Chunk init next($s);
        testing.assertEqual($ch.text, "Hel");
        try {
            next($ch.stream);
            missed("a closed error");
        } catch (e) {
            testing.assertEqual($e.kind, "closed");
        }
    }
}

func testAMalformedEventIsAnLlmError() {
    for (def body in [
        'data: [1, 2]

',
        'data: {"type": "content_block_delta", "index": 3, "delta": {"type": "text_delta", "text": "x"}}

',
        'data: not json

'
    ]) {
        def s as Stream init openStreamAgain("anthropic", $body);
        try {
            next($s);
            missed("an LlmError");
        } catch (e) {
            testing.assertEqual($e.kind, "llm");
            def le as LlmError init $e;
            testing.assertEqual($le.vendor, "anthropic");
            testing.assertTrue(strings.startsWith($le.message, "anthropic: "));
        }
    }
}

func testStreamReplyNeedsADoneStream() {
    def s as Stream init openStreamAgain("anthropic", HELLO_STREAM["anthropic"]);
    try {
        streamReply($s);
        missed("an LlmError");
    } catch (e) {
        testing.assertEqual($e.kind, "llm");
    }
    def done as Stream init drained($s);
    testing.assertTrue(next($done).done);
    closeStream($done);
    closeStream($done);
}

func testPlainHttpToAnotherMachineIsRefused() {
    def clients as list of Client init [
        fromOpenai(openai.withBaseUrl(openai.client(KEY), "http://llm.example.org/v1")),
        fromAnthropic(anthropic.withBaseUrl(anthropic.client(KEY), "http://llm.example.org")),
        fromGemini(gemini.withBaseUrl(gemini.client(KEY), "http://llm.example.org"))
    ];
    for (def c in $clients) {
        try {
            openStream($c, asking($c, "Hi."));
            missed("an LlmError");
        } catch (e) {
            testing.assertEqual($e.kind, "llm");
            testing.assertTrue(strings.contains($e.message, "plain http"));
        }
    }
}

func testAzureStreamsGoToTheDeployment() {
    def f as Fake init fake([events(HELLO_STREAM["openai"])]);
    def c as Client init fromOpenai(openai.azureVersioned($f.base, KEY, "2024-10-21"));
    def s as Stream init drained(openStream($c, asking($c, "Hi.")));
    def seen as list of Seen init finish($f);
    testing.assertEqual(streamReply($s).text, "Hello.");
    testing.assertEqual(
        $seen[0].line,
        "POST /openai/deployments/gpt-5.4-mini/chat/completions?api-version=2024-10-21");
}

/**
 * A JSON document with its keys sorted, for comparing.
 *
 * @param v {json.Value} the document
 * @return {string} its JSON
 */
func sorted(v as json.Value) {
    return json.encodeWith($v, json.EncodeOptions{sortKeys: true});
}
