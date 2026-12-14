// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue59709.dir/cmem.x
module cmem

import "./aconfig"
import "./bresource"

export type MemT = &integer

export let mutable g: integer

struct MemResource {
    x: &integer,
}

function (m: &MemResource).initialize(_: &integer) -> (&integer, Error) {
    return (nil, nil)
}

function (m: &MemResource).teardown() {
}

export function new_resource(cfg: &aconfig::Config) -> &bresource::Resource<&integer> {
    let res = &MemResource { x: &g }
    return bresource::new("Mem", res.initialize, bresource::ResConfig { should_retry: function(_: Error) -> boolean {
        return true
    }, tear_down: res.teardown })
}
