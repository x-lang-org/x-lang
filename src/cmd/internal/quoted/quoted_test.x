// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/quoted/quoted_test.go
module quoted

import reflect
import strings
import testing

export function test_split(mutable t: &testing::T) {
    for test in [
        struct { name: string, value: string, want: [string], want_err: string } { name: "empty", value: "", want: nil },
        struct { name: string, value: string, want: [string], want_err: string } { name: "space", value: " ", want: nil },
        struct { name: string, value: string, want: [string], want_err: string } { name: "one", value: "a", want: ["a"] },
        struct { name: string, value: string, want: [string], want_err: string } { name: "leading_space", value: " a", want: ["a"] },
        struct { name: string, value: string, want: [string], want_err: string } { name: "trailing_space", value: "a ", want: ["a"] },
        struct { name: string, value: string, want: [string], want_err: string } { name: "two", value: "a b", want: ["a", "b"] },
        struct { name: string, value: string, want: [string], want_err: string } { name: "two_multi_space", value: "a  b", want: ["a", "b"] },
        struct { name: string, value: string, want: [string], want_err: string } { name: "two_tab", value: "a\tb", want: ["a", "b"] },
        struct { name: string, value: string, want: [string], want_err: string } { name: "two_newline", value: "a\nb", want: ["a", "b"] },
        struct { name: string, value: string, want: [string], want_err: string } { name: "quote_single", value: "'a b'", want: ["a b"] },
        struct { name: string, value: string, want: [string], want_err: string } { name: "quote_double", value: "\"a b\"", want: ["a b"] },
        struct { name: string, value: string, want: [string], want_err: string } { name: "quote_both", value: "'a '\"b \"", want: ["a ", "b "] },
        struct { name: string, value: string, want: [string], want_err: string } { name: "quote_contains", value: "'a \"'\"'b\"", want: ["a \"", "'b"] },
        struct { name: string, value: string, want: [string], want_err: string } { name: "escape", value: "\\'", want: ["\\'"] },
        struct { name: string, value: string, want: [string], want_err: string } { name: "quote_unclosed", value: "'a", want_err: "unterminated ' string" }
    ] {
        t.run(test.name, function(mutable t: &testing::T) {
            let (got, err) = split(test.value)
            if err != nil {
                if test.want_err == "" {
                    t.common.fatalf("unexpected error: %v", err)
                } else {
                    {
                        let err_msg = err.error()
                        if not strings::contains(err_msg, test.want_err) {
                            t.common.fatalf("error %q does not contain %q", err_msg, test.want_err)
                        }
                    }
                }
                return
            }
            if test.want_err != "" {
                t.common.fatalf("unexpected success; wanted error containing %q", test.want_err)
            }
            if not reflect::deep_equal(got, test.want) {
                t.common.errorf("got %q; want %q", got, test.want)
            }
        })
    }
}

export function test_join(mutable t: &testing::T) {
    for test in [
        struct { name: string, args: [string], want: string, want_err: string } { name: "empty", args: nil, want: "" },
        struct { name: string, args: [string], want: string, want_err: string } { name: "one", args: ["a"], want: "a" },
        struct { name: string, args: [string], want: string, want_err: string } { name: "two", args: ["a", "b"], want: "a b" },
        struct { name: string, args: [string], want: string, want_err: string } { name: "space", args: ["a ", "b"], want: "'a ' b" },
        struct { name: string, args: [string], want: string, want_err: string } { name: "newline", args: ["a\n", "b"], want: "'a\n' b" },
        struct { name: string, args: [string], want: string, want_err: string } { name: "quote", args: ["'a ", "b"], want: "\"'a \" b" },
        struct { name: string, args: [string], want: string, want_err: string } { name: "unquoteable", args: ["'\""], want_err: "contains both single and double quotes and cannot be quoted" }
    ] {
        t.run(test.name, function(mutable t: &testing::T) {
            let (got, err) = join(test.args)
            if err != nil {
                if test.want_err == "" {
                    t.common.fatalf("unexpected error: %v", err)
                } else {
                    {
                        let err_msg = err.error()
                        if not strings::contains(err_msg, test.want_err) {
                            t.common.fatalf("error %q does not contain %q", err_msg, test.want_err)
                        }
                    }
                }
                return
            }
            if test.want_err != "" {
                t.common.fatalf("unexpected success; wanted error containing %q", test.want_err)
            }
            if got != test.want {
                t.common.errorf("got %s; want %s", got, test.want)
            }
        })
    }
}
