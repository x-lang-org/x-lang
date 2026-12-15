// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/ast/directive_test.x
module ast

import go.token
import reflect
import strings
import testing

export function test_parse_directive_matches_is_directive(mutable t: &testing::T) {
    for tt in is_directive_tests {
        let mutable want = tt.ok
        if strings::has_prefix(tt.in, "extern ") or strings::has_prefix(tt.in, "export ") {
            want = false
        }
        {
            let (_, ok) = parse_directive(0, "//" + tt.in)
            if ok != want {
                t.errorf("ParseDirective(0, %q) = %v, want %v", "// " + tt.in, ok, want)
            }
        }
    }
}

export function test_parse_directive(mutable t: &testing::T) {
    for test in (([struct { name: string, in: string, pos: token::Pos, want: Directive, want_ok: boolean }]) { struct { name: string, in: string, pos: token::Pos, want: Directive, want_ok: boolean } {
        name: "valid",
        in: "//go:generate stringer -type Op -trimprefix Op",
        pos: 10,
        want: Directive {
            tool: "go",
            name: "generate",
            args: "stringer -type Op -trimprefix Op",
            slash: 10,
            args_pos: (10 + "//go:generate ".length()) as token::Pos,
        },
        want_ok: true,
    }, struct { name: string, in: string, pos: token::Pos, want: Directive, want_ok: boolean } {
        name: "no args",
        in: "//go:build ignore",
        pos: 20,
        want: Directive {
            tool: "go",
            name: "build",
            args: "ignore",
            slash: 20,
            args_pos: (20 + "//go:build ".length()) as token::Pos,
        },
        want_ok: true,
    }, struct { name: string, in: string, pos: token::Pos, want: Directive, want_ok: boolean } {
        name: "not a directive",
        in: "// not a directive",
        pos: 30,
        want_ok: false,
    }, struct { name: string, in: string, pos: token::Pos, want: Directive, want_ok: boolean } {
        name: "not a comment",
        in: "go:generate",
        pos: 40,
        want_ok: false,
    }, struct { name: string, in: string, pos: token::Pos, want: Directive, want_ok: boolean } {
        name: "empty",
        in: "",
        pos: 50,
        want_ok: false,
    }, struct { name: string, in: string, pos: token::Pos, want: Directive, want_ok: boolean } {
        name: "just slashes",
        in: "//",
        pos: 60,
        want_ok: false,
    }, struct { name: string, in: string, pos: token::Pos, want: Directive, want_ok: boolean } {
        name: "no name",
        in: "//go:",
        pos: 70,
        want_ok: false,
    }, struct { name: string, in: string, pos: token::Pos, want: Directive, want_ok: boolean } {
        name: "no tool",
        in: "//:generate",
        pos: 80,
        want_ok: false,
    }, struct { name: string, in: string, pos: token::Pos, want: Directive, want_ok: boolean } {
        name: "multiple spaces",
        in: "//go:build  foo bar",
        pos: 90,
        want: Directive {
            tool: "go",
            name: "build",
            args: "foo bar",
            slash: 90,
            args_pos: (90 + "//go:build  ".length()) as token::Pos,
        },
        want_ok: true,
    }, struct { name: string, in: string, pos: token::Pos, want: Directive, want_ok: boolean } {
        name: "trailing space",
        in: "//go:build foo ",
        pos: 100,
        want: Directive { tool: "go", name: "build", args: "foo", slash: 100, args_pos: (100 + "//go:build ".length()) as token::Pos },
        want_ok: true,
    } }) {
        t.run(test.name, function(mutable t: &testing::T) {
            let (got, got_ok) = parse_directive(test.pos, test.in)
            if got_ok != test.want_ok {
                t.fatalf("ParseDirective(%q) ok = %v, want %v", test.in, got_ok, test.want_ok)
            }
            if not reflect::deep_equal(got, test.want) {
                t.errorf("ParseDirective(%q) = %+v, want %+v", test.in, got, test.want)
            }
        })
    }
}

export function test_parse_args(mutable t: &testing::T) {
    for test in (([struct { name: string, in: Directive, want: [DirectiveArg], want_err: boolean }]) { struct { name: string, in: Directive, want: [DirectiveArg], want_err: boolean } { name: "simple", in: Directive { tool: "go", name: "generate", args: "stringer -type Op", args_pos: 10 }, want: [DirectiveArg { arg: "stringer", pos: 10 }, DirectiveArg { arg: "-type", pos: (10 + "stringer ".length()) as token::Pos }, DirectiveArg { arg: "Op", pos: (10 + "stringer -type ".length()) as token::Pos }] }, struct { name: string, in: Directive, want: [DirectiveArg], want_err: boolean } { name: "quoted", in: Directive { tool: "go", name: "generate", args: "\"foo bar\" baz", args_pos: 10 }, want: [DirectiveArg { arg: "foo bar", pos: 10 }, DirectiveArg { arg: "baz", pos: (10 + "\"foo bar\" ".length()) as token::Pos }] }, struct { name: string, in: Directive, want: [DirectiveArg], want_err: boolean } { name: "raw quoted", in: Directive { tool: "go", name: "generate", args: "`foo bar` baz", args_pos: 10 }, want: [DirectiveArg { arg: "foo bar", pos: 10 }, DirectiveArg { arg: "baz", pos: (10 + "`foo bar` ".length()) as token::Pos }] }, struct { name: string, in: Directive, want: [DirectiveArg], want_err: boolean } { name: "escapes", in: Directive { tool: "go", name: "generate", args: "\"foo\\U0001F60Abar\" `a\\tb`", args_pos: 10 }, want: [DirectiveArg { arg: "foo😊bar", pos: 10 }, DirectiveArg { arg: "a\\tb", pos: (10 + "\"foo\\U0001F60Abar\" ".length()) as token::Pos }] }, struct { name: string, in: Directive, want: [DirectiveArg], want_err: boolean } { name: "empty args", in: Directive { tool: "go", name: "build", args: "", args_pos: 10 }, want: ([DirectiveArg])::with_length(0) }, struct { name: string, in: Directive, want: [DirectiveArg], want_err: boolean } { name: "spaces", in: Directive { tool: "go", name: "build", args: "  foo   bar  ", args_pos: 10 }, want: [DirectiveArg { arg: "foo", pos: (10 + "  ".length()) as token::Pos }, DirectiveArg { arg: "bar", pos: (10 + "  foo   ".length()) as token::Pos }] }, struct { name: string, in: Directive, want: [DirectiveArg], want_err: boolean } { name: "unterminated quote", in: Directive { tool: "go", name: "generate", args: "`foo" }, want_err: true }, struct { name: string, in: Directive, want: [DirectiveArg], want_err: boolean } { name: "no space after quote", in: Directive { tool: "go", name: "generate", args: "\"foo\"bar" }, want_err: true } }) {
        t.run(test.name, function(mutable t: &testing::T) {
            let (got, err) = test.in.parse_args()
            if err != nil and not test.want_err {
                t.errorf("got ParseArgs(%+v) = error %s; want %+v", test.in, err, test.want)
            } else if err == nil and test.want_err {
                t.errorf("got ParseArgs(%+v) = %+v; want error", test.in, got)
            } else if err == nil and not reflect::deep_equal(got, test.want) {
                t.errorf("got ParseArgs(%+v) = %+v; want %+v", test.in, got, test.want)
            }
        })
    }
}
