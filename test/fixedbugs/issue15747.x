// errorcheck -0 -live
//x:build !goexperiment.cgocheck2
// Copyright 2016 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 15747: liveness analysis was marking heap-escaped params live too much,
// and worse was using the wrong bitmap bits to do so.

// X 0.0.1 — test/fixedbugs/issue15747.x
module p

let mutable global: &[byte]

export struct Q {}

export struct T {
    export m: string,
}

let mutable b: boolean

function f1(q: &Q, mutable xx: [byte]) -> any {
    if b {
        global = &xx
    }
    let mutable err: any = nil
    (xx, _, err) = f2(xx, 5)
    if err != nil {
        return err
    }
    return nil
}

//x:noinline
function f2(d: [byte], n: integer) -> ([byte], [byte], any) {
    let mutable odata: [byte] = nil
    let mutable res: [byte] = nil
    let e: any = nil
    if n > d.length() {
        return (d, nil, &T { m: "hello" })
    }
    res = d[..<n]
    odata = d[n..]
    return (odata, res, e)
}
