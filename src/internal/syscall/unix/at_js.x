// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/at_js.go
module unix

// UTIME_OMIT is the sentinel value to indicate that a time value should not
// be changed. It is useful for example to indicate for example with UtimesNano
// to avoid changing AccessTime or ModifiedTime.
// Its value must match syscall/fs_js.go
export const UTIME_OMIT = -0x2
