// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Run the game of life in C using Go for parallelization.

module main

import flag
import fmt
import plugin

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
    let (mutable p, mutable err) = plugin::open("life.so")
    if err != nil {
        panic(err)
    }
    let (mutable f, _tmp) = p.lookup("Run")
    err = _tmp
    if err != nil {
        panic(err)
    }
    assert_as<(integer, integer, integer, [int32]) -> unit>(f)(*gen, *dim, *dim, a[..])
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
