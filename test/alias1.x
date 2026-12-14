// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that dynamic interface checks treat byte=uint8
// and rune=int or rune=int32.

// X 0.0.1 — test/alias1.x
module main

function main() {
    let mutable x: any = nil
    x = 1 as byte
    when x is {
        uint8 => {
        }
        _ => {
            panic("byte != uint8")
        }
    }
    x = 2 as uint8
    when x is {
        byte => {
        }
        _ => {
            panic("uint8 != byte")
        }
    }
    let mutable rune32 = false
    x = 3 as character
    when x is {
        integer => {
        }
        int32 => {
            rune32 = true
        }
        _ => {
            panic("rune != int and rune != int32")
        }
    }
    if rune32 {
        x = 4 as int32
    } else {
        x = 5 as integer
    }
    when x is {
        character => {
        }
        _ => {
            panic("int (or int32) != rune")
        }
    }
}
