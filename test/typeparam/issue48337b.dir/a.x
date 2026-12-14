// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48337b.dir/a.x
module a

export struct Container<T> {
    export x: T,
}

export function new_container<T>(x: T) -> &Container<T> {
    return &Container<T> { x: x }
}

export struct MetaContainer {
    export c: &Container<Value>,
}

export struct Value {}

export function new_meta_container() -> &MetaContainer {
    let c = new_container(Value {})
    return &MetaContainer { c: c }
}
