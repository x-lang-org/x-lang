// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue29220.x
module main

function ascii(r: character) -> character {
    when {
        97 <= r and r <= 122 => {
            return r - 32
        }
        65 <= r and r <= 90 => {
            return r + 32
        }
        _ => {
            return r
        }
    }
}

function main() {
    let nome_objeto = "ABE1FK21"
    println(nome_objeto[1..<4] as string)
    println(ascii(nome_objeto[4] as character) >= 48 and ascii(nome_objeto[4] as character) <= 57)
    println(nome_objeto[5] as string)
    println(nome_objeto[6..<10] as string)
}
