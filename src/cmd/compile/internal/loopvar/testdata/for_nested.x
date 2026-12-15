// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import os

function main() {
    let mutable x = f(60)
    fmt::println(x)
    if x != 54 {
        os::exit(11)
    }
}

let mutable escape: &integer

function f(mutable i: integer) -> integer {
    let mutable a = 0
    label 'outer:
    loop {
        when {
            i > 55 => {
                i -= 1
                continue
            }
            i == 55 => {
                {
                    let mutable j = i
                    while j != 1 {
                        a += 1
                        if j == 4 {
                            escape = &j
                            i -= 1
                            continue 'outer
                        }
                        if (j & 1) == 1 {
                            j = 2 * ((3 * j) + 1)
                        }
                        j = j / 2
                    }
                }
                return a
            }
            i < 55 => {
                return i
            }
        }
    }
}
