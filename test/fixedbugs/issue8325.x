// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8325: corrupted byte operations during optimization
// pass.

// X 0.0.1 — test/fixedbugs/issue8325.x
module main

const ALPHANUM = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"

function main() {
    let mutable bytes: [byte] = [10, 20, 30, 40, 50]
    for (i, b) in bytes {
        bytes[i] = ALPHANUM[b % (ALPHANUM.length() as byte)]
    }
    for b in bytes {
        when {
            '0' <= b and b <= '9' | 'A' <= b and b <= 'Z' => {
            }
            _ => {
                println("found a bad character", b as string)
                panic("BUG")
            }
        }
    }
}
