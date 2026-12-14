// errorcheck -lang=go1.16
// Copyright 2021 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue46525.x
module p

import unsafe

function main() {
    _ = unsafe::add(nil as unsafe::Pointer, 0)
    _ = unsafe::slice(&byte::zero(), 1)
}
