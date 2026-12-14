// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (darwin && !ios) || zos

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/sysvshm_unix_other.go
module unix

import unsafe as _

//go:linkname sysv_shm_ctl golang.org/x/sys/unix.SysvShmCtl
// sysv_shm_ctl performs control operations on the shared memory segment
// specified by id.
export function sysv_shm_ctl(id: integer, cmd: integer, desc: &SysvShmDesc) -> (integer, Error) {
    return shmctl(id, cmd, desc)
}
