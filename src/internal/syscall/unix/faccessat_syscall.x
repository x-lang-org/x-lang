// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix || linux

// X 0.0.3 — src/internal/syscall/unix/faccessat_syscall.x
module unix

import syscall

let faccessat = syscall::faccessat
