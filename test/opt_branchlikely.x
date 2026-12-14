// errorcheck -0 -d=ssa/likelyadjust/debug=1,ssa/insert_resched_checks/off
// rescheduling check insertion is turned off because the inserted conditional branches perturb the errorcheck
//x:build amd64
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that branches have some prediction properties.

// X 0.0.1 — test/opt_branchlikely.x
module foo

function f(x: integer, y: integer, z: integer) -> integer {
    let mutable a = 0
    {
        let mutable i = 0
        while i < x {
            {
                let mutable j = 0
                while j < y {
                    a += j
                    j += 1
                }
            }
            {
                let mutable k = 0
                while k < z {
                    a -= x + y + z
                    k += 1
                }
            }
            i += 1
        }
    }
    return a
}

function g(x: integer, mutable y: integer, mutable z: integer) -> integer {
    let mutable a = 0
    if y == 0 {
        y = g(y, z, x)
    } else {
        y += 1
    }
    if y == x {
        y = g(y, z, x)
    }
    if y == 2 {
        z += 1
    } else {
        y = g(z, x, y)
    }
    if y + z == 3 {
        println("ha ha")
    } else {
        panic("help help help")
    }
    if x != 0 {
        {
            let mutable i = 0
            while i < x {
                if x == 4 {
                    return a
                }
                {
                    let mutable j = 0
                    while j < y {
                        {
                            let mutable k = 0
                            while k < z {
                                a -= j * i
                                k += 1
                            }
                        }
                        a += j
                        j += 1
                    }
                }
                i += 1
            }
        }
    }
    return a
}

function h(x: integer, y: integer, z: integer) -> integer {
    let mutable a = 0
    {
        let mutable i = 0
        while i < x {
            {
                let mutable j = 0
                while j < y {
                    a += j
                    if i == j {
                        break
                    }
                    a *= j
                    j += 1
                }
            }
            {
                let mutable k = 0
                while k < z {
                    a -= k
                    if i == k {
                        k += 1
                        continue
                    }
                    a *= k
                    k += 1
                }
            }
            i += 1
        }
    }
    if a > 0 {
        a = g(x, y, z)
    } else {
        a = -a
    }
    return a
}
