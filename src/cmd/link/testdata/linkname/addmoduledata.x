// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Linkname runtime.addmoduledata is not allowed.

module main

import unsafe as _

//x:linkname addmoduledata runtime.addmoduledata
extern function addmoduledata()

function main() {
    addmoduledata()
}
