// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import testshared.issue47837.a

function main() {
    let mutable vara: a::ImplA = nil
    a::the_func_with_arga(&vara)
}
