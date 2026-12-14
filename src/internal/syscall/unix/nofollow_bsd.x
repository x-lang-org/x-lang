// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build dragonfly || freebsd

// X 0.0.1 — src/internal/syscall/unix/nofollow_bsd.x
module unix

import syscall

// References:
// - https://man.freebsd.org/cgi/man.cgi?open(2)
// - https://man.dragonflybsd.org/?command=open&section=2
const NO_FOLLOW_ERRNO_inner = syscall::EMLINK
