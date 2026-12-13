# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.30.0
# pragma-jennifer-capability: net

/**
 * One chat API over OpenAI, Anthropic and Gemini: a `Client` wraps the
 * client of one vendor deck (`@deckyard/openai`, `@deckyard/anthropic`,
 * `@deckyard/gemini`), and the same program builds a request, chats, runs
 * a tool loop or streams a reply on whichever vendor it holds.
 *
 * A conversation stays in its vendor's own format: a `Request` is the
 * vendor's request document and the vendor's name, and a `Reply` carries
 * the vendor's reply next to the normalised text, tool calls, stop reason
 * and token counts. Vendor features (thinking, caching, safety settings,
 * images) are set on `Request.body` with the vendor deck, whose client
 * stays in its field of the `Client` (`vendor(c)` names it).
 *
 * Every failure is an `LlmError` (kind `"llm"`) naming the vendor and the
 * HTTP status, except the generic kinds `"limit"`, `"timeout"`, `"closed"`,
 * `"cancelled"` and `"net"` (a `net.NetError`), which pass through
 * unchanged, and whatever a tool handler throws.
 *
 * | topic | covers |
 * | --- | --- |
 * | `core` | `Client`, `LlmError`, the constructors, `connect`, `vendor`, `models` |
 * | `chat` | `Request`, `Reply`, the request builders, `chat`, `parsed` |
 * | `tools` | `tool`, `addToolResults`, `runTools`, `runToolsWith` |
 * | `stream` | `openStream`, `next`, `closeStream`, `streamReply`, over the vendor decks' streams |
 *
 * @module llm
 * @example
 *   def c as llm.Client init llm.connect("anthropic", os.getEnv("ANTHROPIC_API_KEY"));
 *   def req as llm.Request init llm.newRequest($c, "claude-opus-5-5");
 *   $req = llm.addUserText($req, "Say hello.");
 *   io.printf("%s\n", llm.chat($c, $req).text);
 */
use convert;
use encoding;
use io;
use json;
use lists;
use regex;
use strings;

import "@deckyard/openai/" as openai;
import "@deckyard/anthropic/" as anthropic;
import "@deckyard/gemini/" as gemini;

include "topics/core.j";
include "topics/chat.j";
include "topics/tools.j";
include "topics/stream.j";
