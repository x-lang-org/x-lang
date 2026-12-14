// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/syscall.go
module unix

import unsafe as _

//go:linkname zero internal/syscall/unix._zero
// Single-word zero for use when we need a valid pointer to 0 bytes.
let mutable zero: uintptr
