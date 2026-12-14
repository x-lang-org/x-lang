//x:build !(386 || arm || mips || mipsle)
// errorcheck -0 -m -l
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue16241_64.x
module foo

import sync.atomic

export function add_int64(x: &int64) {
    atomic::add_int64(x, 42)
}

export function add_uint64(x: &uint64) {
    atomic::add_uint64(x, 42)
}

export function and_int64(x: &int64) {
    atomic::and_int64(x, 42)
}

export function and_uint64(x: &uint64) {
    atomic::and_uint64(x, 42)
}

export function compare_and_swap_int64(x: &int64) {
    atomic::compare_and_swap_int64(x, 42, 42)
}

export function compare_and_swap_uint64(x: &uint64) {
    atomic::compare_and_swap_uint64(x, 42, 42)
}

export function load_int64(x: &int64) {
    atomic::load_int64(x)
}

export function load_uint64(x: &uint64) {
    atomic::load_uint64(x)
}

export function or_int64(x: &int64) {
    atomic::or_int64(x, 42)
}

export function or_uint64(x: &uint64) {
    atomic::or_uint64(x, 42)
}

export function store_int64(x: &int64) {
    atomic::store_int64(x, 42)
}

export function store_uint64(x: &uint64) {
    atomic::store_uint64(x, 42)
}

export function swap_int64(x: &int64) {
    atomic::swap_int64(x, 42)
}

export function swap_uint64(x: &uint64) {
    atomic::swap_uint64(x, 42)
}
