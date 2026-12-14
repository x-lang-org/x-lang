// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue33013.dir/b.x
module b

import "./a"

export type Service = uint64

export struct ServiceDesc {
    export x: integer,
    uc: Uc,
}

function (self_recv: ServiceDesc).f() -> any {
    return self_recv.uc.f()
}

interface Uc {
    private function f() -> a::G
}

let mutable q: integer

export function rs(svcd: &ServiceDesc, server: any, qq: uint8) -> &Service {
    defer function() {
        q += qq as integer
    }()
    return nil
}
