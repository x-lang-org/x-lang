// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Proc unit tests. In runtime package so can use runtime guts.

// Translated from go1.27.5 src/runtime/proc_runtime_test.go
module runtime

import unsafe as _

//go:linkname run_steal_order_test runtime.RunStealOrderTest
export function run_steal_order_test() {
    let mutable ord = RandomOrder {}
    {
        let mutable procs = 1
        while procs <= 64 {
            ord.reset(procs as uint32)
            if procs >= 3 and ord.coprimes.length() < 2 {
                panic("too few coprimes")
            }
            {
                let mutable co = 0
                while co < ord.coprimes.length() {
                    let mutable enum_val = ord.start(co as uint32)
                    let mutable checked = ([boolean])::with_length(procs)
                    {
                        let mutable p = 0
                        while p < procs {
                            let x = enum_val.position()
                            if checked[x] {
                                println("procs:", procs, "inc:", enum_val.inc)
                                panic("duplicate during enumeration")
                            }
                            checked[x] = true
                            enum_val.next()
                            p += 1
                        }
                    }
                    if not enum_val.done() {
                        panic("not done")
                    }
                    co += 1
                }
            }
            procs += 1
        }
    }
    {
        let mutable procs = 2
        while procs <= 64 {
            ord.reset(procs as uint32)
            let mutable checked = ([boolean])::with_length(procs * procs)
            {
                let mutable i = 0
                while i < procs * ord.coprimes.length() {
                    let enum_val = ord.start(i as uint32)
                    let j = enum_val.pos * (procs as uint32) + enum_val.inc
                    if checked[j] {
                        println("procs:", procs, "pos:", enum_val.pos, "inc:", enum_val.inc)
                        panic("duplicate pos+inc during enumeration")
                    }
                    checked[j] = true
                    i += 1
                }
            }
            procs += 1
        }
    }
}
