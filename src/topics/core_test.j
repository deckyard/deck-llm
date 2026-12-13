# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.30.0

# llm - white-box tests for the core topic, and the fake server the other
# overlays use. Spliced into llm_test.j via include.

# a key for the fakes: never a real one
def const KEY as string init "test-key-0123456789";

/** A canned reply. */
def struct Canned {
    status as int,
    media as string,
    headers as map of string to string,
    body as string
};

/** One request as the fake saw it. */
def struct Seen {
    line as string,
    body as string,
    headers as map of string to string
};

/** A running fake. */
def struct Fake {
    srv as httpd.Server,
    base as string,
    t as task of list of Seen
};

# the request headers the fake records
def const RECORDED as list of string init [
    "Authorization",
    "x-api-key",
    "x-goog-api-key",
    "anthropic-version",
    "Accept",
    "Content-Type"
];

/**
 * Answer one request per reply, in order.
 *
 * @param srv {httpd.Server} the server
 * @param replies {list of Canned} the replies
 * @return {list of Seen} the requests
 */
func serve(srv as httpd.Server, replies as list of Canned) {
    def seen as list of Seen init [];
    for (def r in $replies) {
        def req as httpd.Request init httpd.accept($srv);
        def target as string init httpd.path($req);
        if (httpd.rawQuery($req) != "") {
            $target = $target + "?" + httpd.rawQuery($req);
        }
        def h as map of string to string init {};
        for (def name in RECORDED) {
            if (httpd.header($req, $name) != "") {
                $h[$name] = httpd.header($req, $name);
            }
        }
        $seen[] = Seen{
            line: httpd.method($req) + " " + $target,
            body: encoding.decode("utf-8", httpd.body($req)),
            headers: $h
        };
        httpd.setHeader($req, "Content-Type", $r.media);
        for (def name in $r.headers) {
            httpd.setHeader($req, $name, $r.headers[$name]);
        }
        httpd.respond($req, $r.status, $r.body);
    }
    return $seen;
}

/**
 * Start a fake that gives these replies.
 *
 * @param replies {list of Canned} the replies
 * @return {Fake} the fake
 */
func fake(replies as list of Canned) {
    def srv as httpd.Server init httpd.listen("127.0.0.1:0");
    def base as string init "http://" + httpd.address($srv);
    def t as task of list of Seen init spawn {
        return serve($srv, $replies);
    };
    return Fake{srv: $srv, base: $base, t: $t};
}

/**
 * Stop a fake.
 *
 * @param f {Fake} the fake
 * @return {list of Seen} what it received
 */
func finish(f as Fake) {
    def seen as list of Seen init task.wait($f.t);
    httpd.shutdown($f.srv);
    return $seen;
}

/**
 * Stop a fake whose replies may not all have been asked for.
 *
 * @param f {Fake} the fake
 */
func drop(f as Fake) {
    httpd.shutdown($f.srv);
    task.cancel($f.t);
    task.discard($f.t);
}

/**
 * A 200 JSON reply.
 *
 * @param body {string} the JSON
 * @return {Canned} the reply
 */
func ok(body as string) {
    return Canned{status: 200, media: "application/json", headers: {}, body: $body};
}

/**
 * A JSON reply with a status and headers (a refused request).
 *
 * @param status {int} the status
 * @param headers {map of string to string} more headers
 * @param body {string} the JSON
 * @return {Canned} the reply
 */
func failing(status as int, headers as map of string to string, body as string) {
    return Canned{status: $status, media: "application/json", headers: $headers, body: $body};
}

/**
 * A 200 event stream.
 *
 * @param body {string} the events
 * @return {Canned} the reply
 */
func events(body as string) {
    return Canned{status: 200, media: "text/event-stream", headers: {}, body: $body};
}

/**
 * A client of a vendor for a fake, with KEY, no retries and a short
 * timeout.
 *
 * @param vendor {string} the vendor
 * @param f {Fake} the fake
 * @return {Client} the client
 */
func clientOn(vendor as string, f as Fake) {
    match ($vendor) {
        when "openai" {
            return fromOpenai(openai.withRetries(
                openai.withBaseUrl(openai.client(KEY), $f.base + "/v1"),
                0));
        }
        when "anthropic" {
            return fromAnthropic(anthropic.withRetries(
                anthropic.withBaseUrl(anthropic.client(KEY), $f.base),
                0));
        }
    }
    return fromGemini(gemini.withRetries(gemini.withBaseUrl(gemini.client(KEY), $f.base), 0));
}

/**
 * The request lines a vendor deck is expected to send for a chat.
 *
 * @param vendor {string} the vendor
 * @return {string} the line
 */
func chatLine(vendor as string) {
    match ($vendor) {
        when "openai" { return "POST /v1/chat/completions"; }
        when "anthropic" { return "POST /v1/messages"; }
    }
    return "POST /v1beta/models/gemini-3.8-flash:generateContent";
}

/**
 * Fail the test: a throw that was expected did not happen.
 *
 * @param what {string} what was expected
 */
func missed(what as string) {
    throw Error{kind: "missed", message: "expected " + $what};
}

func testConstructorsSetTheVendor() {
    testing.assertEqual(fromOpenai(openai.client(KEY)).vendor, "openai");
    testing.assertEqual(fromAnthropic(anthropic.client(KEY)).vendor, "anthropic");
    testing.assertEqual(fromGemini(gemini.client(KEY)).vendor, "gemini");
    for (def v in VENDORS) {
        def c as Client init connect($v, KEY);
        testing.assertEqual(vendor($c), $v);
    }
    testing.assertEqual(connect("anthropic", KEY).anthropic.apiKey, KEY);
    def zero as Client;
    testing.assertEqual(vendor($zero), "");
}

func testConnectRefusesAnUnknownVendor() {
    try {
        connect("mistral", KEY);
        missed("an LlmError");
    } catch (e) {
        testing.assertEqual($e.kind, "llm");
        def le as LlmError init $e;
        testing.assertEqual($le.vendor, "");
        testing.assertEqual($le.status, 0);
        testing.assertTrue(strings.startsWith(
            $le.message,
            "llm: a vendor is one of openai, anthropic, gemini"));
    }
}

func testConnectMapsAVendorRefusal() {
    try {
        connect("gemini", "a key\nwith a line break");
        missed("an LlmError");
    } catch (e) {
        testing.assertEqual($e.kind, "llm");
        def le as LlmError init $e;
        testing.assertEqual($le.vendor, "gemini");
        testing.assertTrue(strings.startsWith($le.message, "gemini: "));
    }
}

func testAZeroClientHasNoVendor() {
    def zero as Client;
    try {
        models($zero);
        missed("an LlmError");
    } catch (e) {
        testing.assertEqual($e.kind, "llm");
        testing.assertTrue(strings.contains($e.message, "no vendor"));
    }
    try {
        newRequest($zero, "m");
        missed("an LlmError");
    } catch (e) {
        testing.assertEqual($e.kind, "llm");
    }
}

func testModels() {
    def want as map of string to list of string init {
        "openai": ["gpt-5.4-mini", "gpt-6-astra"],
        "anthropic": ["claude-opus-5-5", "claude-haiku-5-5"],
        "gemini": ["gemini-3.8-flash", "gemini-3.8-pro"]
    };
    def lines as map of string to string init {
        "openai": "GET /v1/models",
        "anthropic": "GET /v1/models?limit=1000",
        "gemini": "GET /v1beta/models?pageSize=1000"
    };
    for (def v in VENDORS) {
        def f as Fake init fake([ok(MODEL_LIST[$v])]);
        testing.assertEqual(models(clientOn($v, $f)), $want[$v]);
        def seen as list of Seen init finish($f);
        testing.assertEqual($seen[0].line, $lines[$v]);
    }
}

func testShownAndCleaned() {
    testing.assertEqual(shown("a\nb"), "\"a?b\"");
    def ten as string init "xxxxxxxxxx";
    def sixty as string init $ten + $ten + $ten + $ten + $ten + $ten;
    testing.assertEqual(shown($sixty + "x"), "\"" + $sixty + "...\"");
    testing.assertEqual(cleaned("a\tb", 10), "a b");
    testing.assertEqual(cleaned("abcdef", 3), "abc...");
}

func testFailFromPrefixesAnotherKind() {
    try {
        failFrom("openai", "runtime", "index out of range", 0, "", 0);
    } catch (e) {
        testing.assertEqual($e.message, "openai: runtime: index out of range");
    }
    try {
        failFrom("openai", "openai", "openai: chat: refused", 400, "invalid_request_error", 0);
    } catch (e) {
        def le as LlmError init $e;
        testing.assertEqual($le.message, "openai: chat: refused");
        testing.assertEqual($le.status, 400);
        testing.assertEqual($le.type, "invalid_request_error");
    }
}
