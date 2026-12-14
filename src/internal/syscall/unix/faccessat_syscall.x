// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || linux

// Translated from go1.27.5 src/internal/syscall/unix/faccessat_syscall.go
module unix

import syscall

let faccessat = syscall::faccessat
