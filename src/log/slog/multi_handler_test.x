// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/multi_handler_test.go
module slog

import bytes
import context
import errors
import testing
import time

// MockFailingHandler is a handler that always returns an error
// from its Handle method.
struct MockFailingHandler {
    export handler: Handler,
    err: Error,
}

export function (self_recv: MockFailingHandler).enabled(p_0: context::Context, p_1: Level) -> boolean {
    return self_recv.handler.enabled(p_0, p_1)
}

export function (self_recv: MockFailingHandler).with_attrs(attrs: [Attr]) -> Handler {
    return self_recv.handler.with_attrs(attrs)
}

export function (self_recv: MockFailingHandler).with_group(name: string) -> Handler {
    return self_recv.handler.with_group(name)
}

export function (h: &MockFailingHandler).handle(ctx: context::Context, r: Record) -> Error {
    _ = h.handler.handle(ctx, r)
    return h.err
}

export function test_multi_handler(mutable t: &testing::T) {
    t.run("Handle sends log to all handlers", function(t: &testing::T) {
        let mutable buf1 = bytes::Buffer {}
        let mutable buf2 = bytes::Buffer {}
        let h1 = new_text_handler(&buf1, nil)
        let h2 = new_json_handler(&buf2, nil)
        let multi = new_multi_handler(h1, h2)
        let mutable logger = new(multi)
        logger.info("hello world", "user", "test")
        check_log_output(t, buf1.string(), "time=" + TEXT_TIME_RE + " level=INFO msg=\"hello world\" user=test")
        check_log_output(t, buf2.string(), "{\"time\":\"" + JSON_TIME_RE + "\",\"level\":\"INFO\",\"msg\":\"hello world\",\"user\":\"test\"}")
    })
    t.run("Enabled returns true if any handler is enabled", function(mutable t: &testing::T) {
        let h1 = new_text_handler(&bytes::Buffer {}, &HandlerOptions { level: LEVEL_ERROR })
        let h2 = new_text_handler(&bytes::Buffer {}, &HandlerOptions { level: LEVEL_INFO })
        let mutable multi = new_multi_handler(h1, h2)
        if not multi.enabled(context::background(), LEVEL_INFO) {
            t.common.error("Enabled should be true for INFO level, but got false")
        }
        if not multi.enabled(context::background(), LEVEL_ERROR) {
            t.common.error("Enabled should be true for ERROR level, but got false")
        }
    })
    t.run("Enabled returns false if no handlers are enabled", function(mutable t: &testing::T) {
        let h1 = new_text_handler(&bytes::Buffer {}, &HandlerOptions { level: LEVEL_ERROR })
        let h2 = new_text_handler(&bytes::Buffer {}, &HandlerOptions { level: LEVEL_INFO })
        let mutable multi = new_multi_handler(h1, h2)
        if multi.enabled(context::background(), LEVEL_DEBUG) {
            t.common.error("Enabled should be false for DEBUG level, but got true")
        }
    })
    t.run("WithAttrs propagates attributes to all handlers", function(t: &testing::T) {
        let mutable buf1 = bytes::Buffer {}
        let mutable buf2 = bytes::Buffer {}
        let h1 = new_text_handler(&buf1, nil)
        let h2 = new_json_handler(&buf2, nil)
        let multi = new_multi_handler(h1, h2).with_attrs([string("request_id", "123")])
        let mutable logger = new(multi)
        logger.info("request processed")
        check_log_output(t, buf1.string(), "time=" + TEXT_TIME_RE + " level=INFO msg=\"request processed\" request_id=123")
        check_log_output(t, buf2.string(), "{\"time\":\"" + JSON_TIME_RE + "\",\"level\":\"INFO\",\"msg\":\"request processed\",\"request_id\":\"123\"}")
    })
    t.run("WithGroup propagates group to all handlers", function(t: &testing::T) {
        let mutable buf1 = bytes::Buffer {}
        let mutable buf2 = bytes::Buffer {}
        let h1 = new_text_handler(&buf1, &HandlerOptions { add_source: false })
        let h2 = new_json_handler(&buf2, &HandlerOptions { add_source: false })
        let multi = new_multi_handler(h1, h2).with_group("req")
        let mutable logger = new(multi)
        logger.info("user login", "user_id", 42)
        check_log_output(t, buf1.string(), "time=" + TEXT_TIME_RE + " level=INFO msg=\"user login\" req.user_id=42")
        check_log_output(t, buf2.string(), "{\"time\":\"" + JSON_TIME_RE + "\",\"level\":\"INFO\",\"msg\":\"user login\",\"req\":{\"user_id\":42}}")
    })
    t.run("Handle propagates errors from handlers", function(mutable t: &testing::T) {
        let err_fail = errors::new("mock failing")
        let mutable buf1 = bytes::Buffer {}
        let mutable buf2 = bytes::Buffer {}
        let h1 = new_text_handler(&buf1, nil)
        let h2 = &MockFailingHandler { handler: new_json_handler(&buf2, nil), err: err_fail }
        let mutable multi = new_multi_handler(h2, h1)
        let err = multi.handle(context::background(), new_record(time::now(), LEVEL_INFO, "test message", 0))
        if not errors::is(err, err_fail) {
            t.common.errorf("Expected error: %v, but got: %v", err_fail, err)
        }
        check_log_output(t, buf1.string(), "time=" + TEXT_TIME_RE + " level=INFO msg=\"test message\"")
        check_log_output(t, buf2.string(), "{\"time\":\"" + JSON_TIME_RE + "\",\"level\":\"INFO\",\"msg\":\"test message\"}")
    })
    t.run("Handle with no handlers", function(mutable t: &testing::T) {
        let mutable multi = new_multi_handler()
        let mutable logger = new(multi)
        logger.info("nothing")
        let err = multi.handle(context::background(), new_record(time::now(), LEVEL_INFO, "test", 0))
        if err != nil {
            t.common.errorf("Handle with no sub-handlers should return nil, but got: %v", err)
        }
    })
}

// Test that NewMultiHandler copies the input slice and is insulated from future modification.
export function test_new_multi_handler_copy(mutable t: &testing::T) {
    let mutable buf1 = bytes::Buffer {}
    let h1 = new_text_handler(&buf1, nil)
    let mutable slice: [Handler] = [h1]
    let mutable multi = new_multi_handler(slice...)
    slice[0] = nil
    let err = multi.handle(context::background(), new_record(time::now(), LEVEL_INFO, "test message", 0))
    if err != nil {
        t.common.errorf("Expected nil error, but got: %v", err)
    }
    check_log_output(t, buf1.string(), "time=" + TEXT_TIME_RE + " level=INFO msg=\"test message\"")
}
