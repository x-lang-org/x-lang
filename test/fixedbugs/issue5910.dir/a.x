// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue5910.dir/a.x
module a

export struct Package {
    name: string,
}

export struct Future {
    result_field: Channel<struct { export package: &Package, error: Error }>,
}

export function (t: &Future).result() -> (&Package, Error) {
    let result = t.result_field.receive()
    t.result_field.send(result)
    return (result.package, result.error)
}
