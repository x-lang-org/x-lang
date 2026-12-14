// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15572.dir/a.x
module a

export struct T {}

export function f() -> [T] {
    return [T {}]
}

export function fi() -> [T] {
    return [T {}]
}

export function fp() -> [&T] {
    return [&T {}]
}

export function fip() -> [&T] {
    return [&T {}]
}

export function gp() -> {integer: &T} {
    return { 0: &T {} }
}

export function gip() -> {integer: &T} {
    return { 0: &T {} }
}

export function hp() -> {&T: integer} {
    return { &T {}: 0 }
}

export function hip() -> {&T: integer} {
    return { &T {}: 0 }
}
