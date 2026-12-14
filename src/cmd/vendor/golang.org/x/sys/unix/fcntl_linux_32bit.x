// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (linux && 386) || (linux && arm) || (linux && mips) || (linux && mipsle) || (linux && ppc)

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/fcntl_linux_32bit.x
module unix

function init() {
    fcntl64_syscall = SYS_FCNTL64
}
