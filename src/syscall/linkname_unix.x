// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/syscall/linkname_unix.go
module syscall

import unsafe as _

//go:linkname mmap_inner syscall.mmap
