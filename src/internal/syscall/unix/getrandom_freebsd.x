// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/getrandom_freebsd.go
module unix

// FreeBSD getrandom system call number.
const GETRANDOM_TRAP: uintptr = 563

// GRND_NONBLOCK means return EAGAIN rather than blocking.
export const GRND_NONBLOCK: GetRandomFlag = 0x0001

// GRND_RANDOM is only set for portability purpose, no-op on FreeBSD.
export const GRND_RANDOM: GetRandomFlag = 0x0002
