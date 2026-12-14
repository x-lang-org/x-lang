// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15585.x
module bug

function example(n: integer) -> integer {
    let mutable rc: integer = 0
    let mutable cc: [integer; 27] = ([integer; 27])::zero()
    let mutable ll: [integer; 27] = ([integer; 27])::zero()
    let mutable pp: [integer; 27] = ([integer; 27])::zero()
    let mutable rr: [integer; 27] = ([integer; 27])::zero()
    {
        let mutable q0 = 0
        while q0 < n - 2 {
            {
                let mutable q1 = q0 + 2
                while q1 < n {
                    let mutable c: integer = 0
                    let mutable d: integer = 0
                    let mutable l: integer = 0
                    let mutable p: integer = 0
                    let mutable r: integer = 0
                    let b0 = 1 << (q0 as uint)
                    let b1 = 1 << (q1 as uint)
                    l = ((b0 << 1) | b1) << 1
                    c = b0 | b1 | (-1 << (n as uint))
                    r = ((b0 >> 1) | b1) >> 1
                    label 'e:
                    if c != -1 {
                        p = ~(l | c | r)
                    } else {
                        rc += 1
                        jump 'r
                    }
                    label 'l:
                    if p != 0 {
                        let lsb = p & -p
                        p &= ~lsb
                        (ll[d], cc[d], rr[d], pp[d]) = (l, c, r, p)
                        (l, c, r) = ((l | lsb) << 1, c | lsb, (r | lsb) >> 1)
                        d += 1
                        jump 'e
                    }
                    label 'r:
                    d -= 1
                    if d >= 0 {
                        (l, c, r, p) = (ll[d], cc[d], rr[d], pp[d])
                        jump 'l
                    }
                    q1 += 1
                }
            }
            q0 += 1
        }
    }
    rc <<= 1
    return rc
}
