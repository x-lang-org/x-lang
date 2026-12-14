// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/linkname_openbsd.go
module syscall

import unsafe as _

//go:linkname unlinkat syscall.unlinkat
//go:linkname openat syscall.openat
//go:linkname fstatat syscall.fstatat
