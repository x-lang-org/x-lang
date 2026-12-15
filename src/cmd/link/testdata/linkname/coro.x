// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Linkname coroswitch is not allowed, even if iter.Pull
// is instantiated in the same package.

module main

import iter
import unsafe

function seq(mutable yield: (integer) -> boolean) {
    yield(123)
}

function main() {
    let (mutable next, mutable stop) = iter::pull(seq)
    next()
    stop()
    coroswitch(nil)
}

//x:linkname coroswitch runtime.coroswitch
extern function coroswitch(_: unsafe::Pointer)
