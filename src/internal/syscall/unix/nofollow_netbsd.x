// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/syscall/unix/nofollow_netbsd.x
module unix

import syscall

// Reference: https://man.netbsd.org/open.2
const NO_FOLLOW_ERRNO_inner = syscall::EFTYPE
