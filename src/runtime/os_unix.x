// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/runtime/os_unix.go
module runtime

// These values are the same on all known Unix systems.
// If we find a discrepancy some day, we can split them out.
const F_SETFD = 2

const FD_CLOEXEC = 1

//go:nosplit
function closeonexec(fd: int32) {
    fcntl(fd, F_SETFD, FD_CLOEXEC)
}
