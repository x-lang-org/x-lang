// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c

function main() {
    let mutable a_1 = C::enum_test(1)
    _ = a_1
}
