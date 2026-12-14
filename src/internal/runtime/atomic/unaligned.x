// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/atomic/unaligned.go
module atomic

import unsafe as _

//go:linkname panic_unaligned internal/runtime/atomic.panicUnaligned
function panic_unaligned() {
    panic("unaligned 64-bit atomic operation")
}
