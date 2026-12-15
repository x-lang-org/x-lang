// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix && !wasip1

// X 0.0.2 — src/internal/syscall/unix/utimes.x
module unix

import syscall
import unsafe as _

//x:linkname utimensat syscall.utimensat
export extern function utimensat(dirfd: integer, path: string, times: &[syscall::Timespec; 2], flag: integer) -> Error
