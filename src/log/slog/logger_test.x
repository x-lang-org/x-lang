// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/log/slog/logger_test.x
module slog

import bufio
import bytes
import context
import errors
import fmt
import internal.asan
import internal.msan
import internal.race
import internal.testenv
import io
import log as log_pkg
import log.internal as loginternal
import os
import os.exec
import path.filepath
import regexp
import runtime
import slices
import strings
import sync
import testing
import time as time_pkg

// TEXT_TIME_RE is a regexp to match log timestamps for Text handler.
// This is RFC3339Nano with the fixed 3 digit sub-second precision.
const TEXT_TIME_RE = "\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}\\.\\d{3}(Z|[+-]\\d{2}:\\d{2})"

// JSON_TIME_RE is a regexp to match log timestamps for Text handler.
// This is RFC3339Nano with an arbitrary sub-second precision.
const JSON_TIME_RE = "\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(\\.\\d+)?(Z|[+-]\\d{2}:\\d{2})"

export function test_log_text_handler(mutable t: &testing::T) {
    let ctx = context::background()
    let mutable buf = bytes::Buffer {}
    let mutable l = new(new_text_handler(&buf, nil))
    let check = function(mutable want: string) {
        t.helper()
        if want != "" {
            want = "time=" + TEXT_TIME_RE + " " + want
        }
        check_log_output(t, buf.string(), want)
        buf.reset()
    }
    l.info("msg", "a", 1, "b", 2)
    check("level=INFO msg=msg a=1 b=2")
    l.debug("bg", int_val("a", 1), "b", 2)
    check("")
    l.warn("w", duration("dur", 3 * time_pkg::SECOND))
    check("level=WARN msg=w dur=3s")
    l.error("bad", "a", 1)
    check("level=ERROR msg=bad a=1")
    l.log(ctx, LEVEL_WARN + 1, "w", int_val("a", 1), string_val("b", "two"))
    check("level=WARN\\+1 msg=w a=1 b=two")
    l.log_attrs(ctx, LEVEL_INFO + 1, "a b c", int_val("a", 1), string_val("b", "two"))
    check("level=INFO\\+1 msg=\"a b c\" a=1 b=two")
    l.info("info", "a", ([Attr]) { int_val("i", 1) })
    check("level=INFO msg=info a.i=1")
    l.info("info", "a", group_value(int_val("i", 1)))
    check("level=INFO msg=info a.i=1")
}

export function test_connections(mutable t: &testing::T) {
    let mutable logbuf = bytes::Buffer {}
    let mutable slogbuf = bytes::Buffer {}
    let current_logger = default()
    let current_log_writer = log_pkg::writer()
    let current_log_flags = log_pkg::flags()
    set_default(new(new_default_handler(loginternal::default_output)))
    t.cleanup(function() {
        set_default(current_logger)
        log_pkg::set_output(current_log_writer)
        log_pkg::set_flags(current_log_flags)
    })
    log_pkg::set_output(&logbuf)
    log_pkg::set_flags(log_pkg::LSHORTFILE & ~log_pkg::LSTD_FLAGS)
    info("msg", "a", 1)
    check_log_output(t, logbuf.string(), "logger_test.go:\\d+: INFO msg a=1")
    logbuf.reset()
    info("msg", "p", nil)
    check_log_output(t, logbuf.string(), "logger_test.go:\\d+: INFO msg p=<nil>")
    logbuf.reset()
    let r: &regexp::Regexp = nil
    info("msg", "r", r)
    check_log_output(t, logbuf.string(), "logger_test.go:\\d+: INFO msg r=<nil>")
    logbuf.reset()
    warn("msg", "b", 2)
    check_log_output(t, logbuf.string(), "logger_test.go:\\d+: WARN msg b=2")
    logbuf.reset()
    error_val("msg", "err", io::eof, "c", 3)
    check_log_output(t, logbuf.string(), "logger_test.go:\\d+: ERROR msg err=EOF c=3")
    logbuf.reset()
    debug("msg", "c", 3)
    check_log_output(t, logbuf.string(), "")
    t.run("wrap default handler", function(t: &testing::T) {
        let mutable logger = new(WrappingHandler { h: default().handler() })
        logger.info("msg", "d", 4)
        check_log_output(t, logbuf.string(), "logger_test.go:\\d+: INFO msg d=4")
    })
    set_default(new(new_text_handler(&slogbuf, &HandlerOptions { add_source: true })))
    log_pkg::print("msg2")
    check_log_output(t, slogbuf.string(), "time=" + TEXT_TIME_RE + " level=INFO source=.*logger_test.go:\\d{3}\"? msg=msg2")
    slogbuf.reset()
    set_default(new(new_text_handler(&slogbuf, &HandlerOptions { level: LEVEL_WARN })))
    log_pkg::print("should not appear")
    {
        let got = slogbuf.string()
        if got != "" {
            t.errorf("got %q, want empty", got)
        }
    }
    logbuf.reset()
    slogbuf.reset()
    log_pkg::set_output(&logbuf)
    log_pkg::set_flags(log_pkg::LSHORTFILE & ~log_pkg::LSTD_FLAGS)
    log_pkg::print("msg3")
    check_log_output(t, logbuf.string(), "logger_test.go:\\d+: msg3")
    {
        let got = slogbuf.string()
        if got != "" {
            t.errorf("got %q, want empty", got)
        }
    }
}

struct WrappingHandler {
    h: Handler,
}

export function (h: WrappingHandler).enabled(ctx: context::Context, level: Level) -> boolean {
    return h.h.enabled(ctx, level)
}

export function (h: WrappingHandler).with_group(name: string) -> Handler {
    return h.h.with_group(name)
}

export function (h: WrappingHandler).with_attrs(as: [Attr]) -> Handler {
    return h.h.with_attrs(as)
}

export function (h: WrappingHandler).handle(ctx: context::Context, r: Record) -> Error {
    return h.h.handle(ctx, r)
}

export function test_attrs(mutable t: &testing::T) {
    let check = function(got: [Attr], want: [Attr]...) {
        t.helper()
        if not attrs_equal(got, want) {
            t.errorf("got %v, want %v", got, want)
        }
    }
    let mutable l1 = new(&CaptureHandler {}).with("a", 1)
    let mutable l2 = new(l1.handler()).with("b", 2)
    l2.info("m", "c", 3)
    let h = assert_as<&CaptureHandler>(l2.handler())
    check(h.attrs, int_val("a", 1), int_val("b", 2))
    check(attrs_slice(h.r), int_val("c", 3))
}

export function test_call_depth(mutable t: &testing::T) {
    let ctx = context::background()
    let h = &CaptureHandler {}
    let mutable start_line: integer = 0
    let check = function(count: integer) {
        t.helper()
        const WANT_FUNC = "log/slog.TestCallDepth"
        const WANT_FILE = "logger_test.go"
        let want_line = start_line + count * 2
        let got = h.r.source()
        if got == nil {
            t.fatal("got nil source")
        }
        let got_file = filepath::base(got.file)
        if got.function != WANT_FUNC or got_file != WANT_FILE or got.line != want_line {
            t.errorf("got (%s, %s, %d), want (%s, %s, %d)", got.function, got_file, got.line, WANT_FUNC, WANT_FILE, want_line)
        }
    }
    defer set_default(default())
    let mutable logger = new(h)
    set_default(logger)
    let (f, _) = runtime::callers_frames([caller_pc(2)]).next()
    start_line = f.line + 4
    logger.log(ctx, LEVEL_INFO, "")
    check(0)
    logger.log_attrs(ctx, LEVEL_INFO, "")
    check(1)
    logger.debug("")
    check(2)
    logger.info("")
    check(3)
    logger.warn("")
    check(4)
    logger.error("")
    check(5)
    debug("")
    check(6)
    info("")
    check(7)
    warn("")
    check(8)
    error_val("")
    check(9)
    log(ctx, LEVEL_INFO, "")
    check(10)
    log_attrs(ctx, LEVEL_INFO, "")
    check(11)
}

export function test_call_depth_connection(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping test in short mode")
    }
    testenv::must_have_exec(t)
    let (ep, err) = os::executable()
    if err != nil {
        t.fatalf("Executable failed: %v", err)
    }
    let tests: [struct { name: string, log: () -> unit }] = [struct { name: string, log: () -> unit } { name: "log.Fatal", log: function() {
        log_pkg::fatal("log.Fatal")
    } }, struct { name: string, log: () -> unit } { name: "log.Fatalf", log: function() {
        log_pkg::fatalf("log.Fatalf")
    } }, struct { name: string, log: () -> unit } { name: "log.Fatalln", log: function() {
        log_pkg::fatalln("log.Fatalln")
    } }, struct { name: string, log: () -> unit } { name: "log.Output", log: function() {
        log_pkg::output(1, "log.Output")
    } }, struct { name: string, log: () -> unit } { name: "log.Panic", log: function() {
        log_pkg::panic("log.Panic")
    } }, struct { name: string, log: () -> unit } { name: "log.Panicf", log: function() {
        log_pkg::panicf("log.Panicf")
    } }, struct { name: string, log: () -> unit } { name: "log.Panicln", log: function() {
        log_pkg::panicf("log.Panicln")
    } }, struct { name: string, log: () -> unit } { name: "log.Default.Fatal", log: function() {
        log_pkg::default().fatal("log.Default.Fatal")
    } }, struct { name: string, log: () -> unit } { name: "log.Default.Fatalf", log: function() {
        log_pkg::default().fatalf("log.Default.Fatalf")
    } }, struct { name: string, log: () -> unit } { name: "log.Default.Fatalln", log: function() {
        log_pkg::default().fatalln("log.Default.Fatalln")
    } }, struct { name: string, log: () -> unit } { name: "log.Default.Output", log: function() {
        log_pkg::default().output(1, "log.Default.Output")
    } }, struct { name: string, log: () -> unit } { name: "log.Default.Panic", log: function() {
        log_pkg::default().panic("log.Default.Panic")
    } }, struct { name: string, log: () -> unit } { name: "log.Default.Panicf", log: function() {
        log_pkg::default().panicf("log.Default.Panicf")
    } }, struct { name: string, log: () -> unit } { name: "log.Default.Panicln", log: function() {
        log_pkg::default().panicf("log.Default.Panicln")
    } }]
    let (_, _, mutable line, ok) = runtime::caller(0)
    if not ok {
        t.fatalf("runtime.Caller failed")
    }
    line -= tests.length() + 3
    for (i, tt) in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            // inside spawned test executable
            const ENV_VAR = "SLOGTEST_CALL_DEPTH_CONNECTION"
            if os::getenv(ENV_VAR) == "1" {
                let h = new_text_handler(os::stderr, &HandlerOptions { add_source: true, replace_attr: function(groups: [string], a: Attr) -> Attr {
                    if (a.key == MESSAGE_KEY or a.key == SOURCE_KEY) and groups.length() == 0 {
                        return a
                    }
                    return Attr {}
                } })
                set_default(new(h))
                log_pkg::set_flags(log_pkg::LSHORTFILE)
                tt.log()
                os::exit(1)
            }
            let mutable cmd = testenv::command(t, ep, "-test.run=^" + regexp::quote_meta(t.name()) + "$", "-test.count=1")
            cmd.env = cmd.environ().appending(ENV_VAR + "=1")
            let (out, mutable err) = cmd.combined_output()
            {
                let (_, ok) = errors::as_type<&exec::ExitError>(err)
                if not ok {
                    t.fatalf("expected exec.ExitError: %v", err)
                }
            }
            let (_, first_line, _re_0_2) = bufio::scan_lines(out, true)
            err = _re_0_2
            if err != nil {
                t.fatalf("failed to split line: %v", err)
            }
            let got = first_line as string
            let want = fmt::sprintf("msg=\"logger_test.go:%d: %s\"", line + i, tt.name)
            if got != want {
                t.errorf("output from %s() mismatch:\n\t got: %s\n\twant: %s", tt.name, got, want)
            }
        })
    }
}

export function test_alloc(mutable t: &testing::T) {
    let ctx = context::background()
    let mutable dl = new(DiscardTestHandler {})
    defer set_default(default())
    set_default(dl)
    t.run("Info", function(t: &testing::T) {
        want_allocs(t, 0, function() {
            info("hello")
        })
    })
    t.run("Error", function(t: &testing::T) {
        want_allocs(t, 0, function() {
            error_val("hello")
        })
    })
    t.run("logger.Info", function(t: &testing::T) {
        want_allocs(t, 0, function() {
            dl.info("hello")
        })
    })
    t.run("logger.Log", function(t: &testing::T) {
        want_allocs(t, 0, function() {
            dl.log(ctx, LEVEL_DEBUG, "hello")
        })
    })
    t.run("2 pairs", function(t: &testing::T) {
        let s = "abc"
        let i = 2000
        want_allocs(t, 0, function() {
            dl.info("hello", "n", i, "s", s)
        })
    })
    t.run("2 pairs disabled inline", function(t: &testing::T) {
        let mutable l = new(discard_handler)
        let s = "abc"
        let i = 2000
        want_allocs(t, 0, function() {
            l.log(ctx, LEVEL_INFO, "hello", "n", i, "s", s)
        })
    })
    t.run("2 pairs disabled", function(t: &testing::T) {
        let mutable l = new(discard_handler)
        let s = "abc"
        let i = 2000
        want_allocs(t, 0, function() {
            if l.enabled(ctx, LEVEL_INFO) {
                l.log(ctx, LEVEL_INFO, "hello", "n", i, "s", s)
            }
        })
    })
    t.run("9 kvs", function(t: &testing::T) {
        let s = "abc"
        let i = 2000
        let d = time_pkg::SECOND
        want_allocs(t, 1, function() {
            dl.info("hello", "n", i, "s", s, "d", d, "n", i, "s", s, "d", d, "n", i, "s", s, "d", d)
        })
    })
    t.run("pairs", function(t: &testing::T) {
        want_allocs(t, 0, function() {
            dl.info("", "error", io::eof)
        })
    })
    t.run("attrs1", function(t: &testing::T) {
        want_allocs(t, 0, function() {
            dl.log_attrs(ctx, LEVEL_INFO, "", int_val("a", 1))
        })
        want_allocs(t, 0, function() {
            dl.log_attrs(ctx, LEVEL_INFO, "", any_val("error", io::eof))
        })
    })
    t.run("attrs3", function(t: &testing::T) {
        want_allocs(t, 0, function() {
            dl.log_attrs(ctx, LEVEL_INFO, "hello", int_val("a", 1), string_val("b", "two"), duration("c", time_pkg::SECOND))
        })
    })
    t.run("attrs3 disabled", function(t: &testing::T) {
        let mutable logger = new(discard_handler)
        want_allocs(t, 0, function() {
            logger.log_attrs(ctx, LEVEL_INFO, "hello", int_val("a", 1), string_val("b", "two"), duration("c", time_pkg::SECOND))
        })
    })
    t.run("attrs6", function(t: &testing::T) {
        want_allocs(t, 1, function() {
            dl.log_attrs(ctx, LEVEL_INFO, "hello", int_val("a", 1), string_val("b", "two"), duration("c", time_pkg::SECOND), int_val("d", 1), string_val("e", "two"), duration("f", time_pkg::SECOND))
        })
    })
    t.run("attrs9", function(t: &testing::T) {
        want_allocs(t, 1, function() {
            dl.log_attrs(ctx, LEVEL_INFO, "hello", int_val("a", 1), string_val("b", "two"), duration("c", time_pkg::SECOND), int_val("d", 1), string_val("e", "two"), duration("f", time_pkg::SECOND), int_val("d", 1), string_val("e", "two"), duration("f", time_pkg::SECOND))
        })
    })
}

export function test_set_attrs(mutable t: &testing::T) {
    for test in (([struct { args: [any], want: [Attr] }]) { struct { args: [any], want: [Attr] } { args: nil, want: nil }, struct { args: [any], want: [Attr] } { args: ["a", 1], want: [int_val("a", 1)] }, struct { args: [any], want: [Attr] } { args: ["a", 1, "b", "two"], want: [int_val("a", 1), string_val("b", "two")] }, struct { args: [any], want: [Attr] } { args: ["a"], want: [string_val(BAD_KEY, "a")] }, struct { args: [any], want: [Attr] } { args: ["a", 1, "b"], want: [int_val("a", 1), string_val(BAD_KEY, "b")] }, struct { args: [any], want: [Attr] } { args: ["a", 1, 2, 3], want: [int_val("a", 1), int_val(BAD_KEY, 2), int_val(BAD_KEY, 3)] } }) {
        let mutable r = new_record(time_pkg::Time {}, 0, "", 0)
        r.add(test.args...)
        let got = attrs_slice(r)
        if not attrs_equal(got, test.want) {
            t.errorf("%v:\ngot  %v\nwant %v", test.args, got, test.want)
        }
    }
}

export function test_set_default(mutable t: &testing::T) {
    let (ctx, cancel) = context::with_timeout(context::background(), time_pkg::SECOND)
    defer cancel()
    defer function(w: io::Writer) {
        log_pkg::set_output(w)
    }(log_pkg::writer())
    log_pkg::set_output(io::discard)
    concurrently { function() {
        info("A")
        set_default(default())
        info("B")
        cancel()
    }() }
    ctx.done().receive()
    {
        let err = ctx.err()
        if err != context::canceled {
            t.errorf("wanted canceled, got %v", err)
        }
    }
}

// Test defaultHandler minimum level without calling slog.SetDefault.
export function test_log_logger_level_for_default_handler(mutable t: &testing::T) {
    let current_log_logger_level = log_logger_level.level()
    let current_log_writer = log_pkg::writer()
    let current_log_flags = log_pkg::flags()
    t.cleanup(function() {
        log_logger_level.set(current_log_logger_level)
        log_pkg::set_output(current_log_writer)
        log_pkg::set_flags(current_log_flags)
    })
    let mutable log_buf = bytes::Buffer {}
    log_pkg::set_output(&log_buf)
    log_pkg::set_flags(0)
    for test in (([struct { log_level: Level, log_fn: (string, [any]...) -> unit, want: string }]) { struct { log_level: Level, log_fn: (string, [any]...) -> unit, want: string } { log_level: LEVEL_DEBUG, log_fn: debug, want: "DEBUG a" }, struct { log_level: Level, log_fn: (string, [any]...) -> unit, want: string } { log_level: LEVEL_DEBUG, log_fn: info, want: "INFO a" }, struct { log_level: Level, log_fn: (string, [any]...) -> unit, want: string } { log_level: LEVEL_INFO, log_fn: debug, want: "" }, struct { log_level: Level, log_fn: (string, [any]...) -> unit, want: string } { log_level: LEVEL_INFO, log_fn: info, want: "INFO a" } }) {
        set_log_logger_level(test.log_level)
        test.log_fn("a")
        check_log_output(t, log_buf.string(), test.want)
        log_buf.reset()
    }
}

// Test handlerWriter minimum level by calling slog.SetDefault.
export function test_log_logger_level_for_handler_writer(mutable t: &testing::T) {
    let remove_time = function(_: [string], a: Attr) -> Attr {
        if a.key == TIME_KEY {
            return Attr {}
        }
        return a
    }
    let current_logger = default()
    let current_log_logger_level = log_logger_level.level()
    let current_log_writer = log_pkg::writer()
    let current_flags = log_pkg::flags()
    t.cleanup(function() {
        set_default(current_logger)
        log_logger_level.set(current_log_logger_level)
        log_pkg::set_output(current_log_writer)
        log_pkg::set_flags(current_flags)
    })
    let mutable log_buf = bytes::Buffer {}
    log_pkg::set_output(&log_buf)
    log_pkg::set_flags(0)
    set_log_logger_level(LEVEL_ERROR)
    set_default(new(new_text_handler(&log_buf, &HandlerOptions { replace_attr: remove_time })))
    log_pkg::print("error")
    check_log_output(t, log_buf.string(), "level=ERROR msg=error")
}

export function test_logger_error(t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let remove_time = function(_: [string], a: Attr) -> Attr {
        if a.key == TIME_KEY {
            return Attr {}
        }
        return a
    }
    let mutable l = new(new_text_handler(&buf, &HandlerOptions { replace_attr: remove_time }))
    l.error("msg", "err", io::eof, "a", 1)
    check_log_output(t, buf.string(), "level=ERROR msg=msg err=EOF a=1")
    buf.reset()
    let args: [any] = ["err", io::eof, "a"]
    l.error("msg", args...)
    check_log_output(t, buf.string(), "level=ERROR msg=msg err=EOF !BADKEY=a")
}

export function test_new_log_logger(t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let h = new_text_handler(&buf, nil)
    let mutable ll = new_log_logger(h, LEVEL_WARN)
    ll.print("hello")
    check_log_output(t, buf.string(), "time=" + TEXT_TIME_RE + " level=WARN msg=hello")
}

export function test_logger_no_ops(mutable t: &testing::T) {
    let mutable l = default()
    if l.with() != l {
        t.error("wanted receiver, didn't get it")
    }
    if with_val() != l {
        t.error("wanted receiver, didn't get it")
    }
    if l.with_group("") != l {
        t.error("wanted receiver, didn't get it")
    }
}

export function test_context(mutable t: &testing::T) {
    let mutable h = &CaptureHandler {}
    let l = new(h)
    defer set_default(default())
    set_default(l)
    for test in (([struct { f: (context::Context, string, [any]...) -> unit, want_level: Level }]) { struct { f: (context::Context, string, [any]...) -> unit, want_level: Level } { f: l.debug_context, want_level: LEVEL_DEBUG }, struct { f: (context::Context, string, [any]...) -> unit, want_level: Level } { f: l.info_context, want_level: LEVEL_INFO }, struct { f: (context::Context, string, [any]...) -> unit, want_level: Level } { f: l.warn_context, want_level: LEVEL_WARN }, struct { f: (context::Context, string, [any]...) -> unit, want_level: Level } { f: l.error_context, want_level: LEVEL_ERROR }, struct { f: (context::Context, string, [any]...) -> unit, want_level: Level } { f: debug_context, want_level: LEVEL_DEBUG }, struct { f: (context::Context, string, [any]...) -> unit, want_level: Level } { f: info_context, want_level: LEVEL_INFO }, struct { f: (context::Context, string, [any]...) -> unit, want_level: Level } { f: warn_context, want_level: LEVEL_WARN }, struct { f: (context::Context, string, [any]...) -> unit, want_level: Level } { f: error_context, want_level: LEVEL_ERROR } }) {
        h.clear()
        let ctx = context::with_value(context::background(), "L", test.want_level)
        test.f(ctx, "msg")
        {
            let gv = h.ctx.value("L")
            if gv != test.want_level or h.r.level != test.want_level {
                t.errorf("got context value %v, level %s; want %s for both", gv, h.r.level, test.want_level)
            }
        }
    }
}

function check_log_output(mutable t: &testing::T, mutable got: string, mutable want_regexp: string) {
    t.helper()
    got = clean(got)
    want_regexp = "^" + want_regexp + "$"
    let (matched, err) = regexp::match_string(want_regexp, got)
    if err != nil {
        t.fatal(err)
    }
    if not matched {
        t.errorf("\ngot  %s\nwant %s", got, want_regexp)
    }
}

// clean prepares log output for comparison.
function clean(mutable s: string) -> string {
    if s.length() > 0 and s[s.length() - 1] == '\n' {
        s = s[..<s.length() - 1]
    }
    return strings::replace_all(s, "\n", "~")
}

struct CaptureHandler {
    mu: sync::Mutex,
    ctx: context::Context,
    r: Record,
    attrs: [Attr],
    groups: [string],
}

export function (mutable h: &CaptureHandler).handle(ctx: context::Context, r: Record) -> Error {
    h.mu.lock()
    defer h.mu.unlock()
    h.ctx = ctx
    h.r = r
    return nil
}

export function (&CaptureHandler).enabled(_: context::Context, _: Level) -> boolean {
    return true
}

export function (mutable c: &CaptureHandler).with_attrs(as: [Attr]) -> Handler {
    c.mu.lock()
    defer c.mu.unlock()
    let mutable c2 = CaptureHandler {}
    c2.r = c.r
    c2.groups = c.groups
    c2.attrs = concat(c.attrs, as)
    return &c2
}

export function (mutable c: &CaptureHandler).with_group(name: string) -> Handler {
    c.mu.lock()
    defer c.mu.unlock()
    let mutable c2 = CaptureHandler {}
    c2.r = c.r
    c2.attrs = c.attrs
    c2.groups = slices::clip(c.groups).appending(name)
    return &c2
}

function (mutable c: &CaptureHandler).clear() {
    c.mu.lock()
    defer c.mu.unlock()
    c.ctx = nil
    c.r = Record {}
}

struct DiscardTestHandler {
    attrs: [Attr],
}

export function (d: DiscardTestHandler).enabled(_: context::Context, _: Level) -> boolean {
    return true
}

export function (DiscardTestHandler).handle(_: context::Context, _: Record) -> Error {
    return nil
}

export function (mutable d: DiscardTestHandler).with_attrs(as: [Attr]) -> Handler {
    d.attrs = concat(d.attrs, as)
    return d
}

export function (h: DiscardTestHandler).with_group(name: string) -> Handler {
    return h
}

// concat returns a new slice with the elements of s1 followed
// by those of s2. The slice has no additional capacity.
function concat<T>(s1: [T], s2: [T]) -> [T] {
    let s = ([T])::with_length(s1.length() + s2.length())
    s.copy_from(s1)
    s[s1.length()..].copy_from(s2)
    return s
}

// This is a simple benchmark. See the benchmarks subdirectory for more extensive ones.
export function benchmark_nop_log(mutable b: &testing::B) {
    let ctx = context::background()
    let mutable l = new(&CaptureHandler {})
    b.run("no attrs", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                l.log_attrs(ctx, LEVEL_INFO, "msg")
                i += 1
            }
        }
    })
    b.run("attrs", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                l.log_attrs(ctx, LEVEL_INFO, "msg", int_val("a", 1), string_val("b", "two"), bool_val("c", true))
                i += 1
            }
        }
    })
    b.run("attrs-parallel", function(mutable b: &testing::B) {
        b.report_allocs()
        b.run_parallel(function(mutable pb: &testing::PB) {
            while pb.next() {
                l.log_attrs(ctx, LEVEL_INFO, "msg", int_val("a", 1), string_val("b", "two"), bool_val("c", true))
            }
        })
    })
    b.run("keys-values", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                l.log(ctx, LEVEL_INFO, "msg", "a", 1, "b", "two", "c", true)
                i += 1
            }
        }
    })
    b.run("WithContext", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                l.log_attrs(ctx, LEVEL_INFO, "msg2", int_val("a", 1), string_val("b", "two"), bool_val("c", true))
                i += 1
            }
        }
    })
    b.run("WithContext-parallel", function(mutable b: &testing::B) {
        b.report_allocs()
        b.run_parallel(function(mutable pb: &testing::PB) {
            while pb.next() {
                l.log_attrs(ctx, LEVEL_INFO, "msg", int_val("a", 1), string_val("b", "two"), bool_val("c", true))
            }
        })
    })
}

// caller_pc returns the program counter at the given stack depth.
function caller_pc(depth: integer) -> uintptr {
    let pcs: [uintptr; 1] = ([uintptr; 1])::zero()
    runtime::callers(depth, pcs[..])
    return pcs[0]
}

function want_allocs(mutable t: &testing::T, want: integer, f: () -> unit) {
    if race::ENABLED or asan::ENABLED or msan::ENABLED {
        t.skip("skipping test in race, asan, and msan modes")
    }
    testenv::skip_if_optimization_off(t)
    t.helper()
    let got = testing::allocs_per_run(5, f) as integer
    if got != want {
        t.errorf("got %d allocs, want %d", got, want)
    }
}

// PanicTextAndJsonMarshaler is a type that panics in MarshalText and MarshalJSON.
struct PanicTextAndJsonMarshaler {
    msg: any,
}

export function (p: PanicTextAndJsonMarshaler).marshal_text() -> ([byte], Error) {
    panic(p.msg)
}

export function (p: PanicTextAndJsonMarshaler).marshal_json() -> ([byte], Error) {
    panic(p.msg)
}

export function test_panics(mutable t: &testing::T) {
    let current_logger = default()
    let current_log_writer = log_pkg::writer()
    let current_log_flags = log_pkg::flags()
    t.cleanup(function() {
        set_default(current_logger)
        log_pkg::set_output(current_log_writer)
        log_pkg::set_flags(current_log_flags)
    })
    let mutable log_buf = bytes::Buffer {}
    log_pkg::set_output(&log_buf)
    log_pkg::set_flags(log_pkg::LSHORTFILE & ~log_pkg::LSTD_FLAGS)
    set_default(new(new_default_handler(loginternal::default_output)))
    for pt in (([struct { in: any, out: string }]) { struct { in: any, out: string } { in: nil as &PanicTextAndJsonMarshaler, out: "logger_test.go:\\d+: INFO msg p=<nil>" }, struct { in: any, out: string } { in: PanicTextAndJsonMarshaler { msg: io::err_unexpected_eof }, out: "logger_test.go:\\d+: INFO msg p=\"!PANIC: unexpected EOF\"" }, struct { in: any, out: string } { in: PanicTextAndJsonMarshaler { msg: "panicking" }, out: "logger_test.go:\\d+: INFO msg p=\"!PANIC: panicking\"" }, struct { in: any, out: string } { in: PanicTextAndJsonMarshaler { msg: 42 }, out: "logger_test.go:\\d+: INFO msg p=\"!PANIC: 42\"" } }) {
        info("msg", "p", pt.in)
        check_log_output(t, log_buf.string(), pt.out)
        log_buf.reset()
    }
    set_default(new(new_json_handler(&log_buf, nil)))
    for pt in (([struct { in: any, out: string }]) { struct { in: any, out: string } { in: nil as &PanicTextAndJsonMarshaler, out: "{\"time\":\"" + JSON_TIME_RE + "\",\"level\":\"INFO\",\"msg\":\"msg\",\"p\":null}" }, struct { in: any, out: string } { in: PanicTextAndJsonMarshaler { msg: io::err_unexpected_eof }, out: "{\"time\":\"" + JSON_TIME_RE + "\",\"level\":\"INFO\",\"msg\":\"msg\",\"p\":\"!PANIC: unexpected EOF\"}" }, struct { in: any, out: string } { in: PanicTextAndJsonMarshaler { msg: "panicking" }, out: "{\"time\":\"" + JSON_TIME_RE + "\",\"level\":\"INFO\",\"msg\":\"msg\",\"p\":\"!PANIC: panicking\"}" }, struct { in: any, out: string } { in: PanicTextAndJsonMarshaler { msg: 42 }, out: "{\"time\":\"" + JSON_TIME_RE + "\",\"level\":\"INFO\",\"msg\":\"msg\",\"p\":\"!PANIC: 42\"}" } }) {
        info("msg", "p", pt.in)
        check_log_output(t, log_buf.string(), pt.out)
        log_buf.reset()
    }
}
