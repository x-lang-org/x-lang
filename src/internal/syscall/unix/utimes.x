// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix && !wasip1

// Translated from go1.27.5 src/internal/syscall/unix/utimes.go
module unix

import syscall
import unsafe as _

//go:linkname utimensat syscall.utimensat
export extern function utimensat(dirfd: integer, path: string, times: &[syscall::Timespec; 2], flag: integer) -> Error
