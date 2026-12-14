// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue59709.dir/dcache.x
module dcache

import "./aconfig"
import "./bresource"
import "./cmem"

export struct Module {
    cfg: &aconfig::Config,
    err: Error,
    last: any,
}

//x:noinline
export function td() {
}

export function (mutable m: &Module).configure(x: string) -> Error {
    if m.err != nil {
        return m.err
    }
    let res = cmem::new_resource(m.cfg)
    m.last = res
    return nil
}

export function (m: &Module).blurb(x: string, e: Error) -> boolean {
    let (res, ok) = try_as<&bresource::Resource<&integer>>(m.last)
    if not ok {
        panic("bad")
    }
    return bresource::should(res, e)
}
