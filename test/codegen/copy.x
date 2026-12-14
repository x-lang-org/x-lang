// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/copy.x
module codegen

import runtime

function movesmall4() {
    let x = ([byte; 4]) { 1, 2, 3, 4 }
    x[1..].copy_from(x[..])
}

function movesmall7() {
    let x = ([byte; 7]) { 1, 2, 3, 4, 5, 6, 7 }
    x[1..].copy_from(x[..])
}

function movesmall16() {
    let x = ([byte; 16]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 }
    x[1..].copy_from(x[..])
}

let mutable x: [byte; 256]

function move_disjoint_stack32() {
    let mutable s: [byte; 32] = ([byte; 32])::zero()
    s[..].copy_from(x[..<32])
    runtime::keep_alive(&s)
}

function move_disjoint_stack64() {
    let mutable s: [byte; 96] = ([byte; 96])::zero()
    s[..].copy_from(x[..<96])
    runtime::keep_alive(&s)
}

function move_disjoint_stack() {
    let mutable s: [byte; 256] = ([byte; 256])::zero()
    s[..].copy_from(x[..])
    runtime::keep_alive(&s)
}

function move_disjoint_arg(b: &[byte; 256]) {
    let mutable s: [byte; 256] = ([byte; 256])::zero()
    s[..].copy_from(b[..])
    runtime::keep_alive(&s)
}

function move_disjoint_no_overlap(a: &[byte; 256]) {
    a[..].copy_from(a[128..])
}

function move_arch_lowering1(b: [byte], x: &[byte; 1]) {
    _ = b[1]
    b.copy_from(x[..])
}

function move_arch_lowering2(b: [byte], x: &[byte; 2]) {
    _ = b[2]
    b.copy_from(x[..])
}

function move_arch_lowering4(b: [byte], x: &[byte; 4]) {
    _ = b[4]
    b.copy_from(x[..])
}

function move_arch_lowering8(b: [byte], x: &[byte; 8]) {
    _ = b[8]
    b.copy_from(x[..])
}

function move_arch_lowering16(b: [byte], x: &[byte; 16]) {
    _ = b[16]
    b.copy_from(x[..])
}

function ptr_equal() {
    x[..].copy_from(x[..])
}

function ptr_one_offset() {
    x[1..].copy_from(x[..])
}

function ptr_both_offset() {
    x[1..].copy_from(x[2..])
}

// Verify #62698 on PPC64.
function no_mask_on_copy(a: [integer], s: string, x: integer) -> integer {
    return a[x & ~(nil as [byte]).copy_from(s)]
}
