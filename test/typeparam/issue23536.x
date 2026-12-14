// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test case where a slice of a user-defined byte type (not uint8 or byte) is
// converted to a string.  Same for slice of runes.

// X 0.0.1 — test/typeparam/issue23536.x
module main

export type MyByte = byte

export type MyRune = character

function f<T: [MyByte]>(x: T) -> string {
    return x as string
}

function g<T: [MyRune]>(x: T) -> string {
    return x as string
}

function main() {
    let y: [MyByte] = nil
    _ = f(y)
    _ = y as string
    let z: [MyRune] = nil
    _ = g(z)
    _ = z as string
}
