// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt

export struct AnyType {
    s: string,
    b: int64,
}

export let sg = ([any]) { AnyType { s: "a", b: 10 } }

function main() {
    fmt::println(sg[0])
}
