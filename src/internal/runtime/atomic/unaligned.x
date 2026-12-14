// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/runtime/atomic/unaligned.x
module atomic

import unsafe as _

//x:linkname panic_unaligned internal/runtime/atomic.panicUnaligned
function panic_unaligned() {
    panic("unaligned 64-bit atomic operation")
}
