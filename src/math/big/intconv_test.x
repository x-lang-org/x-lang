// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/intconv_test.go
module big

import bytes
import fmt
import math.rand.v2 as rand
import testing
import unsafe as _

//go:linkname string_tests math/big.stringTests
let string_tests: [struct { in: string, out: string, base: integer, val: int64, ok: boolean }] = [struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "" }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "a" }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "z" }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "+" }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "-" }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "0b" }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "0o" }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "0x" }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "0y" }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "2", base: 2 }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "0b2", base: 0 }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "08" }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "8", base: 8 }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "0xg", base: 0 }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "g", base: 16 }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "_" }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "0_" }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "_0" }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "-1__0" }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "0x10_" }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "1_000", base: 10 }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "d_e_a_d", base: 16 }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "0",
    out: "0",
    base: 0,
    val: 0,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "0",
    out: "0",
    base: 10,
    val: 0,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "0",
    out: "0",
    base: 16,
    val: 0,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "+0",
    out: "0",
    base: 0,
    val: 0,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "-0",
    out: "0",
    base: 0,
    val: 0,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "10",
    out: "10",
    base: 0,
    val: 10,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "10",
    out: "10",
    base: 10,
    val: 10,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "10",
    out: "10",
    base: 16,
    val: 16,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "-10",
    out: "-10",
    base: 16,
    val: -16,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "+10",
    out: "10",
    base: 16,
    val: 16,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "0b10",
    out: "2",
    base: 0,
    val: 2,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "0o10",
    out: "8",
    base: 0,
    val: 8,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "0x10",
    out: "16",
    base: 0,
    val: 16,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } { in: "0x10", base: 16 }, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "-0x10",
    out: "-16",
    base: 0,
    val: -16,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "+0x10",
    out: "16",
    base: 0,
    val: 16,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "00",
    out: "0",
    base: 0,
    val: 0,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "0",
    out: "0",
    base: 8,
    val: 0,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "07",
    out: "7",
    base: 0,
    val: 7,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "7",
    out: "7",
    base: 8,
    val: 7,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "023",
    out: "19",
    base: 0,
    val: 19,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "23",
    out: "23",
    base: 8,
    val: 19,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "cafebabe",
    out: "cafebabe",
    base: 16,
    val: 0xcafebabe,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "0b0",
    out: "0",
    base: 0,
    val: 0,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "-111",
    out: "-111",
    base: 2,
    val: -7,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "-0b111",
    out: "-7",
    base: 0,
    val: -7,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "0b1001010111",
    out: "599",
    base: 0,
    val: 0x257,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "1001010111",
    out: "1001010111",
    base: 2,
    val: 0x257,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "A",
    out: "a",
    base: 36,
    val: 10,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "A",
    out: "A",
    base: 37,
    val: 36,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "ABCXYZ",
    out: "abcxyz",
    base: 36,
    val: 623741435,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "ABCXYZ",
    out: "ABCXYZ",
    base: 62,
    val: 33536793425,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "1_000",
    out: "1000",
    base: 0,
    val: 1000,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "0b_1010",
    out: "10",
    base: 0,
    val: 10,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "+0o_660",
    out: "432",
    base: 0,
    val: 0o660,
    ok: true,
}, struct { in: string, out: string, base: integer, val: int64, ok: boolean } {
    in: "-0xF00D_1E",
    out: "-15731998",
    base: 0,
    val: -0xf00d1e,
    ok: true,
}]

//go:linkname test_int_text math/big.TestIntText
export function test_int_text(mutable t: &testing::T) {
    let mutable z = &Int {}
    for test in string_tests {
        if not test.ok {
            continue
        }
        let (_, ok) = z.set_string(test.in, test.base)
        if not ok {
            t.errorf("%v: failed to parse", test)
            continue
        }
        let mutable base = test.base
        if base == 0 {
            base = 10
        }
        {
            let got = z.text(base)
            if got != test.out {
                t.errorf("%v: got %s; want %s", test, got, test.out)
            }
        }
    }
}

//go:linkname test_append_text math/big.TestAppendText
export function test_append_text(mutable t: &testing::T) {
    let mutable z = &Int {}
    let mutable buf: [byte] = nil
    for test in string_tests {
        if not test.ok {
            continue
        }
        let (_, ok) = z.set_string(test.in, test.base)
        if not ok {
            t.errorf("%v: failed to parse", test)
            continue
        }
        let mutable base = test.base
        if base == 0 {
            base = 10
        }
        let i = buf.length()
        buf = z.append(buf, base)
        {
            let got = buf[i..] as string
            if got != test.out {
                t.errorf("%v: got %s; want %s", test, got, test.out)
            }
        }
    }
}

function format(base: integer) -> string {
    when base is {
        2 => {
            return "%b"
        }
        8 => {
            return "%o"
        }
        16 => {
            return "%x"
        }
    }
    return "%d"
}

//go:linkname test_get_string math/big.TestGetString
export function test_get_string(mutable t: &testing::T) {
    let mutable z = &Int {}
    for (i, test) in string_tests {
        if not test.ok {
            continue
        }
        z.set_int64(test.val)
        if test.base == 10 {
            {
                let got = z.string()
                if got != test.out {
                    t.errorf("#%da got %s; want %s", i, got, test.out)
                }
            }
        }
        let f = format(test.base)
        let got = fmt::sprintf(f, z)
        if f == "%d" {
            if got != fmt::sprintf("%d", test.val) {
                t.errorf("#%db got %s; want %d", i, got, test.val)
            }
        } else {
            if got != test.out {
                t.errorf("#%dc got %s; want %s", i, got, test.out)
            }
        }
    }
}

//go:linkname test_set_string math/big.TestSetString
export function test_set_string(mutable t: &testing::T) {
    let mutable tmp = &Int {}
    for (i, test) in string_tests {
        tmp.set_int64(1234567890)
        let (mutable n1, ok1) = (&Int {}).set_string(test.in, test.base)
        let (mutable n2, ok2) = tmp.set_string(test.in, test.base)
        let expected = new_int(test.val)
        if ok1 != test.ok or ok2 != test.ok {
            t.errorf("#%d (input '%s') ok incorrect (should be %t)", i, test.in, test.ok)
            continue
        }
        if not ok1 {
            if n1 != nil {
                t.errorf("#%d (input '%s') n1 != nil", i, test.in)
            }
            continue
        }
        if not ok2 {
            if n2 != nil {
                t.errorf("#%d (input '%s') n2 != nil", i, test.in)
            }
            continue
        }
        if ok1 and not is_normalized(n1) {
            t.errorf("#%d (input '%s'): %v is not normalized", i, test.in, *n1)
        }
        if ok2 and not is_normalized(n2) {
            t.errorf("#%d (input '%s'): %v is not normalized", i, test.in, *n2)
        }
        if n1.cmp(expected) != 0 {
            t.errorf("#%d (input '%s') got: %s want: %d", i, test.in, n1, test.val)
        }
        if n2.cmp(expected) != 0 {
            t.errorf("#%d (input '%s') got: %s want: %d", i, test.in, n2, test.val)
        }
    }
}

//go:linkname format_tests math/big.formatTests
let format_tests: [struct { input: string, format: string, output: string }] = [
    struct { input: string, format: string, output: string } { input: "<nil>", format: "%x", output: "<nil>" },
    struct { input: string, format: string, output: string } { input: "<nil>", format: "%#x", output: "<nil>" },
    struct { input: string, format: string, output: string } { input: "<nil>", format: "%#y", output: "%!y(big.Int=<nil>)" },
    struct { input: string, format: string, output: string } { input: "10", format: "%b", output: "1010" },
    struct { input: string, format: string, output: string } { input: "10", format: "%o", output: "12" },
    struct { input: string, format: string, output: string } { input: "10", format: "%d", output: "10" },
    struct { input: string, format: string, output: string } { input: "10", format: "%v", output: "10" },
    struct { input: string, format: string, output: string } { input: "10", format: "%x", output: "a" },
    struct { input: string, format: string, output: string } { input: "10", format: "%X", output: "A" },
    struct { input: string, format: string, output: string } { input: "-10", format: "%X", output: "-A" },
    struct { input: string, format: string, output: string } { input: "10", format: "%y", output: "%!y(big.Int=10)" },
    struct { input: string, format: string, output: string } { input: "-10", format: "%y", output: "%!y(big.Int=-10)" },
    struct { input: string, format: string, output: string } { input: "10", format: "%#b", output: "0b1010" },
    struct { input: string, format: string, output: string } { input: "10", format: "%#o", output: "012" },
    struct { input: string, format: string, output: string } { input: "10", format: "%O", output: "0o12" },
    struct { input: string, format: string, output: string } { input: "-10", format: "%#b", output: "-0b1010" },
    struct { input: string, format: string, output: string } { input: "-10", format: "%#o", output: "-012" },
    struct { input: string, format: string, output: string } { input: "-10", format: "%O", output: "-0o12" },
    struct { input: string, format: string, output: string } { input: "10", format: "%#d", output: "10" },
    struct { input: string, format: string, output: string } { input: "10", format: "%#v", output: "10" },
    struct { input: string, format: string, output: string } { input: "10", format: "%#x", output: "0xa" },
    struct { input: string, format: string, output: string } { input: "10", format: "%#X", output: "0XA" },
    struct { input: string, format: string, output: string } { input: "-10", format: "%#X", output: "-0XA" },
    struct { input: string, format: string, output: string } { input: "10", format: "%#y", output: "%!y(big.Int=10)" },
    struct { input: string, format: string, output: string } { input: "-10", format: "%#y", output: "%!y(big.Int=-10)" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%d", output: "1234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%3d", output: "1234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%4d", output: "1234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%d", output: "-1234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "% 5d", output: " 1234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%+5d", output: "+1234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%-5d", output: "1234 " },
    struct { input: string, format: string, output: string } { input: "1234", format: "%x", output: "4d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%X", output: "4D2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%3x", output: "-4d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%4x", output: "-4d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%5x", output: " -4d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%-5x", output: "-4d2 " },
    struct { input: string, format: string, output: string } { input: "1234", format: "%03d", output: "1234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%04d", output: "1234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%05d", output: "01234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%06d", output: "001234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%06d", output: "-01234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%+06d", output: "+01234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "% 06d", output: " 01234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%-6d", output: "1234  " },
    struct { input: string, format: string, output: string } { input: "1234", format: "%-06d", output: "1234  " },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%-06d", output: "-1234 " },
    struct { input: string, format: string, output: string } { input: "1234", format: "%.3d", output: "1234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%.4d", output: "1234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%.5d", output: "01234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%.6d", output: "001234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%.3d", output: "-1234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%.4d", output: "-1234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%.5d", output: "-01234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%.6d", output: "-001234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%8.3d", output: "    1234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%8.4d", output: "    1234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%8.5d", output: "   01234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%8.6d", output: "  001234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%8.3d", output: "   -1234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%8.4d", output: "   -1234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%8.5d", output: "  -01234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%8.6d", output: " -001234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%+8.3d", output: "   +1234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%+8.4d", output: "   +1234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%+8.5d", output: "  +01234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%+8.6d", output: " +001234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%+8.3d", output: "   -1234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%+8.4d", output: "   -1234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%+8.5d", output: "  -01234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%+8.6d", output: " -001234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "% 8.3d", output: "    1234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "% 8.4d", output: "    1234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "% 8.5d", output: "   01234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "% 8.6d", output: "  001234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "% 8.3d", output: "   -1234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "% 8.4d", output: "   -1234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "% 8.5d", output: "  -01234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "% 8.6d", output: " -001234" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%.3x", output: "4d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%.4x", output: "04d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%.5x", output: "004d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%.6x", output: "0004d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%.3x", output: "-4d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%.4x", output: "-04d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%.5x", output: "-004d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%.6x", output: "-0004d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%8.3x", output: "     4d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%8.4x", output: "    04d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%8.5x", output: "   004d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%8.6x", output: "  0004d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%8.3x", output: "    -4d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%8.4x", output: "   -04d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%8.5x", output: "  -004d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%8.6x", output: " -0004d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%+8.3x", output: "    +4d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%+8.4x", output: "   +04d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%+8.5x", output: "  +004d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%+8.6x", output: " +0004d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%+8.3x", output: "    -4d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%+8.4x", output: "   -04d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%+8.5x", output: "  -004d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%+8.6x", output: " -0004d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "% 8.3x", output: "     4d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "% 8.4x", output: "    04d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "% 8.5x", output: "   004d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "% 8.6x", output: "  0004d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "% 8.7x", output: " 00004d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "% 8.8x", output: " 000004d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "% 8.3x", output: "    -4d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "% 8.4x", output: "   -04d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "% 8.5x", output: "  -004d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "% 8.6x", output: " -0004d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "% 8.7x", output: "-00004d2" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "% 8.8x", output: "-000004d2" },
    struct { input: string, format: string, output: string } { input: "1234", format: "%-8.3d", output: "1234    " },
    struct { input: string, format: string, output: string } { input: "1234", format: "%-8.4d", output: "1234    " },
    struct { input: string, format: string, output: string } { input: "1234", format: "%-8.5d", output: "01234   " },
    struct { input: string, format: string, output: string } { input: "1234", format: "%-8.6d", output: "001234  " },
    struct { input: string, format: string, output: string } { input: "1234", format: "%-8.7d", output: "0001234 " },
    struct { input: string, format: string, output: string } { input: "1234", format: "%-8.8d", output: "00001234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%-8.3d", output: "-1234   " },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%-8.4d", output: "-1234   " },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%-8.5d", output: "-01234  " },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%-8.6d", output: "-001234 " },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%-8.7d", output: "-0001234" },
    struct { input: string, format: string, output: string } { input: "-1234", format: "%-8.8d", output: "-00001234" },
    struct { input: string, format: string, output: string } { input: "16777215", format: "%b", output: "111111111111111111111111" },
    struct { input: string, format: string, output: string } { input: "0", format: "%.d", output: "" },
    struct { input: string, format: string, output: string } { input: "0", format: "%.0d", output: "" },
    struct { input: string, format: string, output: string } { input: "0", format: "%3.d", output: "" }
]

//go:linkname test_format math/big.TestFormat
export function test_format(t: &testing::T) {
    test_format_inner(t)
}

//go:linkname test_format_inner math/big.testFormat
function test_format_inner(t: testing::TB) {
    for (i, test) in format_tests {
        let mutable x: &Int = nil
        if test.input != "<nil>" {
            let mutable ok: boolean = false
            (x, ok) = (&Int {}).set_string(test.input, 0)
            if not ok {
                t.errorf("#%d failed reading input %s", i, test.input)
            }
        }
        let output = fmt::sprintf(test.format, x)
        if output != test.output {
            t.errorf("#%d got %q; want %q, {%q, %q, %q}", i, output, test.output, test.input, test.format, test.output)
        }
    }
}

//go:linkname benchmark_format math/big.BenchmarkFormat
export function benchmark_format(b: &testing::B) {
    for _ in 0..<b.n {
        test_format_inner(b)
    }
}

struct ScanTest {
    input: string,
    format: string,
    output: string,
    remaining: integer,
}

//go:linkname scan_tests math/big.scanTests
let mutable scan_tests: [ScanTest] = [ScanTest { input: "1010", format: "%b", output: "10", remaining: 0 }, ScanTest { input: "0b1010", format: "%v", output: "10", remaining: 0 }, ScanTest { input: "12", format: "%o", output: "10", remaining: 0 }, ScanTest { input: "012", format: "%v", output: "10", remaining: 0 }, ScanTest { input: "10", format: "%d", output: "10", remaining: 0 }, ScanTest { input: "10", format: "%v", output: "10", remaining: 0 }, ScanTest { input: "a", format: "%x", output: "10", remaining: 0 }, ScanTest { input: "0xa", format: "%v", output: "10", remaining: 0 }, ScanTest { input: "A", format: "%X", output: "10", remaining: 0 }, ScanTest { input: "-A", format: "%X", output: "-10", remaining: 0 }, ScanTest { input: "+0b1011001", format: "%v", output: "89", remaining: 0 }, ScanTest { input: "0xA", format: "%v", output: "10", remaining: 0 }, ScanTest { input: "0 ", format: "%v", output: "0", remaining: 1 }, ScanTest { input: "2+3", format: "%v", output: "2", remaining: 2 }, ScanTest { input: "0XABC 12", format: "%v", output: "2748", remaining: 3 }, ScanTest {
    input: "10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000ffffffffffffffffffffffffffffffff00000000000022222223333333333444444444",
    format: "%x",
    output: "72999049881955123498258745691204661198291656115976958889267080286388402675338838184094604981077942396458276955120179409196748346461468914795561487752253275293347599221664790586512596660792869956",
    remaining: 0,
}, ScanTest {
    input: "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff33377fffffffffffffffffffffffffffffffffffffffffffff0000000000022222eee1",
    format: "%x",
    output: "1167984798111281975972139931059274579172666497855631342228273284582214442805421410945513679697247078343332431249286160621687557589604464869034163736183926240549918956767671325412748661204059352801",
    remaining: 0,
}, ScanTest {
    input: "5c0d52f451aec609b15da8e5e5626c4eaa88723bdeac9d25ca9b961269400410ca208a16af9c2fb07d7a11c7772cba02c22f9711078d51a3797eb18e691295293284d988e349fa6deba46b25a4ecd9f715",
    format: "%x",
    output: "419981998319789881681348172155240145539175961318447822049735313481433836043208347786919222066492311384432264836938599791362288343314139526391998172436831830624710446410781662672086936222288181013",
    remaining: 0,
}, ScanTest {
    input: "92fcad4b5c0d52f451aec609b15da8e5e5626c4eaa88723bdeac9d25ca9b961269400410ca208a16af9c2fb07d799c32fe2f3cc5422f9711078d51a3797eb18e691295293284d8f5e69caf6decddfe1df6",
    format: "%x",
    output: "670619546945481998414061201992255225716434798957375727890607516800039934374391281275121813279544891602026798031004764406015624866771554937391445093144221697436880587924204655403711377861305572854",
    remaining: 0,
}, ScanTest {
    input: "10000000000000000000000200000000000000000000003000000000000000000000040000000000000000000000500000000000000000000006",
    format: "%d",
    output: "10000000000000000000000200000000000000000000003000000000000000000000040000000000000000000000500000000000000000000006",
    remaining: 0,
}]

function init() {
    for i in 0..<200 {
        let mutable d = ([byte])::with_length(i + 1)
        for j in 0..<d.length() {
            d[j] = '0' + rand::n(10 as byte)
        }
        if d[0] == '0' {
            d[0] = '1'
        }
        scan_tests = scan_tests.appending(ScanTest { input: d as string, format: "%d", output: d as string })
    }
}

//go:linkname test_scan math/big.TestScan
export function test_scan(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    for (i, test) in scan_tests {
        let mutable x = &Int {}
        buf.reset()
        buf.write_string(test.input)
        {
            let (_, err) = fmt::fscanf(&buf, test.format, x)
            if err != nil {
                t.errorf("#%d error: %s", i, err)
            }
        }
        if x.string() != test.output {
            t.errorf("#%d got %s; want %s", i, x.string(), test.output)
        }
        if buf.len() != test.remaining {
            t.errorf("#%d got %d bytes remaining; want %d", i, buf.len(), test.remaining)
        }
    }
}
