// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/syscall/linkname_darwin.x
module syscall

import unsafe as _

//x:linkname closedir syscall.closedir
//x:linkname readdir_r syscall.readdir_r
//x:linkname fdopendir syscall.fdopendir
//x:linkname unlinkat syscall.unlinkat
//x:linkname openat syscall.openat
//x:linkname fstatat syscall.fstatat
//x:linkname msync syscall.msync
//x:linkname fcntl syscall.fcntl
