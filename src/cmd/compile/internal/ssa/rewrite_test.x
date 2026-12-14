// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewrite_test.go
module ssa

import cmd.compile.internal.rttype
import math
import math.rand
import reflect
import testing
import unsafe

//go:linkname test_move cmd/compile/internal/ssa.TestMove
// We generate memmove for copy(x[1:], x[:]), however we may change it to OpMove,
// because size is known. Check that OpMove is alias-safe, or we did call memmove.
export function test_move(mutable t: &testing::T) {
    let x = ([byte; 40]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40 }
    x[1..].copy_from(x[..])
    {
        let mutable i = 1
        while i < x.length() {
            if x[i] as integer != i {
                t.errorf("Memmove got converted to OpMove in alias-unsafe way. Got %d instead of %d in position %d", x[i] as integer, i, i + 1)
            }
            i += 1
        }
    }
}

//go:linkname test_move_small cmd/compile/internal/ssa.TestMoveSmall
export function test_move_small(mutable t: &testing::T) {
    let x = ([byte; 7]) { 1, 2, 3, 4, 5, 6, 7 }
    x[1..].copy_from(x[..])
    {
        let mutable i = 1
        while i < x.length() {
            if x[i] as integer != i {
                t.errorf("Memmove got converted to OpMove in alias-unsafe way. Got %d instead of %d in position %d", x[i] as integer, i, i + 1)
            }
            i += 1
        }
    }
}

//go:linkname test_sub_flags cmd/compile/internal/ssa.TestSubFlags
export function test_sub_flags(mutable t: &testing::T) {
    if not sub_flags32(0, 1).lt() {
        t.errorf("subFlags32(0,1).lt() returned false")
    }
    if not sub_flags32(0, 1).ult() {
        t.errorf("subFlags32(0,1).ult() returned false")
    }
}

//go:noinline
function unopt(f: (float) -> float, x: float32) -> float32 {
    return f(x as float) as float32
}

function differ(x: float32, y: float32) -> boolean {
    if x != x and y != y {
        return false
    }
    return math::float32bits(x) != math::float32bits(y)
}

//go:linkname test32bit_unary_inner cmd/compile/internal/ssa.test32bitUnary
function test32bit_unary_inner(mutable t: &testing::T, x: float32) {
    {
        let want = unopt(math::round, x)
        let got = math::round(x as float) as float32
        if differ(want, got) {
            t.errorf("Optimized 32-bit Round did not match, x=%f, want=%f, got=%f", x, want, got)
        }
    }
    {
        let want = unopt(math::round_to_even, x)
        let got = math::round_to_even(x as float) as float32
        if differ(want, got) {
            t.errorf("Optimized 32-bit RoundToEven did not match, x=%f, want=%f, got=%f", x, want, got)
        }
    }
    {
        let want = unopt(math::trunc, x)
        let got = math::trunc(x as float) as float32
        if differ(want, got) {
            t.errorf("Optimized 32-bit Trunc did not match, x=%f, want=%f, got=%f", x, want, got)
        }
    }
    {
        let want = unopt(math::ceil, x)
        let got = math::ceil(x as float) as float32
        if differ(want, got) {
            t.errorf("Optimized 32-bit Ceil did not match, x=%f, want=%f, got=%f", x, want, got)
        }
    }
    {
        let want = unopt(math::floor, x)
        let got = math::floor(x as float) as float32
        if differ(want, got) {
            t.errorf("Optimized 32-bit Floor did not match, x=%f, want=%f, got=%f", x, want, got)
        }
    }
    if x >= 0 {
        {
            let want = unopt(math::sqrt, x)
            let got = math::sqrt(x as float) as float32
            if differ(want, got) {
                t.errorf("Optimized 32-bit Sqrt did not match, x=%f, want=%f, got=%f", x, want, got)
            }
        }
    }
    {
        let want = unopt(math::abs, x)
        let got = math::abs(x as float) as float32
        if differ(want, got) {
            t.errorf("Optimized 32-bit Abs did not match, x=%f, want=%f, got=%f", x, want, got)
        }
    }
}

let mutable zero: float32

//go:linkname test32bit_unary cmd/compile/internal/ssa.Test32bitUnary
export function test32bit_unary(t: &testing::T) {
    test32bit_unary_inner(t, -1.5)
    test32bit_unary_inner(t, -0.5)
    test32bit_unary_inner(t, 0.5)
    test32bit_unary_inner(t, 1.5)
    test32bit_unary_inner(t, -1.4)
    test32bit_unary_inner(t, -0.4)
    test32bit_unary_inner(t, 0.4)
    test32bit_unary_inner(t, 1.4)
    test32bit_unary_inner(t, -1.6)
    test32bit_unary_inner(t, -0.6)
    test32bit_unary_inner(t, 0.6)
    test32bit_unary_inner(t, 1.6)
    test32bit_unary_inner(t, 1 / (-1 / zero))
    let mutable rnd = rand::new(rand::new_source(0))
    {
        let mutable i = 0 as uint32
        while i <= 1 << 20 {
            test32bit_unary_inner(t, math::float32frombits(math::float32bits(math::MAX_FLOAT32) - i))
            test32bit_unary_inner(t, (i as float32) + 1.5)
            test32bit_unary_inner(t, math::float32frombits(rnd.uint32()))
            i += 1
        }
    }
}

//go:linkname test_is_ppc64_word_rotate_mask cmd/compile/internal/ssa.TestIsPPC64WordRotateMask
export function test_is_ppc64_word_rotate_mask(mutable t: &testing::T) {
    let tests: [struct { input: int64, expected: boolean }] = [
        struct { input: int64, expected: boolean } { input: 0x00000001, expected: true },
        struct { input: int64, expected: boolean } { input: 0x80000001, expected: true },
        struct { input: int64, expected: boolean } { input: 0x80010001, expected: false },
        struct { input: int64, expected: boolean } { input: 0xFFFFFFFA, expected: false },
        struct { input: int64, expected: boolean } { input: 0xF0F0F0F0, expected: false },
        struct { input: int64, expected: boolean } { input: 0xFFFFFFFD, expected: true },
        struct { input: int64, expected: boolean } { input: 0x80000000, expected: true },
        struct { input: int64, expected: boolean } { input: 0x00000000, expected: false },
        struct { input: int64, expected: boolean } { input: 0xFFFFFFFF, expected: true },
        struct { input: int64, expected: boolean } { input: 0x0000FFFF, expected: true },
        struct { input: int64, expected: boolean } { input: 0xFF0000FF, expected: true },
        struct { input: int64, expected: boolean } { input: 0x00FFFF00, expected: true }
    ]
    for v in tests {
        if v.expected != is_ppc64_word_rotate_mask(v.input) {
            t.errorf("isPPC64WordRotateMask(0x%x) failed", v.input)
        }
    }
}

//go:linkname test_encode_decode_ppc64_word_rotate_mask cmd/compile/internal/ssa.TestEncodeDecodePPC64WordRotateMask
export function test_encode_decode_ppc64_word_rotate_mask(mutable t: &testing::T) {
    let tests: [struct { rotate: int64, mask: uint64, nbits: int64, mb: int64, me: int64, encoded: int64 }] = [struct { rotate: int64, mask: uint64, nbits: int64, mb: int64, me: int64, encoded: int64 } {
        rotate: 1,
        mask: 0x00000001,
        nbits: 32,
        mb: 31,
        me: 31,
        encoded: 0x20011f20,
    }, struct { rotate: int64, mask: uint64, nbits: int64, mb: int64, me: int64, encoded: int64 } {
        rotate: 2,
        mask: 0x80000001,
        nbits: 32,
        mb: 31,
        me: 0,
        encoded: 0x20021f01,
    }, struct { rotate: int64, mask: uint64, nbits: int64, mb: int64, me: int64, encoded: int64 } {
        rotate: 3,
        mask: 0xFFFFFFFD,
        nbits: 32,
        mb: 31,
        me: 29,
        encoded: 0x20031f1e,
    }, struct { rotate: int64, mask: uint64, nbits: int64, mb: int64, me: int64, encoded: int64 } {
        rotate: 4,
        mask: 0x80000000,
        nbits: 32,
        mb: 0,
        me: 0,
        encoded: 0x20040001,
    }, struct { rotate: int64, mask: uint64, nbits: int64, mb: int64, me: int64, encoded: int64 } {
        rotate: 5,
        mask: 0xFFFFFFFF,
        nbits: 32,
        mb: 0,
        me: 31,
        encoded: 0x20050020,
    }, struct { rotate: int64, mask: uint64, nbits: int64, mb: int64, me: int64, encoded: int64 } {
        rotate: 6,
        mask: 0x0000FFFF,
        nbits: 32,
        mb: 16,
        me: 31,
        encoded: 0x20061020,
    }, struct { rotate: int64, mask: uint64, nbits: int64, mb: int64, me: int64, encoded: int64 } {
        rotate: 7,
        mask: 0xFF0000FF,
        nbits: 32,
        mb: 24,
        me: 7,
        encoded: 0x20071808,
    }, struct { rotate: int64, mask: uint64, nbits: int64, mb: int64, me: int64, encoded: int64 } {
        rotate: 8,
        mask: 0x00FFFF00,
        nbits: 32,
        mb: 8,
        me: 23,
        encoded: 0x20080818,
    }, struct { rotate: int64, mask: uint64, nbits: int64, mb: int64, me: int64, encoded: int64 } {
        rotate: 9,
        mask: 0x0000000000FFFF00,
        nbits: 64,
        mb: 40,
        me: 55,
        encoded: 0x40092838,
    }, struct { rotate: int64, mask: uint64, nbits: int64, mb: int64, me: int64, encoded: int64 } {
        rotate: 10,
        mask: 0xFFFF000000000000,
        nbits: 64,
        mb: 0,
        me: 15,
        encoded: 0x400A0010,
    }, struct { rotate: int64, mask: uint64, nbits: int64, mb: int64, me: int64, encoded: int64 } {
        rotate: 10,
        mask: 0xFFFF000000000001,
        nbits: 64,
        mb: 63,
        me: 15,
        encoded: 0x400A3f10,
    }]
    for (i, v) in tests {
        let result = encode_ppc64_rotate_mask(v.rotate, v.mask as int64, v.nbits)
        if result != v.encoded {
            t.errorf("encodePPC64RotateMask(%d,0x%x,%d) = 0x%x, expected 0x%x", v.rotate, v.mask, v.nbits, result, v.encoded)
        }
        let (rotate, mb, me, mask) = decode_ppc64_rotate_mask(result)
        if rotate != v.rotate or mb != v.mb or me != v.me or mask != v.mask {
            t.errorf("DecodePPC64Failure(Test %d) got (%d, %d, %d, %x) expected (%d, %d, %d, %x)", i, rotate, mb, me, mask, v.rotate, v.mb, v.me, v.mask)
        }
    }
}

//go:linkname test_merge_ppc64_clrlsldi_srw cmd/compile/internal/ssa.TestMergePPC64ClrlsldiSrw
export function test_merge_ppc64_clrlsldi_srw(mutable t: &testing::T) {
    let tests: [struct { clrlsldi: int32, srw: int64, valid: boolean, rotate: int64, mask: uint64 }] = [struct { clrlsldi: int32, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        clrlsldi: new_ppc64_shift_aux_int(4, 56, 63, 64),
        srw: 4,
        valid: true,
        rotate: 0,
        mask: 0xFF0,
    }, struct { clrlsldi: int32, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        clrlsldi: new_ppc64_shift_aux_int(4, 48, 63, 64),
        srw: 4,
        valid: true,
        rotate: 0,
        mask: 0xFFFF0,
    }, struct { clrlsldi: int32, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        clrlsldi: new_ppc64_shift_aux_int(17, 48, 63, 64),
        srw: 4,
        valid: false,
        rotate: 0,
        mask: 0,
    }, struct { clrlsldi: int32, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        clrlsldi: new_ppc64_shift_aux_int(16, 48, 63, 64),
        srw: 4,
        valid: true,
        rotate: 12,
        mask: 0xFFFF0000,
    }, struct { clrlsldi: int32, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        clrlsldi: new_ppc64_shift_aux_int(17, 48, 63, 64),
        srw: 32,
        valid: false,
        rotate: 0,
        mask: 0,
    }]
    for (i, v) in tests {
        let result = merge_ppc64_clrlsldi_srw(v.clrlsldi as int64, v.srw)
        if v.valid and result == 0 {
            t.errorf("mergePPC64ClrlsldiSrw(Test %d) did not merge", i)
        } else if not v.valid and result != 0 {
            t.errorf("mergePPC64ClrlsldiSrw(Test %d) should return 0", i)
        } else {
            {
                let (r, _, _, m) = decode_ppc64_rotate_mask(result)
                if v.rotate != r or v.mask != m {
                    t.errorf("mergePPC64ClrlsldiSrw(Test %d) got (%d,0x%x) expected (%d,0x%x)", i, r, m, v.rotate, v.mask)
                }
            }
        }
    }
}

//go:linkname test_merge_ppc64_clrlsldi_rlwinm cmd/compile/internal/ssa.TestMergePPC64ClrlsldiRlwinm
export function test_merge_ppc64_clrlsldi_rlwinm(mutable t: &testing::T) {
    let tests: [struct { clrlsldi: int32, rlwinm: int64, valid: boolean, rotate: int64, mask: uint64 }] = [struct { clrlsldi: int32, rlwinm: int64, valid: boolean, rotate: int64, mask: uint64 } {
        clrlsldi: new_ppc64_shift_aux_int(4, 56, 63, 64),
        rlwinm: encode_ppc64_rotate_mask(4, 0xFF00, 32),
        valid: false,
        rotate: 0,
        mask: 0,
    }, struct { clrlsldi: int32, rlwinm: int64, valid: boolean, rotate: int64, mask: uint64 } {
        clrlsldi: new_ppc64_shift_aux_int(4, 56, 63, 64),
        rlwinm: encode_ppc64_rotate_mask(28, 0x0FFFFFFF, 32),
        valid: true,
        rotate: 0,
        mask: 0xFF0,
    }, struct { clrlsldi: int32, rlwinm: int64, valid: boolean, rotate: int64, mask: uint64 } {
        clrlsldi: new_ppc64_shift_aux_int(4, 48, 63, 64),
        rlwinm: encode_ppc64_rotate_mask(28, 0xFFFF, 32),
        valid: true,
        rotate: 0,
        mask: 0xFFFF0,
    }, struct { clrlsldi: int32, rlwinm: int64, valid: boolean, rotate: int64, mask: uint64 } {
        clrlsldi: new_ppc64_shift_aux_int(17, 48, 63, 64),
        rlwinm: encode_ppc64_rotate_mask(28, 0xFFFF, 32),
        valid: false,
        rotate: 0,
        mask: 0,
    }, struct { clrlsldi: int32, rlwinm: int64, valid: boolean, rotate: int64, mask: uint64 } {
        clrlsldi: new_ppc64_shift_aux_int(16, 48, 63, 64),
        rlwinm: encode_ppc64_rotate_mask(28, 0xFFFF, 32),
        valid: true,
        rotate: 12,
        mask: 0xFFFF0000,
    }, struct { clrlsldi: int32, rlwinm: int64, valid: boolean, rotate: int64, mask: uint64 } {
        clrlsldi: new_ppc64_shift_aux_int(16, 48, 63, 64),
        rlwinm: encode_ppc64_rotate_mask(28, 0xF000FFFF, 32),
        valid: true,
        rotate: 12,
        mask: 0xFFFF0000,
    }]
    for (i, v) in tests {
        let result = merge_ppc64_clrlsldi_rlwinm(v.clrlsldi, v.rlwinm)
        if v.valid and result == 0 {
            t.errorf("mergePPC64ClrlsldiRlwinm(Test %d) did not merge", i)
        } else if not v.valid and result != 0 {
            t.errorf("mergePPC64ClrlsldiRlwinm(Test %d) should return 0", i)
        } else {
            {
                let (r, _, _, m) = decode_ppc64_rotate_mask(result)
                if v.rotate != r or v.mask != m {
                    t.errorf("mergePPC64ClrlsldiRlwinm(Test %d) got (%d,0x%x) expected (%d,0x%x)", i, r, m, v.rotate, v.mask)
                }
            }
        }
    }
}

//go:linkname test_merge_ppc64_sldi_srw cmd/compile/internal/ssa.TestMergePPC64SldiSrw
export function test_merge_ppc64_sldi_srw(mutable t: &testing::T) {
    let tests: [struct { sld: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 }] = [struct { sld: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        sld: 4,
        srw: 4,
        valid: true,
        rotate: 0,
        mask: 0xFFFFFFF0,
    }, struct { sld: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        sld: 4,
        srw: 8,
        valid: true,
        rotate: 28,
        mask: 0x0FFFFFF0,
    }, struct { sld: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        sld: 0,
        srw: 0,
        valid: true,
        rotate: 0,
        mask: 0xFFFFFFFF,
    }, struct { sld: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        sld: 8,
        srw: 4,
        valid: false,
        rotate: 0,
        mask: 0,
    }, struct { sld: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        sld: 0,
        srw: 32,
        valid: false,
        rotate: 0,
        mask: 0,
    }, struct { sld: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        sld: 0,
        srw: 31,
        valid: true,
        rotate: 1,
        mask: 0x1,
    }, struct { sld: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        sld: 31,
        srw: 31,
        valid: true,
        rotate: 0,
        mask: 0x80000000,
    }, struct { sld: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        sld: 32,
        srw: 32,
        valid: false,
        rotate: 0,
        mask: 0,
    }]
    for (i, v) in tests {
        let result = merge_ppc64_sldi_srw(v.sld, v.srw)
        if v.valid and result == 0 {
            t.errorf("mergePPC64SldiSrw(Test %d) did not merge", i)
        } else if not v.valid and result != 0 {
            t.errorf("mergePPC64SldiSrw(Test %d) should return 0", i)
        } else {
            {
                let (r, _, _, m) = decode_ppc64_rotate_mask(result)
                if v.rotate != r or v.mask != m {
                    t.errorf("mergePPC64SldiSrw(Test %d) got (%d,0x%x) expected (%d,0x%x)", i, r, m, v.rotate, v.mask)
                }
            }
        }
    }
}

//go:linkname test_merge_ppc64_and_srwi cmd/compile/internal/ssa.TestMergePPC64AndSrwi
export function test_merge_ppc64_and_srwi(mutable t: &testing::T) {
    let tests: [struct { and: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 }] = [struct { and: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        and: 0x000000FF,
        srw: 8,
        valid: true,
        rotate: 24,
        mask: 0xFF,
    }, struct { and: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        and: 0xF00000FF,
        srw: 8,
        valid: true,
        rotate: 24,
        mask: 0xFF,
    }, struct { and: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        and: 0x0F0000FF,
        srw: 4,
        valid: false,
        rotate: 0,
        mask: 0,
    }, struct { and: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        and: 0x00000000,
        srw: 4,
        valid: false,
        rotate: 0,
        mask: 0,
    }, struct { and: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        and: 0xF0000000,
        srw: 4,
        valid: false,
        rotate: 0,
        mask: 0,
    }, struct { and: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        and: 0xF0000000,
        srw: 32,
        valid: false,
        rotate: 0,
        mask: 0,
    }, struct { and: int64, srw: int64, valid: boolean, rotate: int64, mask: uint64 } {
        and: 0xFFFFFFFF,
        srw: 0,
        valid: true,
        rotate: 0,
        mask: 0xFFFFFFFF,
    }]
    for (i, v) in tests {
        let result = merge_ppc64_and_srwi(v.and, v.srw)
        if v.valid and result == 0 {
            t.errorf("mergePPC64AndSrwi(Test %d) did not merge", i)
        } else if not v.valid and result != 0 {
            t.errorf("mergePPC64AndSrwi(Test %d) should return 0", i)
        } else {
            {
                let (r, _, _, m) = decode_ppc64_rotate_mask(result)
                if v.rotate != r or v.mask != m {
                    t.errorf("mergePPC64AndSrwi(Test %d) got (%d,0x%x) expected (%d,0x%x)", i, r, m, v.rotate, v.mask)
                }
            }
        }
    }
}

//go:linkname test_disjoint_types cmd/compile/internal/ssa.TestDisjointTypes
export function test_disjoint_types(mutable t: &testing::T) {
    let tests: [struct { v1: any, v2: any, expected: boolean }] = [
        struct { v1: any, v2: any, expected: boolean } { v1: &int8::zero(), v2: &int8::zero(), expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &int8::zero(), v2: &float32::zero(), expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &int8::zero(), v2: &(&int8)::zero(), expected: true },
        struct { v1: any, v2: any, expected: boolean } { v1: &(&int8)::zero(), v2: &(&float32)::zero(), expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &(&int8)::zero(), v2: &Channel<int8>::zero(), expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &(&&int8)::zero(), v2: &(&int8)::zero(), expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &(&&&int8)::zero(), v2: &(&&int8)::zero(), expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &int8::zero(), v2: &Channel<int8>::zero(), expected: true },
        struct { v1: any, v2: any, expected: boolean } { v1: &integer::zero(), v2: nil as unsafe::Pointer, expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &byte::zero(), v2: &string::zero(), expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &integer::zero(), v2: &string::zero(), expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &(&int8)::zero(), v2: &struct { a: integer, b: integer } {}, expected: true },
        struct { v1: any, v2: any, expected: boolean } { v1: &(&int8)::zero(), v2: &struct { a: &integer, b: integer } {}, expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &(&int8)::zero(), v2: &struct { a: integer, b: &integer } {}, expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &(&byte)::zero(), v2: &string::zero(), expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &integer::zero(), v2: &struct { a: integer, b: &integer } {}, expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &float::zero(), v2: &complex64::zero(), expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &(&byte)::zero(), v2: &([byte])::zero(), expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &integer::zero(), v2: &([byte])::zero(), expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &integer::zero(), v2: &([&byte; 2])::zero(), expected: false },
        struct { v1: any, v2: any, expected: boolean } { v1: &([integer; 2])::zero(), v2: &(&byte)::zero(), expected: true }
    ]
    for tst in tests {
        let mutable t1 = rttype::from_reflect(reflect::type_of(tst.v1))
        let mutable t2 = rttype::from_reflect(reflect::type_of(tst.v2))
        let result = disjoint_types(t1, t2)
        if result != tst.expected {
            t.errorf("disjointTypes(%s, %s) got %t expected %t", t1.string(), t2.string(), result, tst.expected)
        }
    }
}

//go:noinline
function foo(mutable p1: &int64, mutable p2: &float) -> int64 {
    *p1 = 10
    *p2 = 0
    return *p1
}

//go:linkname test_disjoint_types_run cmd/compile/internal/ssa.TestDisjointTypesRun
export function test_disjoint_types_run(mutable t: &testing::T) {
    let mutable f = 0 as float
    let i = (&f) as unsafe::Pointer as &int64
    let r = foo(i, &f)
    if r != 0 {
        t.errorf("disjointTypes gives an incorrect answer that leads to an incorrect optimization.")
    }
}

//go:linkname test_modular_multiplicative_inverse cmd/compile/internal/ssa.TestModularMultiplicativeInverse
export function test_modular_multiplicative_inverse(mutable t: &testing::T) {
    t.parallel()
    // We've got 63 bits of phase space for the Multiplier
    // Needless to say this is too much to bruteforce here.
    // I've randomly picked a range of 1<<24 because it runs in 0.03s on my machine which isn't too slow.
    // We test both sides of the wrapping point (0 and math.MaxUint64) since we need to test something and it's a usual place to have bugs.
    const HALF_RANGE = 1 << 23
    {
        let mutable i = -(HALF_RANGE as int64) - 1
        while i < HALF_RANGE {
            let mmi = modular_multiplicative_inverse(i as uint64)
            if (i as uint64) * mmi != 1 {
                t.errorf("%d * modularMultiplicativeInverse(%d) != 1; modularMultiplicativeInverse(%d) == %d", i, i, i, mmi)
            }
            i += 2
        }
    }
}
