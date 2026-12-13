# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.30.0

/**
 * The conformance suite: jennifer test src/llm_test.j
 *
 * No test needs an API key or a model server. A loopback `httpd` fake
 * (`fake` in the core overlay) answers each request with the next canned
 * reply of one vendor and records what it got, so every call runs on all
 * three vendors and must give the same normalised value, with the
 * requests the vendor decks are expected to send. The canned replies and
 * event streams are in `topics/fixtures/replies_test.j`. The topic
 * overlays are fragments spliced in here, not standalone suites.
 */
use httpd;
use task;
use testing;

include "topics/fixtures/replies_test.j";
include "topics/core_test.j";
include "topics/chat_test.j";
include "topics/tools_test.j";
include "topics/stream_test.j";
