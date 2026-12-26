#!/usr/bin/env -S jennifer run
# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.30.0

/**
 * Print a reply as it is generated: jennifer run examples/stream.j
 *
 * Then the whole reply goes back into the conversation for a second
 * question. Vendor, model and key from LLM_VENDOR, LLM_MODEL and
 * LLM_API_KEY. Live: CI only parses it.
 */

use io;
use os;

import "../src/llm.j" as llm;

/**
 * Stream one request to stdout.
 *
 * @param cArg {llm.Client} the client
 * @param reqArg {llm.Request} the request
 * @return {llm.Reply} the whole reply
 */
func streamed(cArg as llm.Client, reqArg as llm.Request) as llm.Reply {
    def s as llm.Stream init llm.openStream($cArg, $reqArg);
    while (true) {
        def ch as llm.Chunk init llm.next($s);
        $s = $ch.stream;
        if ($ch.done) {
            break;
        }
        io.printf("%s", $ch.text);
    }
    io.printf("\n");
    return llm.streamReply($s);
}

def c as llm.Client init llm.connect(os.getEnv("LLM_VENDOR"), os.getEnv("LLM_API_KEY"));
def req as llm.Request init llm.newRequest($c, os.getEnv("LLM_MODEL"));
$req = llm.addUserText($req, "Write four lines about the sea.");
def first as llm.Reply init streamed($c, $req);
$req = llm.addReply($req, $first);
$req = llm.addUserText($req, "Now the same about mountains.");
def second as llm.Reply init streamed($c, $req);
io.printf("[%d + %d tokens]\n", $first.usage.totalTokens, $second.usage.totalTokens);
