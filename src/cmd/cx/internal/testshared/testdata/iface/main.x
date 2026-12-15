// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import testshared.iface_a
import testshared.iface_b

function main() {
    if iface_a::f() != iface_b::f() {
        panic("empty interfaces not equal")
    }
    if iface_a::g() != iface_b::g() {
        panic("non-empty interfaces not equal")
    }
}
