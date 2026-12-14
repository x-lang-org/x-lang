module std.strconv_test

import std.strconv
import testing

export function test_strconv_ops(t: &testing::T) {
    let (n, err1) = strconv::atoi("-12345")
    if err1 != nil or n != -12345 or strconv::itoa(n) != "-12345" {
        t.Errorf("atoi/itoa failed: %d %v", n, err1)
    }

    let (p64, err2) = strconv::parse_int("ff", 16, 64)
    if err2 != nil or p64 != 255 or strconv::format_int(255, 16) != "ff" {
        t.Errorf("parse_int/format_int failed")
    }

    let (fl, err3) = strconv::parse_float("3.125", 64)
    if err3 != nil or fl != 3.125 or strconv::format_float(fl, 'f', 3, 64) != "3.125" {
        t.Errorf("parse_float/format_float failed")
    }

    let (b, err4) = strconv::parse_bool("true")
    if err4 != nil or not b or strconv::format_bool(false) != "false" {
        t.Errorf("parse_bool/format_bool failed")
    }

    let q = strconv::quote("hi\t\"x\"")
    let (uq, err5) = strconv::unquote(q)
    if err5 != nil or uq != "hi\t\"x\"" {
        t.Errorf("quote/unquote = %q -> %q (%v)", q, uq, err5)
    }
}
