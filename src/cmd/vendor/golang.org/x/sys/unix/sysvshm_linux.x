// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/sysvshm_linux.go
module unix

import runtime
import unsafe as _

//go:linkname sysv_shm_ctl golang.org/x/sys/unix.SysvShmCtl
// sysv_shm_ctl performs control operations on the shared memory segment
// specified by id.
export function sysv_shm_ctl(id: integer, mutable cmd: integer, desc: &SysvShmDesc) -> (integer, Error) {
    if runtime::GOARCH == "arm" or runtime::GOARCH == "mips64" or runtime::GOARCH == "mips64le" {
        cmd |= IPC_64
    }
    return shmctl(id, cmd, desc)
}
