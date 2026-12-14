// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/getrandom_linux.go
module unix

// GRND_NONBLOCK means return EAGAIN rather than blocking.
export const GRND_NONBLOCK: GetRandomFlag = 0x0001

// GRND_RANDOM means use the /dev/random pool instead of /dev/urandom.
export const GRND_RANDOM: GetRandomFlag = 0x0002
