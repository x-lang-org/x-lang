// errorcheck -0 -m -l
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue16241.x
module foo

import sync.atomic

export function add_int32(x: &int32) {
    atomic::add_int32(x, 42)
}

export function add_uint32(x: &uint32) {
    atomic::add_uint32(x, 42)
}

export function add_uintptr(x: &uintptr) {
    atomic::add_uintptr(x, 42)
}

export function and_int32(x: &int32) {
    atomic::and_int32(x, 42)
}

export function and_uint32(x: &uint32) {
    atomic::and_uint32(x, 42)
}

export function and_uintptr(x: &uintptr) {
    atomic::and_uintptr(x, 42)
}

export function compare_and_swap_int32(x: &int32) {
    atomic::compare_and_swap_int32(x, 42, 42)
}

export function compare_and_swap_uint32(x: &uint32) {
    atomic::compare_and_swap_uint32(x, 42, 42)
}

export function compare_and_swap_uintptr(x: &uintptr) {
    atomic::compare_and_swap_uintptr(x, 42, 42)
}

export function load_int32(x: &int32) {
    atomic::load_int32(x)
}

export function load_uint32(x: &uint32) {
    atomic::load_uint32(x)
}

export function load_uintptr(x: &uintptr) {
    atomic::load_uintptr(x)
}

export function or_int32(x: &int32) {
    atomic::or_int32(x, 42)
}

export function or_uint32(x: &uint32) {
    atomic::or_uint32(x, 42)
}

export function or_uintptr(x: &uintptr) {
    atomic::or_uintptr(x, 42)
}

export function store_int32(x: &int32) {
    atomic::store_int32(x, 42)
}

export function store_uint32(x: &uint32) {
    atomic::store_uint32(x, 42)
}

export function store_uintptr(x: &uintptr) {
    atomic::store_uintptr(x, 42)
}

export function swap_int32(x: &int32) {
    atomic::swap_int32(x, 42)
}

export function swap_uint32(x: &uint32) {
    atomic::swap_uint32(x, 42)
}

export function swap_uintptr(x: &uintptr) {
    atomic::swap_uintptr(x, 42)
}
