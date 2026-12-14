// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue77779.x
module main

import reflect

export interface Renderer {
    function render() -> Error
}

export struct ZeroSize {}

export function (ZeroSize).render() -> Error {
    return nil
}

export struct Data {
    export x: integer,
    export y: integer,
    export z: integer,
}

// Container is pointer-sized (8 bytes): zero-size embed + one pointer field.
// This triggers Go 1.26 interface inlining, which produces a nil data pointer
// for the zero-size field when extracted via reflect.Value.Interface().
export struct Container {
    export zero_size: ZeroSize,
    export data: &Data,
}

export function (self_recv: Container).render() -> Error {
    return self_recv.zero_size.render()
}

function main() {
    render(Container {})
    render(&Container {})
}

function render(iface: any) {
    if reflect::value_of(iface).kind() == reflect::PTR {
        _ = (assert_as<Renderer>(reflect::value_of(iface).elem().field(0).interface())).render()
        return
    }
    _ = (assert_as<Renderer>(reflect::value_of(iface).field(0).interface())).render()
}
