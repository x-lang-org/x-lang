// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test simple switch.

// X 0.0.1 — test/ken/simpswitch.x
module main

function main() {
    let mutable r = ""
    let a = 3
    {
        let mutable i = 0
        while i < 10 {
            when i is {
                5 => {
                    r += "five"
                }
                a | 7 => {
                    r += "a"
                }
                _ => {
                    r += (i + '0') as string
                }
            }
            r += "out" + ((i + '0') as string)
            i = i + 1
        }
    }
    if r != "0out01out12out2aout34out4fiveout56out6aout78out89out9" {
        panic(r)
    }
}
