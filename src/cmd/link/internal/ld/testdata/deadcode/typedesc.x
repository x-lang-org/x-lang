// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Test that a live variable doesn't bring its type
// descriptor live.

module main

export type T = [string; 10]

let mutable t: T

function main() {
    println(t[8])
}
