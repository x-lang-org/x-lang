// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/syscall/unix/syscall.x
module unix

import unsafe as _

//x:linkname zero internal/syscall/unix._zero
// Single-word zero for use when we need a valid pointer to 0 bytes.
let mutable zero: uintptr
