// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import os

let mutable is_: [() -> integer]

function main() {
    let mutable sum = 0
    {
        let mutable i = 0
        while i < 10 {
            {
                let mutable j = 0
                while j < 10 {
                    if i == j {
                        j += 1
                        continue
                    }
                    sum += 1
                    j += 1
                }
            }
            if (i & 1) == 0 {
                is_ = is_.appending(function() -> integer {
                    if (i % 17) == 15 {
                        i += 1
                    }
                    return i
                })
            }
            i += 1
        }
    }
    let mutable bug = false
    if sum != (100 - 10) {
        fmt::printf("wrong sum, expected %d, saw %d\n", 90, sum)
        bug = true
    }
    sum = 0
    for f_1 in is_ {
        sum += f_1()
    }
    if sum != (((2 + 4) + 6) + 8) {
        fmt::printf("wrong sum, expected %d, saw %d\n", 20, sum)
        bug = true
    }
    if not bug {
        fmt::printf("PASS\n")
    } else {
        os::exit(11)
    }
}
