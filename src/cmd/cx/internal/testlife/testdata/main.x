// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build test_run

// Run the game of life in C using Go for parallelization.

module main

import flag
import fmt
import cxlife

export const MAXDIM = 100

let dim = flag::int_val("dim", 16, "board dimensions")

let gen = flag::int_val("gen", 10, "generations")

function main() {
    flag::parse()
    let mutable a: [int32; MAXDIM * MAXDIM] = ([int32; MAXDIM * MAXDIM])::zero()
    {
        let mutable i = 2
        while i < *dim {
            {
                let mutable j = 2
                while j < (*dim - 3) {
                    {
                        let mutable y = 0
                        while y < 3 {
                            a[((i * *dim) + j) + y] = 1
                            y += 1
                        }
                    }
                    j += 8
                }
            }
            i += 8
        }
    }
    cxlife::run(*gen, *dim, *dim, a[..])
    {
        let mutable i_1 = 0
        while i_1 < *dim {
            {
                let mutable j_1 = 0
                while j_1 < *dim {
                    if a[(i_1 * *dim) + j_1] == 0 {
                        fmt::print(" ")
                    } else {
                        fmt::print("X")
                    }
                    j_1 += 1
                }
            }
            fmt::print("\n")
            i_1 += 1
        }
    }
}
