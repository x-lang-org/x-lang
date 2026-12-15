// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/log/slog/handler_test.x
module slog

import bytes
import context
import encoding.json
import fmt
import io
import log.slog.internal.buffer
import os
import path.filepath
import slices
import strconv
import strings
import sync
import testing
import time as time_pkg

export function test_default_handle(mutable t: &testing::T) {
    let ctx = context::background()
    let pre_attrs: [Attr] = [int_val("pre", 0)]
    let attrs: [Attr] = [int_val("a", 1), string_val("b", "two")]
    for test in (([struct { name: string, with: (Handler) -> Handler, attrs: [Attr], want: string }]) { struct { name: string, with: (Handler) -> Handler, attrs: [Attr], want: string } { name: "no attrs", want: "INFO message" }, struct { name: string, with: (Handler) -> Handler, attrs: [Attr], want: string } { name: "attrs", attrs: attrs, want: "INFO message a=1 b=two" }, struct { name: string, with: (Handler) -> Handler, attrs: [Attr], want: string } {
        name: "preformatted",
        with: function(h: Handler) -> Handler {
            return h.with_attrs(pre_attrs)
        },
        attrs: attrs,
        want: "INFO message pre=0 a=1 b=two",
    }, struct { name: string, with: (Handler) -> Handler, attrs: [Attr], want: string } { name: "groups", attrs: [int_val("a", 1), group("g", int_val("b", 2), group("h", int_val("c", 3)), int_val("d", 4)), int_val("e", 5)], want: "INFO message a=1 g.b=2 g.h.c=3 g.d=4 e=5" }, struct { name: string, with: (Handler) -> Handler, attrs: [Attr], want: string } {
        name: "group",
        with: function(h: Handler) -> Handler {
            return h.with_attrs(pre_attrs).with_group("s")
        },
        attrs: attrs,
        want: "INFO message pre=0 s.a=1 s.b=two",
    }, struct { name: string, with: (Handler) -> Handler, attrs: [Attr], want: string } {
        name: "preformatted groups",
        with: function(h: Handler) -> Handler {
            return h.with_attrs([int_val("p1", 1)]).with_group("s1").with_attrs([int_val("p2", 2)]).with_group("s2")
        },
        attrs: attrs,
        want: "INFO message p1=1 s1.p2=2 s1.s2.a=1 s1.s2.b=two",
    }, struct { name: string, with: (Handler) -> Handler, attrs: [Attr], want: string } {
        name: "two with-groups",
        with: function(h: Handler) -> Handler {
            return h.with_attrs([int_val("p1", 1)]).with_group("s1").with_group("s2")
        },
        attrs: attrs,
        want: "INFO message p1=1 s1.s2.a=1 s1.s2.b=two",
    } }) {
        t.run(test.name, function(mutable t: &testing::T) {
            let mutable got: string = ""
            let mutable h: Handler = new_default_handler(function(_: uintptr, b: [byte]) -> Error {
                got = b as string
                return nil
            })
            if test.with != nil {
                h = test.with(h)
            }
            let mutable r = new_record(time_pkg::Time {}, LEVEL_INFO, "message", 0)
            r.add_attrs(test.attrs...)
            {
                let err = h.handle(ctx, r)
                if err != nil {
                    t.fatal(err)
                }
            }
            if got != test.want {
                t.errorf("\ngot  %s\nwant %s", got, test.want)
            }
        })
    }
}

export function test_concurrent_writes(mutable t: &testing::T) {
    let ctx = context::background()
    let count = 1000
    for handler_type in (([string]) { "text", "json" }) {
        t.run(handler_type, function(mutable t: &testing::T) {
            let mutable buf = bytes::Buffer {}
            let mutable h: Handler = nil
            when handler_type is {
                "text" => {
                    h = new_text_handler(&buf, nil)
                }
                "json" => {
                    h = new_json_handler(&buf, nil)
                }
                _ => {
                    t.fatalf("unexpected handlerType %q", handler_type)
                }
            }
            let sub1 = h.with_attrs([bool_val("sub1", true)])
            let sub2 = h.with_attrs([bool_val("sub2", true)])
            let mutable wg = sync::WaitGroup {}
            {
                let mutable i = 0
                while i < count {
                    let mutable sub1_record = new_record(time_pkg::Time {}, LEVEL_INFO, "hello from sub1", 0)
                    sub1_record.add_attrs(int_val("i", i))
                    let mutable sub2_record = new_record(time_pkg::Time {}, LEVEL_INFO, "hello from sub2", 0)
                    sub2_record.add_attrs(int_val("i", i))
                    wg.add(1)
                    concurrently { function() {
                        defer wg.done()
                        {
                            let err = sub1.handle(ctx, sub1_record)
                            if err != nil {
                                t.error(err)
                            }
                        }
                        {
                            let err = sub2.handle(ctx, sub2_record)
                            if err != nil {
                                t.error(err)
                            }
                        }
                    }() }
                    i += 1
                }
            }
            wg.wait()
            {
                let mutable i = 1
                while i <= 2 {
                    let want = "hello from sub" + strconv::itoa(i)
                    let n = strings::count(buf.string(), want)
                    if n != count {
                        t.fatalf("want %d occurrences of %q, got %d", count, want, n)
                    }
                    i += 1
                }
            }
        })
    }
}

// Verify the common parts of TextHandler and JSONHandler.
export function test_json_and_text_handlers(mutable t: &testing::T) {
    let remove_all = function(_: [string], a: Attr) -> Attr {
        return Attr {}
    }
    let attrs: [Attr] = [string_val("a", "one"), int_val("b", 2), any_val("", nil)]
    let pre_attrs: [Attr] = [int_val("pre", 3), string_val("x", "y")]
    for test in (([struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string }]) { struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "basic",
        attrs: attrs,
        want_text: "time=2000-01-02T03:04:05.000Z level=INFO msg=message a=one b=2",
        want_json: "{\"time\":\"2000-01-02T03:04:05Z\",\"level\":\"INFO\",\"msg\":\"message\",\"a\":\"one\",\"b\":2}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "empty key",
        attrs: slices::clip(attrs).appending(any_val("", "v")),
        want_text: "time=2000-01-02T03:04:05.000Z level=INFO msg=message a=one b=2 \"\"=v",
        want_json: "{\"time\":\"2000-01-02T03:04:05Z\",\"level\":\"INFO\",\"msg\":\"message\",\"a\":\"one\",\"b\":2,\"\":\"v\"}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "cap keys",
        replace: upper_case_key,
        attrs: attrs,
        want_text: "TIME=2000-01-02T03:04:05.000Z LEVEL=INFO MSG=message A=one B=2",
        want_json: "{\"TIME\":\"2000-01-02T03:04:05Z\",\"LEVEL\":\"INFO\",\"MSG\":\"message\",\"A\":\"one\",\"B\":2}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "remove all",
        replace: remove_all,
        attrs: attrs,
        want_text: "",
        want_json: "{}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "preformatted",
        with: function(h: Handler) -> Handler {
            return h.with_attrs(pre_attrs)
        },
        pre_attrs: pre_attrs,
        attrs: attrs,
        want_text: "time=2000-01-02T03:04:05.000Z level=INFO msg=message pre=3 x=y a=one b=2",
        want_json: "{\"time\":\"2000-01-02T03:04:05Z\",\"level\":\"INFO\",\"msg\":\"message\",\"pre\":3,\"x\":\"y\",\"a\":\"one\",\"b\":2}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "preformatted cap keys",
        replace: upper_case_key,
        with: function(h: Handler) -> Handler {
            return h.with_attrs(pre_attrs)
        },
        pre_attrs: pre_attrs,
        attrs: attrs,
        want_text: "TIME=2000-01-02T03:04:05.000Z LEVEL=INFO MSG=message PRE=3 X=y A=one B=2",
        want_json: "{\"TIME\":\"2000-01-02T03:04:05Z\",\"LEVEL\":\"INFO\",\"MSG\":\"message\",\"PRE\":3,\"X\":\"y\",\"A\":\"one\",\"B\":2}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "preformatted remove all",
        replace: remove_all,
        with: function(h: Handler) -> Handler {
            return h.with_attrs(pre_attrs)
        },
        pre_attrs: pre_attrs,
        attrs: attrs,
        want_text: "",
        want_json: "{}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "remove built-in",
        replace: remove_keys(TIME_KEY, LEVEL_KEY, MESSAGE_KEY),
        attrs: attrs,
        want_text: "a=one b=2",
        want_json: "{\"a\":\"one\",\"b\":2}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "preformatted remove built-in",
        replace: remove_keys(TIME_KEY, LEVEL_KEY, MESSAGE_KEY),
        with: function(h: Handler) -> Handler {
            return h.with_attrs(pre_attrs)
        },
        attrs: attrs,
        want_text: "pre=3 x=y a=one b=2",
        want_json: "{\"pre\":3,\"x\":\"y\",\"a\":\"one\",\"b\":2}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "groups",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        attrs: [int_val("a", 1), group("g", int_val("b", 2), group("h", int_val("c", 3)), int_val("d", 4)), int_val("e", 5)],
        want_text: "msg=message a=1 g.b=2 g.h.c=3 g.d=4 e=5",
        want_json: "{\"msg\":\"message\",\"a\":1,\"g\":{\"b\":2,\"h\":{\"c\":3},\"d\":4},\"e\":5}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "empty group",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        attrs: [group("g"), group("h", int_val("a", 1))],
        want_text: "msg=message h.a=1",
        want_json: "{\"msg\":\"message\",\"h\":{\"a\":1}}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "nested empty group",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        attrs: [group("g", group("h", group("i"), group("j")))],
        want_text: "msg=message",
        want_json: "{\"msg\":\"message\"}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "nested non-empty group",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        attrs: [group("g", group("h", group("i"), group("j", int_val("a", 1))))],
        want_text: "msg=message g.h.j.a=1",
        want_json: "{\"msg\":\"message\",\"g\":{\"h\":{\"j\":{\"a\":1}}}}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "escapes",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        attrs: [string_val("a b", "x\t\n\000y"), group(" b.c=\"\\x2E\t", string_val("d=e", "f.g\""), int_val("m.d", 1))],
        want_text: "msg=message \"a b\"=\"x\\t\\n\\x00y\" \" b.c=\\\"\\\\x2E\\t.d=e\"=\"f.g\\\"\" \" b.c=\\\"\\\\x2E\\t.m.d\"=1",
        want_json: "{\"msg\":\"message\",\"a b\":\"x\\t\\n\\u0000y\",\" b.c=\\\"\\\\x2E\\t\":{\"d=e\":\"f.g\\\"\",\"m.d\":1}}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "LogValuer",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        attrs: [int_val("a", 1), any_val("name", LogValueName { first: "Ren", last: "Hoek" }), int_val("b", 2)],
        want_text: "msg=message a=1 name.first=Ren name.last=Hoek b=2",
        want_json: "{\"msg\":\"message\",\"a\":1,\"name\":{\"first\":\"Ren\",\"last\":\"Hoek\"},\"b\":2}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "resolve",
        attrs: [any_val("", &Replace { v: Value {} }), any_val("name", LogValueName { first: "Ren", last: "Hoek" })],
        want_text: "time=2000-01-02T03:04:05.000Z level=INFO msg=message name.first=Ren name.last=Hoek",
        want_json: "{\"time\":\"2000-01-02T03:04:05Z\",\"level\":\"INFO\",\"msg\":\"message\",\"name\":{\"first\":\"Ren\",\"last\":\"Hoek\"}}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "with-group",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        with: function(h: Handler) -> Handler {
            return h.with_attrs(pre_attrs).with_group("s")
        },
        attrs: attrs,
        want_text: "msg=message pre=3 x=y s.a=one s.b=2",
        want_json: "{\"msg\":\"message\",\"pre\":3,\"x\":\"y\",\"s\":{\"a\":\"one\",\"b\":2}}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "preformatted with-groups",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        with: function(h: Handler) -> Handler {
            return h.with_attrs([int_val("p1", 1)]).with_group("s1").with_attrs([int_val("p2", 2)]).with_group("s2").with_attrs([int_val("p3", 3)])
        },
        attrs: attrs,
        want_text: "msg=message p1=1 s1.p2=2 s1.s2.p3=3 s1.s2.a=one s1.s2.b=2",
        want_json: "{\"msg\":\"message\",\"p1\":1,\"s1\":{\"p2\":2,\"s2\":{\"p3\":3,\"a\":\"one\",\"b\":2}}}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "two with-groups",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        with: function(h: Handler) -> Handler {
            return h.with_attrs([int_val("p1", 1)]).with_group("s1").with_group("s2")
        },
        attrs: attrs,
        want_text: "msg=message p1=1 s1.s2.a=one s1.s2.b=2",
        want_json: "{\"msg\":\"message\",\"p1\":1,\"s1\":{\"s2\":{\"a\":\"one\",\"b\":2}}}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "empty with-groups",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        with: function(h: Handler) -> Handler {
            return h.with_group("x").with_group("y")
        },
        want_text: "msg=message",
        want_json: "{\"msg\":\"message\"}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "empty with-groups, no non-empty attrs",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        with: function(h: Handler) -> Handler {
            return h.with_group("x").with_attrs([group("g")]).with_group("y")
        },
        want_text: "msg=message",
        want_json: "{\"msg\":\"message\"}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "one empty with-group",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        with: function(h: Handler) -> Handler {
            return h.with_group("x").with_attrs([int_val("a", 1)]).with_group("y")
        },
        attrs: [group("g", group("h"))],
        want_text: "msg=message x.a=1",
        want_json: "{\"msg\":\"message\",\"x\":{\"a\":1}}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "GroupValue as Attr value",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        attrs: [Attr { key: "v", value: any_value(int_value(3)) }],
        want_text: "msg=message v=3",
        want_json: "{\"msg\":\"message\",\"v\":3}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "byte slice",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        attrs: [any_val("bs", ([byte]) { 1, 2, 3, 4 })],
        want_text: "msg=message bs=\"\\x01\\x02\\x03\\x04\"",
        want_json: "{\"msg\":\"message\",\"bs\":\"AQIDBA==\"}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "json.RawMessage",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        attrs: [any_val("bs", "1234" as [byte] as json::RawMessage)],
        want_text: "msg=message bs=\"1234\"",
        want_json: "{\"msg\":\"message\",\"bs\":1234}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "inline group",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        attrs: [int_val("a", 1), group("", int_val("b", 2), int_val("c", 3)), int_val("d", 4)],
        want_text: "msg=message a=1 b=2 c=3 d=4",
        want_json: "{\"msg\":\"message\",\"a\":1,\"b\":2,\"c\":3,\"d\":4}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "Source",
        replace: function(gs: [string], a: Attr) -> Attr {
            if a.key == SOURCE_KEY {
                let mutable s = assert_as<&Source>(a.value.any())
                s.file = filepath::base(s.file)
                return any_val(a.key, s)
            }
            return remove_keys(TIME_KEY, LEVEL_KEY)(gs, a)
        },
        add_source: true,
        want_text: "source=handler_test.x:$LINE msg=message",
        want_json: "{\"source\":{\"function\":\"log/slog.test_json_and_text_handlers\",\"file\":\"handler_test.x\",\"line\":$LINE},\"msg\":\"message\"}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "replace built-in with group",
        replace: function(_: [string], a: Attr) -> Attr {
            if a.key == TIME_KEY {
                return group(TIME_KEY, "mins", 3, "secs", 2)
            }
            if a.key == LEVEL_KEY {
                return Attr {}
            }
            return a
        },
        want_text: "time.mins=3 time.secs=2 msg=message",
        want_json: "{\"time\":{\"mins\":3,\"secs\":2},\"msg\":\"message\"}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "replace empty",
        replace: function(_: [string], _: Attr) -> Attr {
            return Attr {}
        },
        attrs: [group("g", int_val("a", 1))],
        want_text: "",
        want_json: "{}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "replace empty 1",
        with: function(h: Handler) -> Handler {
            return h.with_group("g").with_attrs([int_val("a", 1)])
        },
        replace: function(_: [string], _: Attr) -> Attr {
            return Attr {}
        },
        attrs: [group("h", int_val("b", 2))],
        want_text: "",
        want_json: "{}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "replace empty 2",
        with: function(h: Handler) -> Handler {
            return h.with_group("g").with_attrs([int_val("a", 1)]).with_group("h").with_attrs([int_val("b", 2)])
        },
        replace: function(_: [string], _: Attr) -> Attr {
            return Attr {}
        },
        attrs: [group("i", int_val("c", 3))],
        want_text: "",
        want_json: "{}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "replace empty 3",
        with: function(h: Handler) -> Handler {
            return h.with_group("g")
        },
        replace: function(_: [string], _: Attr) -> Attr {
            return Attr {}
        },
        attrs: [int_val("a", 1)],
        want_text: "",
        want_json: "{}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "replace empty inline",
        with: function(h: Handler) -> Handler {
            return h.with_group("g").with_attrs([int_val("a", 1)]).with_group("h").with_attrs([int_val("b", 2)])
        },
        replace: function(_: [string], _: Attr) -> Attr {
            return Attr {}
        },
        attrs: [group("", int_val("c", 3))],
        want_text: "",
        want_json: "{}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "replace partial empty attrs 1",
        with: function(h: Handler) -> Handler {
            return h.with_group("g").with_attrs([int_val("a", 1)]).with_group("h").with_attrs([int_val("b", 2)])
        },
        replace: function(groups: [string], attr: Attr) -> Attr {
            return remove_keys(TIME_KEY, LEVEL_KEY, MESSAGE_KEY, "a")(groups, attr)
        },
        attrs: [group("i", int_val("c", 3))],
        want_text: "g.h.b=2 g.h.i.c=3",
        want_json: "{\"g\":{\"h\":{\"b\":2,\"i\":{\"c\":3}}}}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "replace partial empty attrs 2",
        with: function(h: Handler) -> Handler {
            return h.with_group("g").with_attrs([int_val("a", 1)]).with_attrs([int_val("n", 4)]).with_group("h").with_attrs([int_val("b", 2)])
        },
        replace: function(groups: [string], attr: Attr) -> Attr {
            return remove_keys(TIME_KEY, LEVEL_KEY, MESSAGE_KEY, "a", "b")(groups, attr)
        },
        attrs: [group("i", int_val("c", 3))],
        want_text: "g.n=4 g.h.i.c=3",
        want_json: "{\"g\":{\"n\":4,\"h\":{\"i\":{\"c\":3}}}}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "replace partial empty attrs 3",
        with: function(h: Handler) -> Handler {
            return h.with_group("g").with_attrs([int_val("x", 0)]).with_attrs([int_val("a", 1)]).with_attrs([int_val("n", 4)]).with_group("h").with_attrs([int_val("b", 2)])
        },
        replace: function(groups: [string], attr: Attr) -> Attr {
            return remove_keys(TIME_KEY, LEVEL_KEY, MESSAGE_KEY, "a", "c")(groups, attr)
        },
        attrs: [group("i", int_val("c", 3))],
        want_text: "g.x=0 g.n=4 g.h.b=2",
        want_json: "{\"g\":{\"x\":0,\"n\":4,\"h\":{\"b\":2}}}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "replace resolved group",
        replace: function(groups: [string], a: Attr) -> Attr {
            if a.value.kind() == KIND_GROUP {
                return Attr { key: "bad", value: int_value(1) }
            }
            return remove_keys(TIME_KEY, LEVEL_KEY, MESSAGE_KEY)(groups, a)
        },
        attrs: [any_val("name", LogValueName { first: "Perry", last: "Platypus" })],
        want_text: "name.first=Perry name.last=Platypus",
        want_json: "{\"name\":{\"first\":\"Perry\",\"last\":\"Platypus\"}}",
    }, struct { name: string, replace: ([string], Attr) -> Attr, add_source: boolean, with: (Handler) -> Handler, pre_attrs: [Attr], attrs: [Attr], want_text: string, want_json: string } {
        name: "group and key (or both) needs quoting",
        replace: remove_keys(TIME_KEY, LEVEL_KEY),
        attrs: [group("prefix", string_val(" needs quoting ", "v"), string_val("NotNeedsQuoting", "v")), group("prefix needs quoting", string_val(" needs quoting ", "v"), string_val("NotNeedsQuoting", "v"))],
        want_text: "msg=message \"prefix. needs quoting \"=v prefix.NotNeedsQuoting=v \"prefix needs quoting. needs quoting \"=v \"prefix needs quoting.NotNeedsQuoting\"=v",
        want_json: "{\"msg\":\"message\",\"prefix\":{\" needs quoting \":\"v\",\"NotNeedsQuoting\":\"v\"},\"prefix needs quoting\":{\" needs quoting \":\"v\",\"NotNeedsQuoting\":\"v\"}}",
    } }) {
        let mutable r = new_record(test_time, LEVEL_INFO, "message", caller_pc(2))
        let source = r.source()
        if source == nil {
            t.fatal("source is nil")
        }
        let line = strconv::itoa(source.line)
        r.add_attrs(test.attrs...)
        let mutable buf = bytes::Buffer {}
        let mutable opts = HandlerOptions { replace_attr: test.replace, add_source: test.add_source }
        t.run(test.name, function(mutable t: &testing::T) {
            for handler in (([struct { name: string, h: Handler, want: string }]) { struct { name: string, h: Handler, want: string } { name: "text", h: new_text_handler(&buf, &opts), want: test.want_text }, struct { name: string, h: Handler, want: string } { name: "json", h: new_json_handler(&buf, &opts), want: test.want_json } }) {
                t.run(handler.name, function(mutable t: &testing::T) {
                    let mutable h = handler.h
                    if test.with != nil {
                        h = test.with(h)
                    }
                    buf.reset()
                    {
                        let err = h.handle(nil, r)
                        if err != nil {
                            t.fatal(err)
                        }
                    }
                    let want = strings::replace_all(handler.want, "$LINE", line)
                    let got = strings::trim_suffix(buf.string(), "\n")
                    if got != want {
                        t.errorf("\ngot  %s\nwant %s\n", got, want)
                    }
                })
            }
        })
    }
}

// remove_keys returns a function suitable for HandlerOptions.ReplaceAttr
// that removes all Attrs with the given keys.
function remove_keys(keys: [string]...) -> ([string], Attr) -> Attr {
    return function(_: [string], a: Attr) -> Attr {
        for k in keys {
            if a.key == k {
                return Attr {}
            }
        }
        return a
    }
}

function upper_case_key(_: [string], mutable a: Attr) -> Attr {
    a.key = strings::to_upper(a.key)
    return a
}

struct LogValueName {
    first: string,
    last: string,
}

export function (n: LogValueName).log_value() -> Value {
    return group_value(string_val("first", n.first), string_val("last", n.last))
}

export function test_handler_enabled(mutable t: &testing::T) {
    let level_var = function(l: Level) -> &LevelVar {
        let mutable al = LevelVar {}
        al.set(l)
        return &al
    }
    for test in (([struct { leveler: Leveler, want: boolean }]) { struct { leveler: Leveler, want: boolean } { leveler: nil, want: true }, struct { leveler: Leveler, want: boolean } { leveler: LEVEL_WARN, want: false }, struct { leveler: Leveler, want: boolean } { leveler: &LevelVar {}, want: true }, struct { leveler: Leveler, want: boolean } { leveler: level_var(LEVEL_WARN), want: false }, struct { leveler: Leveler, want: boolean } { leveler: LEVEL_DEBUG, want: true }, struct { leveler: Leveler, want: boolean } { leveler: level_var(LEVEL_DEBUG), want: true } }) {
        let mutable h = &CommonHandler { opts: HandlerOptions { level: test.leveler } }
        let got = h.enabled(LEVEL_INFO)
        if got != test.want {
            t.errorf("%v: got %t, want %t", test.leveler, got, test.want)
        }
    }
}

export function test_json_and_text_handlers_with_unavailable_source(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let opts = &HandlerOptions { replace_attr: remove_keys(LEVEL_KEY), add_source: true }
    for test in (([struct { name: string, h: Handler, want: string }]) { struct { name: string, h: Handler, want: string } { name: "text", h: new_text_handler(&buf, opts), want: "msg=message" }, struct { name: string, h: Handler, want: string } { name: "json", h: new_json_handler(&buf, opts), want: "{\"msg\":\"message\"}" } }) {
        t.run(test.name, function(mutable t: &testing::T) {
            buf.reset()
            let r = new_record(time_pkg::Time {}, LEVEL_INFO, "message", 0)
            let err = test.h.handle(t.context(), r)
            if err != nil {
                t.fatal(err)
            }
            let want = strings::trim_space(test.want)
            let got = strings::trim_space(buf.string())
            if got != want {
                t.errorf("\ngot  %s\nwant %s", got, want)
            }
        })
    }
}

export function test_second_with(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let h = new_text_handler(&buf, &HandlerOptions { replace_attr: remove_keys(TIME_KEY) })
    let mutable logger = new(h).with(string_val("app", "playground"), string_val("role", "tester"), int_val("data_version", 2))
    let mutable app_logger = logger.with("type", "log")
    _ = logger.with("type", "metric")
    app_logger.info("foo")
    let got = strings::trim_space(buf.string())
    let want = "level=INFO msg=foo app=playground role=tester data_version=2 type=log"
    if got != want {
        t.errorf("\ngot  %s\nwant %s", got, want)
    }
}

export function test_replace_attr_groups(mutable t: &testing::T) {
    // Verify that ReplaceAttr is called with the correct groups.
    struct Ga {
        groups: string,
        key: string,
        val: string,
    }
    let mutable got: [Ga] = nil
    let h = new_text_handler(io::discard, &HandlerOptions { replace_attr: function(gs: [string], a: Attr) -> Attr {
        let mutable v = a.value.string()
        if a.key == TIME_KEY {
            v = "<now>"
        }
        got = got.appending(Ga { groups: strings::join(gs, ","), key: a.key, val: v })
        return a
    } })
    new(h).with(int_val("a", 1)).with_group("g1").with(int_val("b", 2)).with_group("g2").with(int_val("c", 3), group("g3", int_val("d", 4)), int_val("e", 5)).info("m", int_val("f", 6), group("g4", int_val("h", 7)), int_val("i", 8))
    let want: [Ga] = [
        Ga { groups: "", key: "a", val: "1" }, Ga { groups: "g1", key: "b", val: "2" },
        Ga { groups: "g1,g2", key: "c", val: "3" }, Ga { groups: "g1,g2,g3", key: "d", val: "4" },
        Ga { groups: "g1,g2", key: "e", val: "5" }, Ga { groups: "", key: "time", val: "<now>" },
        Ga { groups: "", key: "level", val: "INFO" }, Ga { groups: "", key: "msg", val: "m" },
        Ga { groups: "g1,g2", key: "f", val: "6" }, Ga { groups: "g1,g2,g4", key: "h", val: "7" },
        Ga { groups: "g1,g2", key: "i", val: "8" }
    ]
    if not slices::equal(got, want) {
        t.errorf("\ngot  %v\nwant %v", got, want)
    }
}

const RFC3339_MILLIS = "2006-01-02T15:04:05.000Z07:00"

export function test_write_time_rfc3339(mutable t: &testing::T) {
    for tm in (([time_pkg::Time]) { time_pkg::date(2000, 1, 2, 3, 4, 5, 0, time_pkg::utc), time_pkg::date(2000, 1, 2, 3, 4, 5, 400, time_pkg::local), time_pkg::date(2000, 11, 12, 3, 4, 500, 5e7, time_pkg::utc) }) {
        let got = append_rfc3339_millis(nil, tm) as string
        let want = tm.format(RFC3339_MILLIS)
        if got != want {
            t.errorf("got %s, want %s", got, want)
        }
    }
}

export function benchmark_write_time(mutable b: &testing::B) {
    let tm = time_pkg::date(2022, 3, 4, 5, 6, 7, 823456789, time_pkg::local)
    let mutable buf: [byte] = nil
    while b.loop() {
        buf = append_rfc3339_millis(buf[..<0], tm)
    }
}

export function test_discard_handler(mutable t: &testing::T) {
    let ctx = context::background()
    let stdout = os::stdout
    let stderr = os::stderr
    (os::stdout, os::stderr) = (nil, nil)
    t.cleanup(function() {
        (os::stdout, os::stderr) = (stdout, stderr)
    })
    let mutable l = new(discard_handler)
    l.info("msg", "a", 1, "b", 2)
    l.debug("bg", int_val("a", 1), "b", 2)
    l.warn("w", duration("dur", 3 * time_pkg::SECOND))
    l.error("bad", "a", 1)
    l.log(ctx, LEVEL_WARN + 1, "w", int_val("a", 1), string_val("b", "two"))
    l.log_attrs(ctx, LEVEL_INFO + 1, "a b c", int_val("a", 1), string_val("b", "two"))
    l.info("info", "a", ([Attr]) { int_val("i", 1) })
    l.info("info", "a", group_value(int_val("i", 1)))
}

export function benchmark_append_key(mutable b: &testing::B) {
    for size in (([integer]) { 5, 10, 30, 50, 100 }) {
        for quoting in (([string]) { "no_quoting", "pre_quoting", "key_quoting", "both_quoting" }) {
            b.run(fmt::sprintf("%s_prefix_size_%d", quoting, size), function(mutable b: &testing::B) {
                let mutable hs = new_json_handler(io::discard, nil).common_handler.new_handle_state(buffer::new(), false, "")
                let mutable prefix = bytes::repeat("x" as [byte], size)
                let mutable key = "key"
                if quoting == "pre_quoting" or quoting == "both_quoting" {
                    prefix[0] = '"'
                }
                if quoting == "key_quoting" or quoting == "both_quoting" {
                    key = "ke\""
                }
                hs.prefix = (&prefix) as &buffer::Buffer
                while b.loop() {
                    hs.append_key(key)
                    hs.buf.reset()
                }
            })
        }
    }
}
