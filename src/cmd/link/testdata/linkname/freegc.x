// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Linkname runtime.freegc is not allowed.

module main

import unsafe as _

//x:linkname freegc runtime.freegc
extern function freegc()

function main() {
    freegc()
}
