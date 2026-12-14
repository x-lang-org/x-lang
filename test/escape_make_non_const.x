// errorcheck -0 -m
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/escape_make_non_const.x
module escape

const GLOBAL_CONST_SIZE = 128

let global_var_size = 128

//x:noinline
function test_slices() {
    {
        let size = 128
        _ = ([byte])::with_length(size)
    }
    {
        let s = 128
        let size = s
        _ = ([byte])::with_length(size)
    }
    {
        let size = 128
        _ = ([byte])::with_length(size)
    }
    {
        let s = 128
        let size = s
        _ = ([byte])::with_length(size)
    }
    {
        let s1 = 128
        let s2 = 256
        _ = ([byte])::with_length_and_capacity(s2, s1)
    }
    alloc_len(256)
    alloc_cap(256)
    _ = new_t(256)
    {
        let size = GLOBAL_CONST_SIZE
        _ = ([byte])::with_length(size)
    }
    alloc_len(GLOBAL_CONST_SIZE)
    alloc_cap(GLOBAL_CONST_SIZE)
    _ = new_t(GLOBAL_CONST_SIZE)
    {
        let c = 128
        let s = 256
        _ = ([byte])::with_length_and_capacity(s, c)
    }
    {
        let s = 256
        _ = ([byte])::with_length_and_capacity(s, GLOBAL_CONST_SIZE)
    }
    {
        _ = ([byte])::with_length(global_var_size)
        _ = ([byte])::with_length_and_capacity(global_var_size, GLOBAL_CONST_SIZE)
    }
}

function alloc_len(l: integer) -> [byte] {
    return ([byte])::with_length(l)
}

function alloc_cap(l: integer) -> [byte] {
    return ([byte])::with_capacity(l)
}

struct T {
    s: [byte],
}

function new_t(l: integer) -> T {
    return T { s: ([byte])::with_length(l) }
}

//x:noinline
function test_maps() {
    let size = 128
    _ = ({string: integer})::with_capacity(size)
    _ = alloc_map_len(128)
    _ = new_m(128)
}

function alloc_map_len(l: integer) -> {string: integer} {
    return ({string: integer})::with_capacity(l)
}

struct M {
    m: {string: integer},
}

function new_m(l: integer) -> M {
    return M { m: ({string: integer})::with_capacity(l) }
}

//x:noinline
function test_len_of_slice_lit() {
    let ints = [0, 1, 2, 3, 4, 5]
    _ = ([integer])::with_length(ints.length())
    _ = alloc_len_of(ints)
    _ = ([integer])::with_length_and_capacity(2, ints.length())
    _ = ([integer])::with_length_and_capacity(ints.length(), 2)
    _ = ([integer])::with_length_and_capacity(10, ints.length())
}

function alloc_len_of(s: [integer]) -> [integer] {
    return ([integer])::with_length(s.length())
}
