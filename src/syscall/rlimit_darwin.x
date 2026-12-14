// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin

// Translated from go1.27.5 src/syscall/rlimit_darwin.go
module syscall

import unsafe as _

//go:linkname adjust_file_limit syscall.adjustFileLimit
// adjust_file_limit adds per-OS limitations on the Rlimit used for RLIMIT_NOFILE. See rlimit.go.
function adjust_file_limit(mutable lim: &Rlimit) {
    let (n, err) = sysctl_uint32("kern.maxfilesperproc")
    if err != nil {
        return
    }
    if lim.cur > n as uint64 {
        lim.cur = n as uint64
    }
}
