// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/netip/uint128_test.go
module netip

import testing

export function test_uint128_add_sub(mutable t: &testing::T) {
    const ADD1 = 1
    const SUB1 = -1
    let tests: [struct { in: Uint128_inner, op: integer, want: Uint128_inner }] = [
        struct { in: Uint128_inner, op: integer, want: Uint128_inner } { in: Uint128_inner { hi: 0, lo: 0 }, op: ADD1, want: Uint128_inner { hi: 0, lo: 1 } },
        struct { in: Uint128_inner, op: integer, want: Uint128_inner } { in: Uint128_inner { hi: 0, lo: 1 }, op: ADD1, want: Uint128_inner { hi: 0, lo: 2 } },
        struct { in: Uint128_inner, op: integer, want: Uint128_inner } { in: Uint128_inner { hi: 1, lo: 0 }, op: ADD1, want: Uint128_inner { hi: 1, lo: 1 } },
        struct { in: Uint128_inner, op: integer, want: Uint128_inner } { in: Uint128_inner { hi: 0, lo: ~(0 as uint64) }, op: ADD1, want: Uint128_inner { hi: 1, lo: 0 } },
        struct { in: Uint128_inner, op: integer, want: Uint128_inner } { in: Uint128_inner { hi: ~(0 as uint64), lo: ~(0 as uint64) }, op: ADD1, want: Uint128_inner { hi: 0, lo: 0 } },
        struct { in: Uint128_inner, op: integer, want: Uint128_inner } { in: Uint128_inner { hi: 0, lo: 0 }, op: SUB1, want: Uint128_inner { hi: ~(0 as uint64), lo: ~(0 as uint64) } },
        struct { in: Uint128_inner, op: integer, want: Uint128_inner } { in: Uint128_inner { hi: 0, lo: 1 }, op: SUB1, want: Uint128_inner { hi: 0, lo: 0 } },
        struct { in: Uint128_inner, op: integer, want: Uint128_inner } { in: Uint128_inner { hi: 0, lo: 2 }, op: SUB1, want: Uint128_inner { hi: 0, lo: 1 } },
        struct { in: Uint128_inner, op: integer, want: Uint128_inner } { in: Uint128_inner { hi: 1, lo: 0 }, op: SUB1, want: Uint128_inner { hi: 0, lo: ~(0 as uint64) } },
        struct { in: Uint128_inner, op: integer, want: Uint128_inner } { in: Uint128_inner { hi: 1, lo: 1 }, op: SUB1, want: Uint128_inner { hi: 1, lo: 0 } }
    ]
    for tt in tests {
        let mutable got = Uint128_inner {}
        when tt.op is {
            ADD1 => {
                got = tt.in.add_one()
            }
            SUB1 => {
                got = tt.in.sub_one()
            }
            _ => {
                panic("bogus op")
            }
        }
        if got != tt.want {
            t.common.errorf("%v add %d = %v; want %v", tt.in, tt.op, got, tt.want)
        }
    }
}

export function test_bits_set_from(mutable t: &testing::T) {
    let tests: [struct { bit: uint8, want: Uint128_inner }] = [
        struct { bit: byte, want: Uint128_inner } { bit: 0, want: Uint128_inner { hi: ~(0 as uint64), lo: ~(0 as uint64) } },
        struct { bit: byte, want: Uint128_inner } { bit: 1, want: Uint128_inner { hi: ~(0 as uint64) >> 1, lo: ~(0 as uint64) } },
        struct { bit: byte, want: Uint128_inner } { bit: 63, want: Uint128_inner { hi: 1, lo: ~(0 as uint64) } },
        struct { bit: byte, want: Uint128_inner } { bit: 64, want: Uint128_inner { hi: 0, lo: ~(0 as uint64) } },
        struct { bit: byte, want: Uint128_inner } { bit: 65, want: Uint128_inner { hi: 0, lo: ~(0 as uint64) >> 1 } },
        struct { bit: byte, want: Uint128_inner } { bit: 127, want: Uint128_inner { hi: 0, lo: 1 } },
        struct { bit: byte, want: Uint128_inner } { bit: 128, want: Uint128_inner { hi: 0, lo: 0 } }
    ]
    for tt in tests {
        let zero = Uint128_inner {}
        let got = zero.bits_set_from(tt.bit)
        if got != tt.want {
            t.common.errorf("0.bitsSetFrom(%d) = %064b want %064b", tt.bit, got, tt.want)
        }
    }
}

export function test_bits_cleared_from(mutable t: &testing::T) {
    let tests: [struct { bit: uint8, want: Uint128_inner }] = [
        struct { bit: byte, want: Uint128_inner } { bit: 0, want: Uint128_inner { hi: 0, lo: 0 } },
        struct { bit: byte, want: Uint128_inner } { bit: 1, want: Uint128_inner { hi: 1 << 63, lo: 0 } },
        struct { bit: byte, want: Uint128_inner } { bit: 63, want: Uint128_inner { hi: ~(0 as uint64) & ~(1 as uint64), lo: 0 } },
        struct { bit: byte, want: Uint128_inner } { bit: 64, want: Uint128_inner { hi: ~(0 as uint64), lo: 0 } },
        struct { bit: byte, want: Uint128_inner } { bit: 65, want: Uint128_inner { hi: ~(0 as uint64), lo: 1 << 63 } },
        struct { bit: byte, want: Uint128_inner } { bit: 127, want: Uint128_inner { hi: ~(0 as uint64), lo: ~(0 as uint64) & ~(1 as uint64) } },
        struct { bit: byte, want: Uint128_inner } { bit: 128, want: Uint128_inner { hi: ~(0 as uint64), lo: ~(0 as uint64) } }
    ]
    for tt in tests {
        let ones = Uint128_inner { hi: ~(0 as uint64), lo: ~(0 as uint64) }
        let got = ones.bits_cleared_from(tt.bit)
        if got != tt.want {
            t.common.errorf("ones.bitsClearedFrom(%d) = %064b want %064b", tt.bit, got, tt.want)
        }
    }
}
