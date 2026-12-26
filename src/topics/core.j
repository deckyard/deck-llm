# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.30.0

# llm - core: the Client, LlmError, the constructors, connect, vendor and
# models. Spliced into llm.j via include.

/** The `kind` of every error the deck throws. */
export def const ERROR_KIND as string init "llm";

/** The vendors a `Client` can hold. */
export def const VENDORS as list of string init ["openai", "anthropic", "gemini"];

# the kinds that pass through every call as they are
def const GENERIC_KINDS as list of string init ["limit", "timeout", "closed", "cancelled", "net"];

# what a message never shows: control characters and the bidi controls that
# reorder a terminal line
def const UNSHOWN as string init '[\x00-\x1f\x7f-\x9f\x{061c}\x{200b}-\x{200f}\x{2028}-\x{202e}' +
    '\x{2060}-\x{2069}\x{feff}]';

/**
 * A model API: the vendor's name and its client. Build it with `connect`,
 * `fromOpenai`, `fromAnthropic` or `fromGemini`; only the field of its
 * vendor is set.
 *
 * @field vendor {string} `openai`, `anthropic` or `gemini`
 * @field openai {openai.Client} the OpenAI (or OpenAI-compatible) client
 * @field anthropic {anthropic.Client} the Anthropic client
 * @field gemini {gemini.Client} the Gemini client
 */
export def struct Client {
    vendor as string,
    openai as openai.Client,
    anthropic as anthropic.Client,
    gemini as gemini.Client
};

/**
 * A failed request, a refused value or a malformed reply. Every error of
 * kind `"llm"` is one, so its fields are safe to read once the kind
 * matches.
 *
 * @field kind {string} always `"llm"` (`ERROR_KIND`)
 * @field message {string} what failed, starting with who reported it:
 *   `openai: `, `anthropic: `, `gemini: ` or `llm: `
 * @field status {int} the HTTP status the API answered (400, 401, 429,
 *   500, 529, ...); 0 when no answer was read and for a local check
 * @field vendor {string} the vendor of the `Client`; "" for a check that
 *   needs none
 * @field type {string} the vendor's error type: OpenAI's and Anthropic's
 *   `type` (`rate_limit_error`, ...), Google's status name
 *   (`RESOURCE_EXHAUSTED`, ...); "" when there is none
 * @field retryAfterMs {int} the wait the server asked for before another
 *   try, in milliseconds; 0 when it named none
 */
export def struct LlmError {
    kind as string,
    message as string,
    status as int,
    vendor as string,
    type as string,
    retryAfterMs as int
};

# --- errors -----------------------------------------------------------------

/**
 * Throw the LlmError of a check of the deck's own.
 *
 * @param vendor {string} the vendor it concerns, "" for none
 * @param message {string} what is wrong
 */
func fail(vendor as string, message as string) {
    throw LlmError{
        kind: ERROR_KIND,
        message: "llm: " + $message,
        status: 0,
        vendor: $vendor,
        type: "",
        retryAfterMs: 0
    };
}

/**
 * Whether a caught error goes on as it is: a generic kind, or an LlmError
 * already.
 *
 * @param kind {string} its kind
 * @return {bool} true to rethrow it unchanged
 */
func passes(kind as string) as bool {
    return $kind == ERROR_KIND or lists.contains(GENERIC_KINDS, $kind);
}

/**
 * Throw the LlmError a vendor deck's failure becomes. The message stays as
 * the vendor deck wrote it (`openai: ...`); a failure of another kind (an
 * interpreter error inside the deck, a malformed event) gets the vendor and
 * its kind in front.
 *
 * @param vendor {string} the vendor
 * @param kind {string} the caught kind
 * @param message {string} the caught message
 * @param status {int} its HTTP status, 0 for none
 * @param type {string} the vendor's error type, "" for none
 * @param wait {int} the wait the server asked for, ms
 */
func failFrom(
    vendor as string,
    kind as string,
    message as string,
    status as int,
    type as string,
    wait as int) {
    def text as string init $message;
    if ($kind != $vendor) {
        $text = $vendor + ": " + $kind + ": " + $message;
    }
    throw LlmError{
        kind: ERROR_KIND,
        message: $text,
        status: $status,
        vendor: $vendor,
        type: $type,
        retryAfterMs: $wait
    };
}

/**
 * Throw for a Client no constructor built.
 *
 * @param c {Client} the client
 */
func noVendor(c as Client) {
    fail(
        $c.vendor,
        "no vendor " + shown($c.vendor) + "; build the Client with connect, fromOpenai, " +
            "fromAnthropic or fromGemini");
}

/**
 * Refuse a request or reply made for another vendor than the client's.
 *
 * @param c {Client} the client
 * @param vendor {string} the vendor of the request or reply
 * @param what {string} `request` or `reply`, for the message
 */
func checkVendor(c as Client, vendor as string, what as string) {
    if (not lists.contains(VENDORS, $c.vendor)) {
        noVendor($c);
    }
    if ($vendor != $c.vendor) {
        fail(
            $c.vendor,
            "the " + $what + " was made for " + shown($vendor) + ", the client is " +
                shown($c.vendor));
    }
}

/**
 * Quote a caller's string for a message: cut to 60 characters, control
 * characters as `?`.
 *
 * @param text {string} the string
 * @return {string} it quoted
 */
func shown(text as string) as string {
    def cut as string init $text;
    def more as string init "";
    if (len($text) > 60) {
        $cut = $text[..60];
        $more = "...";
    }
    return "\"" + regex.replace(UNSHOWN, $cut, "?") + $more + "\"";
}

/**
 * A server's text for a message: control characters as spaces, cut to
 * `most` characters.
 *
 * @param text {string} the text
 * @param most {int} the most characters kept
 * @return {string} the cleaned text
 */
func cleaned(text as string, most as int) as string {
    def s as string init regex.replace(UNSHOWN, $text, " ");
    if (len($s) > $most) {
        return $s[..$most] + "...";
    }
    return $s;
}

# --- constructors -----------------------------------------------------------

/**
 * A client for OpenAI, Azure OpenAI or an OpenAI-compatible server
 * (Ollama, vLLM, llama.cpp, OpenRouter, ...).
 *
 * @param c {openai.Client} the client, from `openai.client` and its
 *   `with*` options
 * @return {Client} the client
 * @example
 *   def c as llm.Client init llm.fromOpenai(
 *       openai.withBaseUrl(openai.client(""), "http://127.0.0.1:11434/v1"));
 */
export func fromOpenai(c as openai.Client) as Client {
    def out as Client;
    $out.vendor = "openai";
    $out.openai = $c;
    return $out;
}

/**
 * A client for the Claude API.
 *
 * @param c {anthropic.Client} the client, from `anthropic.client` and its
 *   `with*` options
 * @return {Client} the client
 * @example
 *   def c as llm.Client init llm.fromAnthropic(anthropic.withRetries(anthropic.client($key), 4));
 */
export func fromAnthropic(c as anthropic.Client) as Client {
    def out as Client;
    $out.vendor = "anthropic";
    $out.anthropic = $c;
    return $out;
}

/**
 * A client for the Gemini API (Google AI Studio).
 *
 * @param c {gemini.Client} the client, from `gemini.client` and its
 *   `with*` options
 * @return {Client} the client
 * @example
 *   def c as llm.Client init llm.fromGemini(gemini.client($key));
 */
export func fromGemini(c as gemini.Client) as Client {
    def out as Client;
    $out.vendor = "gemini";
    $out.gemini = $c;
    return $out;
}

/**
 * A client by vendor name with the vendor deck's defaults, so a program
 * needs no import of the vendor deck and can take the vendor from a
 * configuration file. For another server, a CA certificate, timeouts or
 * retries, build the client with the vendor deck and use `fromOpenai`,
 * `fromAnthropic` or `fromGemini`.
 *
 * @param vendor {string} one of `VENDORS`
 * @param apiKey {string} the API key; "" sends none (OpenAI only, for a
 *   local server)
 * @return {Client} the client
 * @throws {LlmError} kind `"llm"` for an unknown vendor, or a key the
 *   vendor deck refuses
 * @example
 *   def c as llm.Client init llm.connect("gemini", os.getEnv("GEMINI_API_KEY"));
 */
export func connect(vendor as string, apiKey as string) as Client {
    try {
        match ($vendor) {
            when "openai" { return fromOpenai(openai.client($apiKey)); }
            when "anthropic" { return fromAnthropic(anthropic.client($apiKey)); }
            when "gemini" { return fromGemini(gemini.client($apiKey)); }
        }
    } catch (e) {
        if (passes($e.kind)) {
            throw $e;
        }
        failFrom($vendor, $e.kind, $e.message, 0, "", 0);
    }
    fail("", "a vendor is one of " + strings.join(VENDORS, ", ") + ", got " + shown($vendor));
}

/**
 * The vendor a client talks to, for a `match` that reaches the vendor
 * deck's own features through `$c.openai`, `$c.anthropic` or `$c.gemini`.
 *
 * @param c {Client} the client
 * @return {string} `openai`, `anthropic` or `gemini`; "" for a zero Client
 * @example
 *   if (llm.vendor($c) == "anthropic") {
 *       $req.body = anthropic.withThinking($req.body, "");
 *   }
 */
export func vendor(c as Client) as string {
    return $c.vendor;
}

/**
 * The models the key may use, as the ids a request names (Gemini's
 * without `models/`).
 *
 * @param c {Client} the client
 * @return {list of string} the ids, in the vendor's order
 * @throws {LlmError} kind `"llm"` when the API refuses the request
 */
export func models(c as Client) as list of string {
    try {
        match ($c.vendor) {
            when "openai" { return openaiModels($c.openai); }
            when "anthropic" { return anthropicModels($c.anthropic); }
            when "gemini" { return geminiModels($c.gemini); }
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
 * The ids of OpenAI's models.
 *
 * @param c {openai.Client} the client
 * @return {list of string} the ids
 */
func openaiModels(c as openai.Client) as list of string {
    def ids as list of string init [];
    for (def m in openai.models($c)) {
        $ids[] = $m.id;
    }
    return $ids;
}

/**
 * The ids of Anthropic's models.
 *
 * @param c {anthropic.Client} the client
 * @return {list of string} the ids
 */
func anthropicModels(c as anthropic.Client) as list of string {
    def ids as list of string init [];
    for (def m in anthropic.models($c)) {
        if (json.typeOf($m, "/id") == "string") {
            $ids[] = json.asString($m, "/id");
        }
    }
    return $ids;
}

/**
 * The ids of Gemini's models, without `models/`.
 *
 * @param c {gemini.Client} the client
 * @return {list of string} the ids
 */
func geminiModels(c as gemini.Client) as list of string {
    def ids as list of string init [];
    for (def m in gemini.models($c)) {
        $ids[] = strings.trimPrefix($m.name, "models/");
    }
    return $ids;
}
