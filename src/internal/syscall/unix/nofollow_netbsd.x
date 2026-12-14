// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/nofollow_netbsd.go
module unix

import syscall

// Reference: https://man.netbsd.org/open.2
const NO_FOLLOW_ERRNO_inner = syscall::EFTYPE
