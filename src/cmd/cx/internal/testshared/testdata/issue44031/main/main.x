// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import testshared.issue44031.b

type T = integer

function (mutable self_recv: T).m() {
}

interface I {
    private function m()
}

let v: any = (0 as T)

function main() {
    b::f()
    assert_as<I>(v).m()
}
