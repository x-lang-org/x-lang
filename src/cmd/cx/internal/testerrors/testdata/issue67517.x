// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c

function main() {
    C::f(&C::S { a: 1 + (3 + ""), ptr: nil })
}
