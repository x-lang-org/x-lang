// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/riscv/obj_test.go
module riscv

import fmt
import testing

export function test_split_shift_const(mutable t: &testing::T) {
    let tests: [struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean }] = [struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: 0xfffff001,
        want_imm: -4095,
        want_lsh: 32,
        want_rsh: 32,
        want_ok: true,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: 0xfffff801,
        want_imm: -2047,
        want_lsh: 32,
        want_rsh: 32,
        want_ok: true,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: 0xfffffff1,
        want_imm: -15,
        want_lsh: 32,
        want_rsh: 32,
        want_ok: true,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: 0xffffffff,
        want_imm: -1,
        want_lsh: 0,
        want_rsh: 32,
        want_ok: true,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: 0xfffffffe,
        want_imm: 0x7fffffff,
        want_lsh: 1,
        want_rsh: 0,
        want_ok: true,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: 0x80a9b553,
        want_imm: -2136361645,
        want_lsh: 32,
        want_rsh: 32,
        want_ok: true,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: 0x100000000,
        want_imm: 1,
        want_lsh: 32,
        want_rsh: 0,
        want_ok: true,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: 0xfffffffffffda,
        want_imm: -19,
        want_lsh: 13,
        want_rsh: 12,
        want_ok: true,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: 0xfffffffffffde,
        want_imm: -17,
        want_lsh: 13,
        want_rsh: 12,
        want_ok: true,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: 0x000003ffffffffff,
        want_imm: -1,
        want_lsh: 0,
        want_rsh: 22,
        want_ok: true,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: 0x0007ffffffffffff,
        want_imm: -1,
        want_lsh: 0,
        want_rsh: 13,
        want_ok: true,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: 0x7fffffff00000000,
        want_imm: 0x7fffffff,
        want_lsh: 32,
        want_rsh: 0,
        want_ok: true,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: 0x7fffffffffffffff,
        want_imm: -1,
        want_lsh: 0,
        want_rsh: 1,
        want_ok: true,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: 0x7f7f7f7f7f7f7f7f,
        want_imm: 0,
        want_lsh: 0,
        want_rsh: 0,
        want_ok: false,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: 0x0080000010000000,
        want_imm: 0x8000001,
        want_lsh: 28,
        want_rsh: 0,
        want_ok: true,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: 0x0abcdabcd0000000,
        want_imm: -1412584499,
        want_lsh: 32,
        want_rsh: 4,
        want_ok: true,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: -4503599610593281,
        want_imm: 0,
        want_lsh: 0,
        want_rsh: 0,
        want_ok: false,
    }, struct { v: int64, want_imm: int64, want_lsh: integer, want_rsh: integer, want_ok: boolean } {
        v: -7543254330000000,
        want_imm: 0,
        want_lsh: 0,
        want_rsh: 0,
        want_ok: false,
    }]
    for test in tests {
        t.run(fmt::sprintf("0x%x", test.v), function(mutable t: &testing::T) {
            let (c, l, r, ok) = split_shift_const(test.v)
            {
                let got = c
                let want = test.want_imm
                if got != want {
                    t.common.errorf("Got immediate %d, want %d", got, want)
                }
            }
            {
                let got = l
                let want = test.want_lsh
                if got != want {
                    t.common.errorf("Got left shift %d, want %d", got, want)
                }
            }
            {
                let got = r
                let want = test.want_rsh
                if got != want {
                    t.common.errorf("Got right shift %d, want %d", got, want)
                }
            }
            when {
                not ok and test.want_ok => {
                    t.common.error("Failed to split shift constant, want success")
                }
                ok and not test.want_ok => {
                    t.common.error("Successfully split shift constant, want failure")
                }
            }
            if not ok or ok != test.want_ok {
                return
            }
            let s = 64 - 12
            let mutable v = (((((c << s) >> s) as uint64) << l) >> r) as int64
            if test.want_imm != (test.want_imm << s) >> s {
                v = (((test.want_imm as int32 as uint64) << l) >> r) as int64
            }
            if v != test.v {
                t.common.errorf("Got v = %d (%x), want v = %d (%x)", v, v, test.v, test.v)
            }
        })
    }
}
