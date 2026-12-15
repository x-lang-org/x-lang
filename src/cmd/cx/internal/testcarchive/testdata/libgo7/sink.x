// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c

let mutable sink: [byte]

//export GoFunction7
export function go_function7() {
    sink = ([byte])::with_length(4096)
}

function main() {
}
