// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue59174.x
module p

function p() {
    let s = ([integer])::with_length([' '].copy_from("") - 1)
    _ = (nil as [integer]).extend(([integer])::with_length(s.length()))
}
