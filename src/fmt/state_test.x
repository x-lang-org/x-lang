// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/fmt/state_test.go
module fmt_test

import fmt
import testing

struct TestState {
    width_field: integer,
    width_ok: boolean,
    prec: integer,
    prec_ok: boolean,
    flag_field: {integer: boolean},
}

export function (s: TestState).write(b: [byte]) -> (integer, Error) {
    panic("unimplemented")
}

export function (s: TestState).width() -> (integer, boolean) {
    return (s.width_field, s.width_ok)
}

export function (s: TestState).precision() -> (integer, boolean) {
    return (s.prec, s.prec_ok)
}

export function (s: TestState).flag(c: integer) -> boolean {
    return s.flag_field[c]
}

export const NO = -1000

function mk_state(w: integer, p: integer, flags: string) -> TestState {
    let mutable s = TestState {}
    if w != NO {
        s.width_field = w
        s.width_ok = true
    }
    if p != NO {
        s.prec = p
        s.prec_ok = true
    }
    s.flag_field = ({integer: boolean})::new()
    for c in flags {
        s.flag_field[c as integer] = true
    }
    return s
}

export function test_format_string(mutable t: &testing::T) {
    let tests: [struct { width: integer, prec: integer, flags: string, result: string }] = [struct { width: integer, prec: integer, flags: string, result: string } { width: NO, prec: NO, flags: "", result: "%x" }, struct { width: integer, prec: integer, flags: string, result: string } {
        width: NO,
        prec: 3,
        flags: "",
        result: "%.3x",
    }, struct { width: integer, prec: integer, flags: string, result: string } { width: 3, prec: NO, flags: "", result: "%3x" }, struct { width: integer, prec: integer, flags: string, result: string } {
        width: 7,
        prec: 3,
        flags: "",
        result: "%7.3x",
    }, struct { width: integer, prec: integer, flags: string, result: string } {
        width: NO,
        prec: NO,
        flags: " +-#0",
        result: "% +-#0x",
    }, struct { width: integer, prec: integer, flags: string, result: string } {
        width: 7,
        prec: 3,
        flags: "+",
        result: "%+7.3x",
    }, struct { width: integer, prec: integer, flags: string, result: string } {
        width: 7,
        prec: -3,
        flags: "-",
        result: "%-7.-3x",
    }, struct { width: integer, prec: integer, flags: string, result: string } {
        width: 7,
        prec: 3,
        flags: " ",
        result: "% 7.3x",
    }, struct { width: integer, prec: integer, flags: string, result: string } {
        width: 7,
        prec: 3,
        flags: "#",
        result: "%#7.3x",
    }, struct { width: integer, prec: integer, flags: string, result: string } {
        width: 7,
        prec: 3,
        flags: "0",
        result: "%07.3x",
    }]
    for test in tests {
        let got = fmt::format_string(mk_state(test.width, test.prec, test.flags), 'x')
        if got != test.result {
            t.common.errorf("%v: got %s", test, got)
        }
    }
}
