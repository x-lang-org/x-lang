// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/slices.x
module codegen

import unsafe

export function slice_clear(mutable s: [integer]) -> [integer] {
    for i in 0..<s.length() {
        s[i] = 0
    }
    return s
}

export function slice_clear_pointers(mutable s: [&integer]) -> [&integer] {
    for i in 0..<s.length() {
        s[i] = nil
    }
    return s
}

export function slice_extension_const(s: [integer]) -> [integer] {
    return s.extend(([integer])::with_length(1 << 2))
}

export function slice_extension_const_int64(s: [integer]) -> [integer] {
    return s.extend(([integer])::with_length((1 << 2) as int64))
}

export function slice_extension_const_uint64(s: [integer]) -> [integer] {
    return s.extend(([integer])::with_length((1 << 2) as uint64))
}

export function slice_extension_const_uint(s: [integer]) -> [integer] {
    return s.extend(([integer])::with_length((1 << 2) as uint))
}

// On ppc64x and loong64 continue to use memclrNoHeapPointers
// for sizes >= 512.
export function slice_extension_const512(s: [integer]) -> [integer] {
    return s.extend(([integer])::with_length(1 << 9))
}

export function slice_extension_pointer(s: [&integer], l: integer) -> [&integer] {
    return s.extend(([&integer])::with_length(l))
}

export function slice_extension_var(s: [byte], l: integer) -> [byte] {
    return s.extend(([byte])::with_length(l))
}

export function slice_extension_var_int64(s: [byte], l: int64) -> [byte] {
    return s.extend(([byte])::with_length(l))
}

export function slice_extension_var_uint64(s: [byte], l: uint64) -> [byte] {
    return s.extend(([byte])::with_length(l))
}

export function slice_extension_var_uint(s: [byte], l: uint) -> [byte] {
    return s.extend(([byte])::with_length(l))
}

export function slice_extension_int64(s: [integer], l64: int64) -> [integer] {
    return s.extend(([integer])::with_length(l64))
}

export function slice_make_copy_len(s: [integer]) -> [integer] {
    let a = ([integer])::with_length(s.length())
    a.copy_from(s)
    return a
}

export function slice_make_copy_len_ptr(s: [&integer]) -> [&integer] {
    let a = ([&integer])::with_length(s.length())
    a.copy_from(s)
    return a
}

export function slice_make_copy_const(s: [integer]) -> [integer] {
    let a = ([integer])::with_length(4)
    a.copy_from(s)
    return a
}

export function slice_make_copy_const_ptr(s: [&integer]) -> [&integer] {
    let a = ([&integer])::with_length(4)
    a.copy_from(s)
    return a
}

export function slice_make_copy_no_opt_no_deref(s: [&integer]) -> [&integer] {
    let mutable a = &([&integer])::zero()
    *a = ([&integer])::with_length(4)
    (*a).copy_from(s)
    return *a
}

export function slice_make_copy_no_opt_no_var(s: [&integer]) -> [&integer] {
    let mutable a = ([[&integer]])::with_length(1)
    a[0] = ([&integer])::with_length(4)
    a[0].copy_from(s)
    return a[0]
}

export function slice_make_copy_no_opt_blank(s: [&integer]) -> [&integer] {
    let a: [&integer] = nil
    _ = ([&integer])::with_length(4)
    a.copy_from(s)
    return a
}

export function slice_make_copy_no_opt_no_make(s: [&integer]) -> [&integer] {
    let a = *(&([&integer])::zero())
    a.copy_from(s)
    return a
}

export function slice_make_copy_no_opt_no_heap_alloc(s: [&integer]) -> integer {
    let a = ([&integer])::with_length(4)
    a.copy_from(s)
    return a.capacity()
}

export function slice_make_copy_no_opt_no_cap(s: [&integer]) -> [&integer] {
    let a = ([&integer])::with_capacity(4)
    a.copy_from(s)
    return a
}

export function slice_make_copy_no_opt_no_copy(s: [&integer]) -> [&integer] {
    let copy = function(x: [&integer], y: [&integer]) {
    }
    let a = ([&integer])::with_length(4)
    copy(a, s)
    return a
}

export function slice_make_copy_no_opt_wrong_order(s: [&integer]) -> [&integer] {
    let a = ([&integer])::with_length(4)
    s.copy_from(a)
    return a
}

export function slice_make_copy_no_opt_wrong_assign(mutable s: [&integer]) -> [&integer] {
    let a: [&integer] = nil
    s = ([&integer])::with_length(4)
    a.copy_from(s)
    return s
}

export function slice_make_copy_no_opt_copy_length(s: [&integer]) -> (integer, [&integer]) {
    let a = ([&integer])::with_length(4)
    let n = a.copy_from(s)
    return (n, a)
}

export function slice_make_copy_no_opt_self_copy(s: [&integer]) -> [&integer] {
    let a = ([&integer])::with_length(4)
    a.copy_from(a)
    return a
}

export function slice_make_copy_no_opt_target_reference(s: [&integer]) -> [&integer] {
    let a = ([&integer])::with_length(4)
    a.copy_from(s[..<a.length()])
    return a
}

export function slice_make_copy_no_opt_cap(s: [integer]) -> [integer] {
    let a = ([integer])::with_length_and_capacity(s.length(), 9)
    a.copy_from(s)
    return a
}

export function slice_make_copy_no_memmove_different_len(s: [integer]) -> [integer] {
    let a = ([integer])::with_length(s.length() - 1)
    a.copy_from(s)
    return a
}

export function slice_make_empty_pointer_to_zerobase() -> [integer] {
    return ([integer])::with_length(0)
}

// ---------------------- //
// Nil check of &s[0]   //
// ---------------------- //
// See issue 30366
export function slice_nil_check(mutable s: [integer]) {
    let p = &s[0]
    _ = *p
}

// ---------------------- //
// Init slice literal   //
// ---------------------- //
// See issue 21561
export function init_small_slice_literal() -> [integer] {
    return [42]
}

export function init_not_small_slice_literal() -> [integer] {
    return [
        42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42,
        42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42
    ]
}

export function slice_with_const_compare(a: [integer], b: integer) -> [integer] {
    let c: [integer] = [1, 2, 3, 4, 5]
    if b + a.length() < c.length() {
        return c[b..]
    }
    return a
}

export function slice_with_subtract_bound(a: [integer], b: integer) -> [integer] {
    return a[3 - b..]
}

export function slice_and_index(a: [integer], b: integer) -> integer {
    return a[b..][b]
}

export function slice1(p: &byte, i: integer) -> [byte] {
    return unsafe::slice(p, i)
}

export function slice0(p: &struct {}, i: integer) -> [struct {}] {
    return unsafe::slice(p, i)
}

export function slice_put(mutable a: [byte], c: uint8) -> [byte] {
    a[0] = c
    a = a[1..]
    a[0] = c
    a = a[1..]
    a[0] = c
    a = a[1..]
    return a
}

export function issue61730() {
    let mutable x: integer = 0
    _ = ([[&integer]; 5]) { [&x], nil, nil, nil, nil }
}
