// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/linkname_darwin.go
module syscall

import unsafe as _

//go:linkname closedir syscall.closedir
//go:linkname readdir_r syscall.readdir_r
//go:linkname fdopendir syscall.fdopendir
//go:linkname unlinkat syscall.unlinkat
//go:linkname openat syscall.openat
//go:linkname fstatat syscall.fstatat
//go:linkname msync syscall.msync
//go:linkname fcntl syscall.fcntl
