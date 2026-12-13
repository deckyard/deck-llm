# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.30.0

# llm - stream: a reply read as it is generated, through the vendor decks'
# own streams. Spliced into llm.j via include.

/**
 * A reply being streamed: the vendor deck's stream. Read it with `next`
 * until `done`, then take the whole reply with `streamReply`. Copies share
 * the connection: go on with the `stream` of the last `Chunk`.
 *
 * @field vendor {string} the vendor
 * @field openai {openai.Stream} the OpenAI stream
 * @field anthropic {anthropic.Stream} the Anthropic stream
 * @field gemini {gemini.Stream} the Gemini stream
 * @field done {bool} whether the reply has ended
 */
export def struct Stream {
    vendor as string,
    openai as openai.Stream,
    anthropic as anthropic.Stream,
    gemini as gemini.Stream,
    done as bool
};

/**
 * One piece of a streamed reply.
 *
 * @field text {string} answer text that arrived, "" for none
 * @field reasoning {string} reasoning text that arrived (OpenAI-compatible
 *   `reasoning_content`, Anthropic thinking, Gemini thoughts), "" for none
 * @field done {bool} whether the reply has ended; `text` and `reasoning`
 *   are then ""
 * @field stream {Stream} the stream to read on from
 */
export def struct Chunk {
    text as string,
    reasoning as string,
    done as bool,
    stream as Stream
};

/**
 * Send a request with streaming on and return once the reply has begun,
 * through the vendor deck's `openStream`: its settings, checks and
 * headers apply. A stream is never retried.
 *
 * @param c {Client} the client
 * @param req {Request} the request, of the client's vendor
 * @return {Stream} the stream, nothing of the reply read yet
 * @throws {LlmError} kind `"llm"` when the API refuses the request (its
 *   status and error type) or the vendor deck refuses to send it
 * @throws {Error} kind `"limit"`, `"timeout"`, `"cancelled"` or `"net"`,
 *   unchanged
 * @example
 *   def s as llm.Stream init llm.openStream($c, $req);
 */
export func openStream(c as Client, req as Request) as Stream {
    checkVendor($c, $req.vendor, "request");
    def s as Stream;
    $s.vendor = $c.vendor;
    try {
        match ($c.vendor) {
            when "openai" { $s.openai = openai.openStream($c.openai, $req.body); }
            when "anthropic" { $s.anthropic = anthropic.openStream($c.anthropic, $req.body); }
            when "gemini" { $s.gemini = gemini.openStream($c.gemini, $req.body); }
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
    return $s;
}

/**
 * The next piece of a streamed reply. Events that carry no text (tool
 * input, signatures, counts) are taken in on the way by the vendor deck; a
 * `Chunk` has text or reasoning, or is `done`. Reading a done stream
 * returns `done` again.
 *
 * @param s {Stream} the stream
 * @return {Chunk} the piece and the stream to go on with
 * @throws {LlmError} kind `"llm"` when the API sends an error event or a
 *   malformed one
 * @throws {Error} kind `"closed"` when the stream ends before the reply
 *   did; `"limit"`, `"timeout"`, `"cancelled"` or `"net"`, unchanged
 * @example
 *   while (true) {
 *       def ch as llm.Chunk init llm.next($s);
 *       $s = $ch.stream;
 *       if ($ch.done) {
 *           break;
 *       }
 *       io.printf("%s", $ch.text);
 *   }
 */
export func next(s as Stream) as Chunk {
    if ($s.done) {
        return Chunk{text: "", reasoning: "", done: true, stream: $s};
    }
    try {
        match ($s.vendor) {
            when "openai" { return openaiNext($s); }
            when "anthropic" { return anthropicNext($s); }
            when "gemini" { return geminiNext($s); }
        }
    } catch (e) {
        if (passes($e.kind)) {
            throw $e;
        }
        def status as int init 0;
        def type as string init "";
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
        failFrom($s.vendor, $e.kind, $e.message, $status, $type, 0);
    }
    fail($s.vendor, "no vendor " + shown($s.vendor) + "; open the Stream with openStream");
}

/**
 * End a stream early (safe twice). From another task, it ends a `next`
 * waiting there with kind `"closed"`.
 *
 * @param s {Stream} the stream
 * @return {null} nothing
 */
export func closeStream(s as Stream) as null {
    match ($s.vendor) {
        when "openai" { openai.closeStream($s.openai); }
        when "anthropic" { anthropic.closeStream($s.anthropic); }
        when "gemini" { gemini.closeStream($s.gemini); }
    }
}

/**
 * The whole reply of a stream that is `done`, as `chat` would have
 * returned it: the vendor deck puts `raw` together in its own format, so
 * `addReply` takes it.
 *
 * @param s {Stream} the stream, read to its end
 * @return {Reply} the reply
 * @throws {LlmError} kind `"llm"` when the stream is not done or the
 *   reply is malformed
 */
export func streamReply(s as Stream) as Reply {
    if (not $s.done) {
        fail($s.vendor, "the stream is not done: read it with next until a chunk is done");
    }
    try {
        match ($s.vendor) {
            when "openai" { return replyOf("openai", openai.streamReply($s.openai)); }
            when "anthropic" { return replyOf("anthropic", anthropic.streamReply($s.anthropic)); }
        }
        return replyOf("gemini", gemini.streamReply($s.gemini));
    } catch (e) {
        if (passes($e.kind)) {
            throw $e;
        }
        failFrom($s.vendor, $e.kind, $e.message, 0, "", 0);
    }
}

/**
 * Read an OpenAI stream until a piece with text, or its end.
 *
 * @param s {Stream} the stream
 * @return {Chunk} the piece
 */
func openaiNext(s as Stream) as Chunk {
    def st as Stream init $s;
    while (true) {
        def ch as openai.Chunk init openai.next($st.openai);
        $st.openai = $ch.stream;
        $st.done = $ch.done;
        if ($ch.done or $ch.text != "" or $ch.reasoning != "") {
            return Chunk{text: $ch.text, reasoning: $ch.reasoning, done: $ch.done, stream: $st};
        }
    }
}

/**
 * Read an Anthropic stream until an event with text or thinking, or its
 * end.
 *
 * @param s {Stream} the stream
 * @return {Chunk} the piece
 */
func anthropicNext(s as Stream) as Chunk {
    def st as Stream init $s;
    while (true) {
        def ev as anthropic.StreamEvent init anthropic.next($st.anthropic);
        $st.anthropic = $ev.stream;
        $st.done = $ev.done;
        if ($ev.done or $ev.text != "" or $ev.thinking != "") {
            return Chunk{text: $ev.text, reasoning: $ev.thinking, done: $ev.done, stream: $st};
        }
    }
}

/**
 * Read a Gemini stream until a piece with text or thoughts, or its end.
 *
 * @param s {Stream} the stream
 * @return {Chunk} the piece
 */
func geminiNext(s as Stream) as Chunk {
    def st as Stream init $s;
    while (true) {
        def ch as gemini.Chunk init gemini.next($st.gemini);
        $st.gemini = $ch.stream;
        $st.done = $ch.done;
        if ($ch.done or $ch.text != "" or $ch.thoughts != "") {
            return Chunk{text: $ch.text, reasoning: $ch.thoughts, done: $ch.done, stream: $st};
        }
    }
}
