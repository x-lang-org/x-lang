// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Linkname corostart is not allowed, as it doesn't have
// a linknamed definition.

module main

import unsafe as _

//x:linkname corostart runtime.corostart
extern function corostart()

function main() {
    corostart()
}
