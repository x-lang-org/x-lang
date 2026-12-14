// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/example.go
module testing

import fmt
import runtime
import slices
import strings
import time

export struct InternalExample {
    export name: string,
    export f: () -> unit,
    export output: string,
    export unordered: boolean,
}

// run_examples is an internal function but exported because it is cross-package;
// it is part of the implementation of the "go test" command.
export function run_examples(match_string: (string, string) -> (boolean, Error), examples: [InternalExample]) -> boolean {
    let mutable ok: boolean = false
    (_, ok) = run_examples_inner(match_string, examples)
    return ok
}

function run_examples_inner(match_string: (string, string) -> (boolean, Error), examples: [InternalExample]) -> (boolean, boolean) {
    let mutable ran: boolean = false
    let mutable ok: boolean = false
    ok = true
    let mutable m = new_matcher(match_string, *match, "-test.run", *skip)
    let mutable eg = InternalExample {}
    for _range_v in examples {
        eg = _range_v
        let (_, matched, _) = m.full_name(nil, eg.name)
        if not matched {
            continue
        }
        ran = true
        if not run_example(eg) {
            ok = false
        }
    }
    return (ran, ok)
}

// InternalExample.process_run_result computes a summary and status of the result of running an example test.
// stdout is the captured output from stdout of the test.
// recovered is the result of invoking recover after running the test, in case it panicked.
// If stdout doesn't match the expected output or if recovered is non-nil, it'll print the cause of failure to stdout.
// If the test is chatty/verbose, it'll print a success message to stdout.
// If recovered is non-nil, it'll panic with that value.
// If the test panicked with nil, or invoked runtime.Goexit, it'll be
// made to fail and panic with errNilPanicOrGoexit
function (eg: &InternalExample).process_run_result(stdout: string, time_spent: time::Duration, finished: boolean, recovered: any) -> boolean {
    let mutable passed: boolean = false
    passed = true
    let dstr = fmt_duration(time_spent)
    let mutable fail: string = ""
    let mutable got = strings::trim_space(stdout)
    let mutable want = strings::trim_space(eg.output)
    if runtime::GOOS == "windows" {
        got = strings::replace_all(got, "\r\n", "\n")
        want = strings::replace_all(want, "\r\n", "\n")
    }
    if eg.unordered {
        let got_lines = slices::sorted(strings::split_seq(got, "\n"))
        let want_lines = slices::sorted(strings::split_seq(want, "\n"))
        if not slices::equal(got_lines, want_lines) and recovered == nil {
            fail = fmt::sprintf("got:\n%s\nwant (unordered):\n%s\n", stdout, eg.output)
        }
    } else {
        if got != want and recovered == nil {
            fail = fmt::sprintf("got:\n%s\nwant:\n%s\n", got, want)
        }
    }
    if fail != "" or not finished or recovered != nil {
        fmt::printf("%s--- FAIL: %s (%s)\n%s", chatty.prefix(), eg.name, dstr, fail)
        passed = false
    } else if chatty.on {
        fmt::printf("%s--- PASS: %s (%s)\n", chatty.prefix(), eg.name, dstr)
    }
    if chatty.on and chatty.json {
        fmt::printf("%s=== NAME   %s\n", chatty.prefix(), "")
    }
    if recovered != nil {
        panic(recovered)
    } else if not finished {
        panic(err_nil_panic_or_goexit)
    }
    return passed
}
