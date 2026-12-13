#!/usr/bin/env -S jennifer run
# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.30.0

/**
 * Ask any vendor one question: jennifer run examples/ask.j
 *
 * The vendor, model and key come from the environment, so the same program
 * runs on all three:
 *
 *   LLM_VENDOR=anthropic LLM_MODEL=claude-opus-5-5 LLM_API_KEY=... jennifer run examples/ask.j
 *   LLM_VENDOR=gemini LLM_MODEL=gemini-3.8-flash LLM_API_KEY=... jennifer run examples/ask.j
 *
 * Live: CI only parses it.
 */

use io;
use os;

import "../src/llm.j" as llm;

def c as llm.Client init llm.connect(os.getEnv("LLM_VENDOR"), os.getEnv("LLM_API_KEY"));
def req as llm.Request init llm.newRequest($c, os.getEnv("LLM_MODEL"));
$req = llm.withSystem($req, "Answer in one sentence.");
$req = llm.addUserText($req, "Why is the sky blue?");
$req = llm.withMaxTokens($req, 200);

try {
    def reply as llm.Reply init llm.chat($c, $req);
    io.printf("%s\n", $reply.text);
    io.printf(
        "[%s, stop %s (%s), %d tokens in, %d out]\n",
        llm.vendor($c),
        $reply.stop,
        $reply.vendorStop,
        $reply.usage.inputTokens,
        $reply.usage.outputTokens);
} catch (e) {
    if ($e.kind != "llm") {
        throw $e;
    }
    def le as llm.LlmError init $e;
    io.printf("failed (HTTP %d, %s): %s\n", $le.status, $le.type, $le.message);
    if ($le.retryAfterMs > 0) {
        io.printf("the server asks to wait %d ms\n", $le.retryAfterMs);
    }
}
