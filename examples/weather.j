#!/usr/bin/env -S jennifer run
# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.30.0

/**
 * A tool loop on any vendor: jennifer run examples/weather.j
 *
 * The model calls `getWeather` for each city it needs; the handler answers
 * from a table, or with a tool error the model can read. Vendor, model and
 * key from LLM_VENDOR, LLM_MODEL and LLM_API_KEY. Live: CI only parses it.
 */

use io;
use json;
use maps;
use os;

import "../src/llm.j" as llm;

def const SCHEMA as string init '{"type": "object", "properties": {"city": {"type": "string"}},
    "required": ["city"], "additionalProperties": false}';

def const WEATHER as map of string to string init {"Paris": "18 C, sunny", "Oslo": "4 C, rain"};

/**
 * The tool handler.
 *
 * @param name {string} the tool the model called
 * @param input {json.Value} its arguments
 * @return {json.Value} the result for the model
 */
func runTool(name as string, input as json.Value) as json.Value {
    def city as string init json.asString($input, "/city");
    if (not maps.has(WEATHER, $city)) {
        return llm.toolError("no weather for " + $city);
    }
    return llm.toolText(WEATHER[$city]);
}

def c as llm.Client init llm.connect(os.getEnv("LLM_VENDOR"), os.getEnv("LLM_API_KEY"));
def req as llm.Request init llm.newRequest($c, os.getEnv("LLM_MODEL"));
$req = llm.addTool($req, llm.tool("getWeather", "The weather in a city now.", json.decode(SCHEMA)));
$req = llm.addUserText($req, "Is it warmer in Paris or in Oslo?");

def run as llm.ToolRun init llm.runTools($c, $req, runTool, 10);
io.printf("%s\n", $run.reply.text);
io.printf(
    "[%d requests, %d tool calls, %d tokens]\n",
    $run.turns,
    $run.calls,
    $run.usage.totalTokens);
