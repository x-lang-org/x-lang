// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || wasip1

// Translated from go1.27.5 src/internal/syscall/unix/constants.go
module unix

export const R_OK = 0x4

export const W_OK = 0x2

export const X_OK = 0x1

// NO_FOLLOW_ERRNO is the error returned from open/openat called with
// O_NOFOLLOW flag, when the trailing component (basename) of the path
// is a symbolic link.
export const NO_FOLLOW_ERRNO = NO_FOLLOW_ERRNO_inner
