// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Linkname builtin symbols (that is not already linknamed,
// e.g. mapaccess1) is not allowed.

module main

import unsafe

function main() {
    mapaccess1(nil, nil, nil)
}

//x:linkname mapaccess1 runtime.mapaccess1
extern function mapaccess1(mutable t: unsafe::Pointer, mutable m: unsafe::Pointer, mutable k: unsafe::Pointer) -> unsafe::Pointer
