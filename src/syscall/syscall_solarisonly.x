// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build solaris && !illumos

// Translated from go1.27.5 src/syscall/syscall_solarisonly.go
module syscall

// F_DUP2_FD_CLOEXEC has different values on Solaris and Illumos.
export const F_DUP2_FD_CLOEXEC = 0x30
