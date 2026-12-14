// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package slogtest implements support for testing implementations of log/slog.Handler.

// Translated from go1.27.5 src/testing/slogtest/slogtest.go
module slogtest

import context
import errors
import fmt
import log.slog
import reflect
import runtime
import testing
import time

struct TestCase {
    name: string,
    explanation: string,
    f: (&slog::Logger) -> unit,
    mod: (&slog::Record) -> unit,
    checks: [Check],
}

let cases: [TestCase] = [TestCase {
    name: "built-ins",
    explanation: with_source("this test expects slog.TimeKey, slog.LevelKey and slog.MessageKey"),
    f: function(mutable l: &slog::Logger) {
        l.info("message")
    },
    checks: [has_key(slog::TIME_KEY), has_key(slog::LEVEL_KEY), has_attr(slog::MESSAGE_KEY, "message")],
}, TestCase {
    name: "attrs",
    explanation: with_source("a Handler should output attributes passed to the logging function"),
    f: function(mutable l: &slog::Logger) {
        l.info("message", "k", "v")
    },
    checks: [has_attr("k", "v")],
}, TestCase {
    name: "empty-attr",
    explanation: with_source("a Handler should ignore an empty Attr"),
    f: function(mutable l: &slog::Logger) {
        l.info("msg", "a", "b", "", nil, "c", "d")
    },
    checks: [has_attr("a", "b"), missing_key(""), has_attr("c", "d")],
}, TestCase {
    name: "zero-time",
    explanation: with_source("a Handler should ignore a zero Record.Time"),
    f: function(mutable l: &slog::Logger) {
        l.info("msg", "k", "v")
    },
    mod: function(mutable r: &slog::Record) {
        r.time = time::Time {}
    },
    checks: [missing_key(slog::TIME_KEY)],
}, TestCase {
    name: "WithAttrs",
    explanation: with_source("a Handler should include the attributes from the WithAttrs method"),
    f: function(mutable l: &slog::Logger) {
        l.with("a", "b").info("msg", "k", "v")
    },
    checks: [has_attr("a", "b"), has_attr("k", "v")],
}, TestCase {
    name: "groups",
    explanation: with_source("a Handler should handle Group attributes"),
    f: function(mutable l: &slog::Logger) {
        l.info("msg", "a", "b", slog::group("G", slog::string_val("c", "d")), "e", "f")
    },
    checks: [has_attr("a", "b"), in_group("G", has_attr("c", "d")), has_attr("e", "f")],
}, TestCase {
    name: "empty-group",
    explanation: with_source("a Handler should ignore an empty group"),
    f: function(mutable l: &slog::Logger) {
        l.info("msg", "a", "b", slog::group("G"), "e", "f")
    },
    checks: [has_attr("a", "b"), missing_key("G"), has_attr("e", "f")],
}, TestCase {
    name: "inline-group",
    explanation: with_source("a Handler should inline the Attrs of a group with an empty key"),
    f: function(mutable l: &slog::Logger) {
        l.info("msg", "a", "b", slog::group("", slog::string_val("c", "d")), "e", "f")
    },
    checks: [has_attr("a", "b"), has_attr("c", "d"), has_attr("e", "f")],
}, TestCase {
    name: "WithGroup",
    explanation: with_source("a Handler should handle the WithGroup method"),
    f: function(mutable l: &slog::Logger) {
        l.with_group("G").info("msg", "a", "b")
    },
    checks: [
        has_key(slog::TIME_KEY), has_key(slog::LEVEL_KEY), has_attr(slog::MESSAGE_KEY, "msg"),
        missing_key("a"), in_group("G", has_attr("a", "b"))
    ],
}, TestCase {
    name: "multi-With",
    explanation: with_source("a Handler should handle multiple WithGroup and WithAttr calls"),
    f: function(mutable l: &slog::Logger) {
        l.with("a", "b").with_group("G").with("c", "d").with_group("H").info("msg", "e", "f")
    },
    checks: [
        has_key(slog::TIME_KEY), has_key(slog::LEVEL_KEY), has_attr(slog::MESSAGE_KEY, "msg"),
        has_attr("a", "b"), in_group("G", has_attr("c", "d")),
        in_group("G", in_group("H", has_attr("e", "f")))
    ],
}, TestCase {
    name: "empty-group-record",
    explanation: with_source("a Handler should not output groups if there are no attributes"),
    f: function(mutable l: &slog::Logger) {
        l.with("a", "b").with_group("G").with("c", "d").with_group("H").info("msg")
    },
    checks: [
        has_key(slog::TIME_KEY), has_key(slog::LEVEL_KEY), has_attr(slog::MESSAGE_KEY, "msg"),
        has_attr("a", "b"), in_group("G", has_attr("c", "d")), in_group("G", missing_key("H"))
    ],
}, TestCase {
    name: "nested-empty-group-record",
    explanation: with_source("a Handler should not output nested groups if there are no attributes"),
    f: function(mutable l: &slog::Logger) {
        l.with("a", "b").with_group("G").with("c", "d").with_group("H").with_group("I").info("msg")
    },
    checks: [
        has_key(slog::TIME_KEY), has_key(slog::LEVEL_KEY), has_attr(slog::MESSAGE_KEY, "msg"),
        has_attr("a", "b"), in_group("G", has_attr("c", "d")), in_group("G", missing_key("H")),
        in_group("G", missing_key("I"))
    ],
}, TestCase {
    name: "resolve",
    explanation: with_source("a Handler should call Resolve on attribute values"),
    f: function(mutable l: &slog::Logger) {
        l.info("msg", "k", &Replace { v: "replaced" })
    },
    checks: [has_attr("k", "replaced")],
}, TestCase {
    name: "resolve-groups",
    explanation: with_source("a Handler should call Resolve on attribute values in groups"),
    f: function(mutable l: &slog::Logger) {
        l.info("msg", slog::group("G", slog::string_val("a", "v1"), slog::any_val("b", &Replace { v: "v2" })))
    },
    checks: [in_group("G", has_attr("a", "v1")), in_group("G", has_attr("b", "v2"))],
}, TestCase {
    name: "resolve-WithAttrs",
    explanation: with_source("a Handler should call Resolve on attribute values from WithAttrs"),
    f: function(mutable l: &slog::Logger) {
        l = l.with("k", &Replace { v: "replaced" })
        l.info("msg")
    },
    checks: [has_attr("k", "replaced")],
}, TestCase {
    name: "resolve-WithAttrs-groups",
    explanation: with_source("a Handler should call Resolve on attribute values in groups from WithAttrs"),
    f: function(mutable l: &slog::Logger) {
        l = l.with(slog::group("G", slog::string_val("a", "v1"), slog::any_val("b", &Replace { v: "v2" })))
        l.info("msg")
    },
    checks: [in_group("G", has_attr("a", "v1")), in_group("G", has_attr("b", "v2"))],
}, TestCase {
    name: "empty-PC",
    explanation: with_source("a Handler should not output SourceKey if the PC is zero"),
    f: function(mutable l: &slog::Logger) {
        l.info("message")
    },
    mod: function(mutable r: &slog::Record) {
        r.pc = 0
    },
    checks: [missing_key(slog::SOURCE_KEY)],
}]

// test_handler tests a `slog::Handler`.
// If TestHandler finds any misbehaviors, it returns an error for each,
// combined into a single error with `errors::join`.
// TestHandler installs the given Handler in a `slog::Logger` and
// makes several calls to the Logger's output methods.
// The Handler should be enabled for levels Info and above.
// The results function is invoked after all such calls.
// It should return a slice of map[string]any, one for each call to a Logger output method.
// The keys and values of the map should correspond to the keys and values of the Handler's
// output. Each group in the output should be represented as its own nested map[string]any.
// The standard keys `slog::TIME_KEY`, `slog::LEVEL_KEY` and `slog::MESSAGE_KEY` should be used.
// If the Handler outputs JSON, then calling [encoding/json.Unmarshal] with a `map[string]any`
// will create the right data structure.
// If a Handler intentionally drops an attribute that is checked by a test,
// then the results function should check for its absence and add it to the map it returns.
export function test_handler(h: slog::Handler, results: () -> [{string: any}]) -> Error {
    for c in cases {
        let mutable ht = h
        if c.mod != nil {
            ht = &Wrapper { handler: h, mod: c.mod }
        }
        let l = slog::new(ht)
        c.f(l)
    }
    let mutable errs: [Error] = nil
    let res = results()
    {
        let g = res.length()
        let w = cases.length()
        if g != w {
            return fmt::errorf("got %d results, want %d", g, w)
        }
    }
    for (i, got) in res {
        let c = cases[i]
        for check in c.checks {
            {
                let problem = check(got)
                if problem != "" {
                    errs = errs.appending(fmt::errorf("%s: %s", problem, c.explanation))
                }
            }
        }
    }
    return errors::join(errs...)
}

// run exercises a `slog::Handler` on the same test cases as `test_handler`, but
// runs each case in a subtest. For each test case, it first calls newHandler to
// get an instance of the handler under test, then runs the test case, then
// calls result to get the result. If the test case fails, it calls t.Error.
export function run(mutable t: &testing::T, new_handler: (&testing::T) -> slog::Handler, result: (&testing::T) -> {string: any}) {
    for c in cases {
        t.run(c.name, function(mutable t: &testing::T) {
            let mutable h = new_handler(t)
            if c.mod != nil {
                h = &Wrapper { handler: h, mod: c.mod }
            }
            let l = slog::new(h)
            c.f(l)
            let got = result(t)
            for check in c.checks {
                {
                    let p = check(got)
                    if p != "" {
                        t.errorf("%s: %s", p, c.explanation)
                    }
                }
            }
        })
    }
}

type Check = ({string: any}) -> string

function has_key(key: string) -> Check {
    return function(m: {string: any}) -> string {
        {
            let (_, ok) = m[key]
            if not ok {
                return fmt::sprintf("missing key %q", key)
            }
        }
        return ""
    }
}

function missing_key(key: string) -> Check {
    return function(m: {string: any}) -> string {
        {
            let (_, ok) = m[key]
            if ok {
                return fmt::sprintf("unexpected key %q", key)
            }
        }
        return ""
    }
}

function has_attr(key: string, want_val: any) -> Check {
    return function(m: {string: any}) -> string {
        {
            let s = has_key(key)(m)
            if s != "" {
                return s
            }
        }
        let got_val = m[key]
        if not reflect::deep_equal(got_val, want_val) {
            return fmt::sprintf("%q: got %#v, want %#v", key, got_val, want_val)
        }
        return ""
    }
}

function in_group(name: string, c: Check) -> Check {
    return function(m: {string: any}) -> string {
        let (v, mutable ok) = m[name]
        if not ok {
            return fmt::sprintf("missing group %q", name)
        }
        let mutable g: {string: any} = nil
        (g, ok) = try_as<{string: any}>(v)
        if not ok {
            return fmt::sprintf("value for group %q is not map[string]any", name)
        }
        return c(g)
    }
}

struct Wrapper {
    export handler: slog::Handler,
    mod: (&slog::Record) -> unit,
}

export function (self_recv: Wrapper).enabled(p_0: context::Context, p_1: slog::Level) -> boolean {
    return self_recv.handler.enabled(p_0, p_1)
}

export function (self_recv: Wrapper).with_attrs(attrs: [slog::Attr]) -> slog::Handler {
    return self_recv.handler.with_attrs(attrs)
}

export function (self_recv: Wrapper).with_group(name: string) -> slog::Handler {
    return self_recv.handler.with_group(name)
}

export function (h: &Wrapper).handle(ctx: context::Context, mutable r: slog::Record) -> Error {
    h.mod(&r)
    return h.handler.handle(ctx, r)
}

function with_source(s: string) -> string {
    let (_, file, line, ok) = runtime::caller(1)
    if not ok {
        panic("runtime.Caller failed")
    }
    return fmt::sprintf("%s (%s:%d)", s, file, line)
}

struct Replace {
    v: any,
}

export function (r: &Replace).log_value() -> slog::Value {
    return slog::any_value(r.v)
}

export function (r: &Replace).string() -> string {
    return fmt::sprintf("<replace(%v)>", r.v)
}
