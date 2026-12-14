// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50561.dir/main.x
module main

import "./diameter"

function main() {
    diameter::new_inbound_handler("hello", "world", "hi")
}
