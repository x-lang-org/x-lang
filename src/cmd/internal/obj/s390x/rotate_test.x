// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/s390x/rotate_test.go
module s390x

import testing

export function test_rotate_params_mask(mutable t: &testing::T) {
    let tests: [struct { start: uint8, end: uint8, amount: uint8, in_mask: uint64, out_mask: uint64 }] = [struct { start: byte, end: byte, amount: byte, in_mask: uint64, out_mask: uint64 } {
        start: 0,
        end: 63,
        amount: 0,
        in_mask: ~(0 as uint64),
        out_mask: ~(0 as uint64),
    }, struct { start: byte, end: byte, amount: byte, in_mask: uint64, out_mask: uint64 } {
        start: 1,
        end: 63,
        amount: 0,
        in_mask: ~(0 as uint64) >> 1,
        out_mask: ~(0 as uint64) >> 1,
    }, struct { start: byte, end: byte, amount: byte, in_mask: uint64, out_mask: uint64 } {
        start: 0,
        end: 62,
        amount: 0,
        in_mask: ~(1 as uint64),
        out_mask: ~(1 as uint64),
    }, struct { start: byte, end: byte, amount: byte, in_mask: uint64, out_mask: uint64 } {
        start: 1,
        end: 62,
        amount: 0,
        in_mask: ~(3 as uint64) >> 1,
        out_mask: ~(3 as uint64) >> 1,
    }, struct { start: byte, end: byte, amount: byte, in_mask: uint64, out_mask: uint64 } {
        start: 63,
        end: 0,
        amount: 0,
        in_mask: (1 << 63) | 1,
        out_mask: (1 << 63) | 1,
    }, struct { start: byte, end: byte, amount: byte, in_mask: uint64, out_mask: uint64 } {
        start: 62,
        end: 0,
        amount: 0,
        in_mask: (1 << 63) | 3,
        out_mask: (1 << 63) | 3,
    }, struct { start: byte, end: byte, amount: byte, in_mask: uint64, out_mask: uint64 } {
        start: 63,
        end: 1,
        amount: 0,
        in_mask: (3 << 62) | 1,
        out_mask: (3 << 62) | 1,
    }, struct { start: byte, end: byte, amount: byte, in_mask: uint64, out_mask: uint64 } {
        start: 62,
        end: 1,
        amount: 0,
        in_mask: (3 << 62) | 3,
        out_mask: (3 << 62) | 3,
    }, struct { start: byte, end: byte, amount: byte, in_mask: uint64, out_mask: uint64 } {
        start: 32,
        end: 63,
        amount: 32,
        in_mask: 0xffffffff00000000,
        out_mask: 0x00000000ffffffff,
    }, struct { start: byte, end: byte, amount: byte, in_mask: uint64, out_mask: uint64 } {
        start: 48,
        end: 15,
        amount: 16,
        in_mask: 0xffffffff00000000,
        out_mask: 0xffff00000000ffff,
    }, struct { start: byte, end: byte, amount: byte, in_mask: uint64, out_mask: uint64 } {
        start: 0,
        end: 7,
        amount: -8 & 63,
        in_mask: 0xff,
        out_mask: 0xff << 56,
    }]
    for (i, test) in tests {
        let r = new_rotate_params(test.start, test.end, test.amount)
        {
            let m = r.out_mask()
            if m != test.out_mask {
                t.common.errorf("out mask %v: want %#x, got %#x", i, test.out_mask, m)
            }
        }
        {
            let m = r.in_mask()
            if m != test.in_mask {
                t.common.errorf("in mask %v: want %#x, got %#x", i, test.in_mask, m)
            }
        }
    }
}

export function test_rotate_params_merge(mutable t: &testing::T) {
    let tests: [struct { src: RotateParams, mask: uint64, in: &RotateParams, out: &RotateParams }] = [struct { src: RotateParams, mask: uint64, in: &RotateParams, out: &RotateParams } {
        src: RotateParams { start: 48, end: 15, amount: 16 },
        mask: 0xffffffffffffffff,
        in: &RotateParams { start: 48, end: 15, amount: 16 },
        out: &RotateParams { start: 48, end: 15, amount: 16 },
    }, struct { src: RotateParams, mask: uint64, in: &RotateParams, out: &RotateParams } {
        src: RotateParams { start: 16, end: 47, amount: 0 },
        mask: 0x00000000ffffffff,
        in: &RotateParams { start: 32, end: 47, amount: 0 },
        out: &RotateParams { start: 32, end: 47, amount: 0 },
    }, struct { src: RotateParams, mask: uint64, in: &RotateParams, out: &RotateParams } {
        src: RotateParams { start: 16, end: 47, amount: 0 },
        mask: 0xffff00000000ffff,
        in: nil,
        out: nil,
    }, struct { src: RotateParams, mask: uint64, in: &RotateParams, out: &RotateParams } {
        src: RotateParams { start: 0, end: 63, amount: 0 },
        mask: 0xf7f0000000000000,
        in: nil,
        out: nil,
    }, struct { src: RotateParams, mask: uint64, in: &RotateParams, out: &RotateParams } {
        src: RotateParams { start: 0, end: 63, amount: 1 },
        mask: 0x000000000000ff00,
        in: &RotateParams { start: 47, end: 54, amount: 1 },
        out: &RotateParams { start: 48, end: 55, amount: 1 },
    }, struct { src: RotateParams, mask: uint64, in: &RotateParams, out: &RotateParams } {
        src: RotateParams { start: 32, end: 63, amount: 32 },
        mask: 0xffff00000000ffff,
        in: &RotateParams { start: 32, end: 47, amount: 32 },
        out: &RotateParams { start: 48, end: 63, amount: 32 },
    }, struct { src: RotateParams, mask: uint64, in: &RotateParams, out: &RotateParams } {
        src: RotateParams { start: 0, end: 31, amount: 32 },
        mask: 0x8000000000000000,
        in: nil,
        out: &RotateParams { start: 0, end: 0, amount: 32 },
    }, struct { src: RotateParams, mask: uint64, in: &RotateParams, out: &RotateParams } {
        src: RotateParams { start: 0, end: 31, amount: 32 },
        mask: 0x0000000080000000,
        in: &RotateParams { start: 0, end: 0, amount: 32 },
        out: nil,
    }]
    let eq = function(x: &RotateParams, y: &RotateParams) -> boolean {
        if x == nil and y == nil {
            return true
        }
        if x == nil or y == nil {
            return false
        }
        return *x == *y
    }
    for test in tests {
        {
            let r = test.src.in_merge(test.mask)
            if not eq(r, test.in) {
                t.common.errorf("%v merged with %#x (input): want %v, got %v", test.src, test.mask, test.in, r)
            }
        }
        {
            let r = test.src.out_merge(test.mask)
            if not eq(r, test.out) {
                t.common.errorf("%v merged with %#x (output): want %v, got %v", test.src, test.mask, test.out, r)
            }
        }
    }
}
