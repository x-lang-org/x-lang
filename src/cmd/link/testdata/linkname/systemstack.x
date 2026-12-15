// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Linkname systemstack is not allowed, even if it is
// defined in assembly.

module main

import unsafe as _

function f() {
}

function main() {
    systemstack(f)
}

//x:linkname systemstack runtime.systemstack
extern function systemstack(_: () -> unit)
