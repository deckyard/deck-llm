# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.30.0

# llm - canned replies and event streams for the fakes, in each API's own
# shape (the vendors' API references). Spliced into llm_test.j via include.

# the models the tests name
def const MODELS as map of string to string init {
    "openai": "gpt-5.4-mini",
    "anthropic": "claude-opus-5-5",
    "gemini": "gemini-3.8-flash"
};

# a plain answer, "Hello.", 10 tokens in and 3 out
def const HELLO as map of string to string init {
    "openai": '{"id": "chatcmpl-1", "object": "chat.completion", "created": 1,' +
        ' "model": "gpt-5.4-mini", "choices": [{"index": 0, "message": {"role": "assistant",' +
        ' "content": "Hello."}, "finish_reason": "stop"}], "usage": {"prompt_tokens": 10,' +
        ' "completion_tokens": 3, "total_tokens": 13}}',
    "anthropic": '{"id": "msg_1", "type": "message", "role": "assistant",' +
        ' "model": "claude-opus-5-5", "content": [{"type": "text", "text": "Hello."}],' +
        ' "stop_reason": "end_turn", "stop_sequence": null, "usage": {"input_tokens": 10,' +
        ' "output_tokens": 3}}',
    "gemini": '{"candidates": [{"content": {"role": "model", "parts": [{"text": "Hello."}]},' +
        ' "finishReason": "STOP"}], "usageMetadata": {"promptTokenCount": 10,' +
        ' "candidatesTokenCount": 3, "totalTokenCount": 13}, "modelVersion": "gemini-3.8-flash"}'
};

# a call of getWeather for Paris, 20 tokens in and 5 out
def const CALL as map of string to string init {
    "openai": '{"id": "chatcmpl-2", "object": "chat.completion", "created": 1,' +
        ' "model": "gpt-5.4-mini", "choices": [{"index": 0, "message": {"role": "assistant",' +
        ' "content": null, "tool_calls": [{"id": "call_1", "type": "function",' +
        ' "function": {"name": "getWeather", "arguments": "{\"city\": \"Paris\"}"}}]},' +
        ' "finish_reason": "tool_calls"}], "usage": {"prompt_tokens": 20, "completion_tokens": 5,' +
        ' "total_tokens": 25}}',
    "anthropic": '{"id": "msg_2", "type": "message", "role": "assistant",' +
        ' "model": "claude-opus-5-5", "content": [{"type": "tool_use", "id": "toolu_1",' +
        ' "name": "getWeather", "input": {"city": "Paris"}}], "stop_reason": "tool_use",' +
        ' "stop_sequence": null, "usage": {"input_tokens": 20, "output_tokens": 5}}',
    "gemini": '{"candidates": [{"content": {"role": "model",' +
        ' "parts": [{"functionCall": {"id": "fc_1", "name": "getWeather",' +
        ' "args": {"city": "Paris"}}}]}, "finishReason": "STOP"}],' +
        ' "usageMetadata": {"promptTokenCount": 20, "candidatesTokenCount": 5,' +
        ' "totalTokenCount": 25}}'
};

# the ids each vendor gives the call
def const CALL_IDS as map of string to string init {
    "openai": "call_1",
    "anthropic": "toolu_1",
    "gemini": "fc_1"
};

# an answer cut off at its length cap
def const CUT as map of string to string init {
    "openai": '{"choices": [{"index": 0, "message": {"role": "assistant", "content": "{\"a\": "},' +
        ' "finish_reason": "length"}], "usage": {"prompt_tokens": 1, "completion_tokens": 1,' +
        ' "total_tokens": 2}}',
    "anthropic": '{"type": "message", "role": "assistant", "content": [{"type": "text",' +
        ' "text": "{\"a\": "}], "stop_reason": "max_tokens", "usage": {"input_tokens": 1,' +
        ' "output_tokens": 1}}',
    "gemini": '{"candidates": [{"content": {"role": "model", "parts": [{"text": "{\"a\": "}]},' +
        ' "finishReason": "MAX_TOKENS"}], "usageMetadata": {"promptTokenCount": 1,' +
        ' "candidatesTokenCount": 1, "totalTokenCount": 2}}'
};

# a refused answer
def const REFUSED as map of string to string init {
    "openai": '{"choices": [{"index": 0, "message": {"role": "assistant", "content": null,' +
        ' "refusal": "I cannot help with that."}, "finish_reason": "stop"}],' +
        ' "usage": {"prompt_tokens": 1, "completion_tokens": 1, "total_tokens": 2}}',
    "anthropic": '{"type": "message", "role": "assistant", "content": [],' +
        ' "stop_reason": "refusal", "usage": {"input_tokens": 1, "output_tokens": 1}}',
    "gemini": '{"promptFeedback": {"blockReason": "SAFETY"},' +
        ' "usageMetadata": {"promptTokenCount": 1, "totalTokenCount": 1}}'
};

# what each vendor's word for the refusal is
def const REFUSED_WORDS as map of string to string init {
    "openai": "stop",
    "anthropic": "refusal",
    "gemini": "SAFETY"
};

# a JSON answer for a structured-output request
def const JSON_ANSWER as map of string to string init {
    "openai": '{"choices": [{"index": 0, "message": {"role": "assistant",' +
        ' "content": "{\"city\": \"Paris\"}"}, "finish_reason": "stop"}],' +
        ' "usage": {"prompt_tokens": 1, "completion_tokens": 1, "total_tokens": 2}}',
    "anthropic": '{"type": "message", "role": "assistant", "content": [{"type": "text",' +
        ' "text": "{\"city\": \"Paris\"}"}], "stop_reason": "end_turn",' +
        ' "usage": {"input_tokens": 1, "output_tokens": 1}}',
    "gemini": '{"candidates": [{"content": {"role": "model",' +
        ' "parts": [{"text": "{\"city\": \"Paris\"}"}]}, "finishReason": "STOP"}],' +
        ' "usageMetadata": {"promptTokenCount": 1, "candidatesTokenCount": 1,' +
        ' "totalTokenCount": 2}}'
};

# a rate-limit refusal, the body each API sends
def const LIMITED as map of string to string init {
    "openai": '{"error": {"message": "Rate limit reached.", "type": "rate_limit_error",' +
        ' "param": null, "code": "rate_limit_exceeded"}}',
    "anthropic": '{"type": "error", "error": {"type": "rate_limit_error",' +
        ' "message": "Rate limit reached."}, "request_id": "req_1"}',
    "gemini": '{"error": {"code": 429, "message": "Rate limit reached.",' +
        ' "status": "RESOURCE_EXHAUSTED"}}'
};

# the error type each vendor reports for it
def const LIMITED_TYPES as map of string to string init {
    "openai": "rate_limit_error",
    "anthropic": "rate_limit_error",
    "gemini": "RESOURCE_EXHAUSTED"
};

# the model listing
def const MODEL_LIST as map of string to string init {
    "openai": '{"object": "list", "data": [{"id": "gpt-5.4-mini", "object": "model",' +
        ' "created": 1, "owned_by": "openai"}, {"id": "gpt-6-astra", "object": "model",' +
        ' "created": 2, "owned_by": "openai"}]}',
    "anthropic": '{"data": [{"type": "model", "id": "claude-opus-5-5",' +
        ' "display_name": "Claude Opus 5.5", "created_at": "2026-01-01T00:00:00Z"},' +
        ' {"type": "model", "id": "claude-haiku-5-5", "display_name": "Claude Haiku 5.5",' +
        ' "created_at": "2026-01-01T00:00:00Z"}], "has_more": false,' +
        ' "first_id": "claude-opus-5-5", "last_id": "claude-haiku-5-5"}',
    "gemini": '{"models": [{"name": "models/gemini-3.8-flash", "displayName": "Gemini 3.8 Flash",' +
        ' "inputTokenLimit": 1048576, "outputTokenLimit": 65536,' +
        ' "supportedGenerationMethods": ["generateContent"]}, {"name": "models/gemini-3.8-pro",' +
        ' "displayName": "Gemini 3.8 Pro", "inputTokenLimit": 1048576, "outputTokenLimit": 65536,' +
        ' "supportedGenerationMethods": ["generateContent"]}]}'
};

# "Hello." streamed in two pieces, with its token counts
def const HELLO_STREAM as map of string to string init {
    "openai": 'data: {"id": "chatcmpl-1", "object": "chat.completion.chunk", "created": 1,' +
        ' "model": "gpt-5.4-mini", "choices": [{"index": 0, "delta": {"role": "assistant",' +
        ' "content": ""}, "finish_reason": null}]}

data: {"id": "chatcmpl-1", "object": "chat.completion.chunk", "created": 1,' +
        ' "model": "gpt-5.4-mini", "choices": [{"index": 0, "delta": {"content": "Hel"},' +
        ' "finish_reason": null}]}

data: {"id": "chatcmpl-1", "object": "chat.completion.chunk", "created": 1,' +
        ' "model": "gpt-5.4-mini", "choices": [{"index": 0, "delta": {"content": "lo."},' +
        ' "finish_reason": null}]}

data: {"id": "chatcmpl-1", "object": "chat.completion.chunk", "created": 1,' +
        ' "model": "gpt-5.4-mini", "choices": [{"index": 0, "delta": {}, "finish_reason": "stop"}]}

data: {"id": "chatcmpl-1", "object": "chat.completion.chunk", "created": 1,' +
        ' "model": "gpt-5.4-mini", "choices": [], "usage": {"prompt_tokens": 10,' +
        ' "completion_tokens": 3, "total_tokens": 13}}

data: [DONE]

',
    "anthropic": 'event: message_start
data: {"type": "message_start", "message": {"id": "msg_1", "type": "message",' +
        ' "role": "assistant", "model": "claude-opus-5-5", "content": [], "stop_reason": null,' +
        ' "stop_sequence": null, "usage": {"input_tokens": 10, "output_tokens": 1}}}

event: content_block_start
data: {"type": "content_block_start", "index": 0, "content_block": {"type": "text", "text": ""}}

event: ping
data: {"type": "ping"}

event: content_block_delta
data: {"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": "Hel"}}

event: content_block_delta
data: {"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": "lo."}}

event: content_block_stop
data: {"type": "content_block_stop", "index": 0}

event: message_delta
data: {"type": "message_delta", "delta": {"stop_reason": "end_turn", "stop_sequence": null},' +
        ' "usage": {"output_tokens": 3}}

event: message_stop
data: {"type": "message_stop"}

',
    "gemini": 'data: {"candidates": [{"content": {"role": "model", "parts": [{"text": "Hel"}]}}],' +
        ' "usageMetadata": {"promptTokenCount": 10, "totalTokenCount": 10},' +
        ' "modelVersion": "gemini-3.8-flash"}

data: {"candidates": [{"content": {"role": "model", "parts": [{"text": "lo."}]},' +
        ' "finishReason": "STOP"}], "usageMetadata": {"promptTokenCount": 10,' +
        ' "candidatesTokenCount": 3, "totalTokenCount": 13}, "modelVersion": "gemini-3.8-flash"}

'
};

# the getWeather call streamed: reasoning first, the arguments in pieces
def const CALL_STREAM as map of string to string init {
    "openai": 'data: {"id": "chatcmpl-2", "object": "chat.completion.chunk", "created": 1,' +
        ' "model": "gpt-5.4-mini", "choices": [{"index": 0, "delta": {"role": "assistant",' +
        ' "content": null, "reasoning_content": "Need weather."}, "finish_reason": null}]}

data: {"id": "chatcmpl-2", "object": "chat.completion.chunk", "created": 1,' +
        ' "model": "gpt-5.4-mini", "choices": [{"index": 0, "delta": {"tool_calls": [{"index": 0,' +
        ' "id": "call_1", "type": "function", "function": {"name": "getWeather",' +
        ' "arguments": ""}}]},' +
        ' "finish_reason": null}]}

data: {"id": "chatcmpl-2", "object": "chat.completion.chunk", "created": 1,' +
        ' "model": "gpt-5.4-mini", "choices": [{"index": 0, "delta": {"tool_calls": [{"index": 0,' +
        ' "function": {"arguments": "{\"city\": "}}]}, "finish_reason": null}]}

data: {"id": "chatcmpl-2", "object": "chat.completion.chunk", "created": 1,' +
        ' "model": "gpt-5.4-mini", "choices": [{"index": 0, "delta": {"tool_calls": [{"index": 0,' +
        ' "function": {"arguments": "\"Paris\"}"}}]}, "finish_reason": null}]}

data: {"id": "chatcmpl-2", "object": "chat.completion.chunk", "created": 1,' +
        ' "model": "gpt-5.4-mini", "choices": [{"index": 0, "delta": {},' +
        ' "finish_reason": "tool_calls"}]}

data: {"id": "chatcmpl-2", "object": "chat.completion.chunk", "created": 1,' +
        ' "model": "gpt-5.4-mini", "choices": [], "usage": {"prompt_tokens": 20,' +
        ' "completion_tokens": 5, "total_tokens": 25}}

data: [DONE]

',
    "anthropic": 'event: message_start
data: {"type": "message_start", "message": {"id": "msg_2", "type": "message",' +
        ' "role": "assistant", "model": "claude-opus-5-5", "content": [], "stop_reason": null,' +
        ' "stop_sequence": null, "usage": {"input_tokens": 20, "output_tokens": 1}}}

event: content_block_start
data: {"type": "content_block_start", "index": 0, "content_block": {"type": "thinking",' +
        ' "thinking": "", "signature": ""}}

event: content_block_delta
data: {"type": "content_block_delta", "index": 0, "delta": {"type": "thinking_delta",' +
        ' "thinking": "Need weather."}}

event: content_block_delta
data: {"type": "content_block_delta", "index": 0, "delta": {"type": "signature_delta",' +
        ' "signature": "c2lnMQ=="}}

event: content_block_stop
data: {"type": "content_block_stop", "index": 0}

event: content_block_start
data: {"type": "content_block_start", "index": 1, "content_block": {"type": "tool_use",' +
        ' "id": "toolu_1", "name": "getWeather", "input": {}}}

event: content_block_delta
data: {"type": "content_block_delta", "index": 1, "delta": {"type": "input_json_delta",' +
        ' "partial_json": "{\"city\": "}}

event: content_block_delta
data: {"type": "content_block_delta", "index": 1, "delta": {"type": "input_json_delta",' +
        ' "partial_json": "\"Paris\"}"}}

event: content_block_stop
data: {"type": "content_block_stop", "index": 1}

event: message_delta
data: {"type": "message_delta", "delta": {"stop_reason": "tool_use", "stop_sequence": null},' +
        ' "usage": {"output_tokens": 5}}

event: message_stop
data: {"type": "message_stop"}

',
    "gemini": 'data: {"candidates": [{"content": {"role": "model",' +
        ' "parts": [{"text": "Need weather.", "thought": true}]}}],' +
        ' "usageMetadata": {"promptTokenCount": 20, "totalTokenCount": 20}}

data: {"candidates": [{"content": {"role": "model", "parts": [{"functionCall": {"id": "fc_1",' +
        ' "name": "getWeather", "args": {"city": "Paris"}}, "thoughtSignature": "c2lnMQ=="}]},' +
        ' "finishReason": "STOP"}], "usageMetadata": {"promptTokenCount": 20,' +
        ' "candidatesTokenCount": 5, "totalTokenCount": 25}}

'
};

# a stream the server ends early: the reply never finishes (Gemini's
# streams end without a marker, so it has none)
def const CUT_STREAM as map of string to string init {
    "openai": 'data: {"id": "chatcmpl-3", "object": "chat.completion.chunk", "created": 1,' +
        ' "model": "gpt-5.4-mini", "choices": [{"index": 0, "delta": {"content": "Hel"},' +
        ' "finish_reason": null}]}

',
    "anthropic": 'event: message_start
data: {"type": "message_start", "message": {"id": "msg_3", "type": "message",' +
        ' "role": "assistant", "model": "claude-opus-5-5", "content": [], "stop_reason": null,' +
        ' "usage": {"input_tokens": 1, "output_tokens": 1}}}

event: content_block_start
data: {"type": "content_block_start", "index": 0, "content_block": {"type": "text", "text": ""}}

event: content_block_delta
data: {"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": "Hel"}}

'
};

# an error event after the reply began
def const ERROR_STREAM as map of string to string init {
    "openai": 'data: {"error": {"message": "The server had an error.", "type": "server_error"}}

',
    "anthropic": 'event: error
data: {"type": "error", "error": {"type": "overloaded_error", "message": "Overloaded"}}

',
    "gemini": 'data: {"error": {"code": 503, "message": "The model is overloaded.",' +
        ' "status": "UNAVAILABLE"}}

'
};

# the error type of ERROR_STREAM
def const ERROR_STREAM_TYPES as map of string to string init {
    "openai": "server_error",
    "anthropic": "overloaded_error",
    "gemini": "UNAVAILABLE"
};
