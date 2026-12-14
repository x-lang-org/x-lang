// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/http2_test.go
module http2

import flag
import fmt
import os
import path.filepath
import regexp
import strings
import testing
import time

let known_failing = flag::bool("known_failing", false, "Run known-failing tests.")

function cond_skip_failing_test(mutable t: &testing::T) {
    if not (*known_failing) {
        t.common.skip("Skipping known-failing test without --known_failing")
    }
}

function init() {
    debug_goroutines = true
    flag::bool_var(&verbose_logs, "verboseh2", verbose_logs, "Verbose HTTP/2 debug logging")
}

export function test_setting_string(mutable t: &testing::T) {
    let tests: [struct { s: Setting, want: string }] = [struct { s: Setting, want: string } { s: Setting { id: SETTING_MAX_FRAME_SIZE, val: 123 }, want: "[MAX_FRAME_SIZE = 123]" }, struct { s: Setting, want: string } { s: Setting { id: (1 << 16) - 1, val: 123 }, want: "[UNKNOWN_SETTING_65535 = 123]" }]
    for (i, tt) in tests {
        let got = fmt::sprint(tt.s)
        if got != tt.want {
            t.common.errorf("%d. for %#v, string = %q; want %q", i, tt.s, got, tt.want)
        }
    }
}

export function test_sorter_pool_allocs(mutable t: &testing::T) {
    let h = { "a": nil, "b": nil, "c": nil }
    let mutable sorter = &Sorter {}
    {
        let allocs = testing::allocs_per_run(5, function() {
            if sorter.keys(h).length() != 3 {
                t.common.fatal("wrong result")
            }
        })
        if allocs > 0 {
            t.common.logf("Keys allocs = %v; want <1", allocs)
        }
    }
}

// wait_condition reports whether fn eventually returned true,
// checking immediately and then every checkEvery amount,
// until waitFor has elapsed, at which point it returns false.
function wait_condition(wait_for: time::Duration, check_every: time::Duration, fn: () -> boolean) -> boolean {
    let deadline = time::now().add(wait_for)
    while time::now().before(deadline) {
        if fn() {
            return true
        }
        time::sleep(check_every)
    }
    return false
}

// wait_err_condition is like waitCondition but with errors instead of bools.
function wait_err_condition(wait_for: time::Duration, check_every: time::Duration, fn: () -> Error) -> Error {
    let deadline = time::now().add(wait_for)
    let mutable err: Error = nil
    while time::now().before(deadline) {
        {
            err = fn()
            if err == nil {
                return nil
            }
        }
        time::sleep(check_every)
    }
    return err
}

function equal_error(a: Error, b: Error) -> boolean {
    if a == nil {
        return b == nil
    }
    if b == nil {
        return a == nil
    }
    return a.error() == b.error()
}

let forbidden_strings_functions = {
    "EqualFold": true,
    "Title": true,
    "ToLower": true,
    "ToLowerSpecial": true,
    "ToTitle": true,
    "ToTitleSpecial": true,
    "ToUpper": true,
    "ToUpperSpecial": true,
    "Fields": true,
    "TrimSpace": true,
}

// test_no_unicode_strings checks that nothing in net/http uses the Unicode-aware
// strings and bytes package functions. HTTP is mostly ASCII based, and doing
// Unicode-aware case folding or space stripping can introduce vulnerabilities.
export function test_no_unicode_strings(mutable t: &testing::T) {
    let mutable re = regexp::must_compile("(strings|bytes).([A-Za-z]+)")
    {
        let err = filepath::walk(".", function(path: string, info: os::FileInfo, mutable err: Error) -> Error {
            if err != nil {
                t.common.fatal(err)
            }
            if path == "h2i" or path == "h2c" {
                return filepath::skip_dir
            }
            if not strings::has_suffix(path, ".go") or strings::has_suffix(path, "_test.go") or path == "ascii.go" or info.is_dir() {
                return nil
            }
            let mutable contents: [byte] = nil
            (contents, err) = os::read_file(path)
            if err != nil {
                t.common.fatal(err)
            }
            for (line_num, line) in strings::split(contents as string, "\n") {
                for match in re.find_all_string_submatch(line, -1) {
                    if not forbidden_strings_functions[match[2]] {
                        continue
                    }
                    t.common.errorf("disallowed call to %s at %s:%d", match[0], path, line_num + 1)
                }
            }
            return nil
        })
        if err != nil {
            t.common.fatal(err)
        }
    }
}

// set_for_test sets *p = v, and restores its original value in t.Cleanup.
export function set_for_test<T>(t: testing::TB, mutable p: &T, v: T) {
    let orig = *p
    t.cleanup(function() {
        *p = orig
    })
    *p = v
}

// must returns v if err is nil, or panics otherwise.
export function must<T>(v: T, err: Error) -> T {
    if err != nil {
        panic(err)
    }
    return v
}
