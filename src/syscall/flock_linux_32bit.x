// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (linux && 386) || (linux && arm) || (linux && mips) || (linux && mipsle)

// Translated from go1.27.5 src/syscall/flock_linux_32bit.go
module syscall

function init() {
    fcntl64_syscall = SYS_FCNTL64
}
