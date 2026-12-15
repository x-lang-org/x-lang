// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (darwin && !ios) || zos

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/sysvshm_unix_other.x
module unix

import unsafe as _

//x:linkname sysv_shm_ctl cmd/vendor/golang.org/x/sys/unix.SysvShmCtl
// sysv_shm_ctl performs control operations on the shared memory segment
// specified by id.
export function sysv_shm_ctl(id: integer, cmd: integer, desc: &SysvShmDesc) -> (integer, Error) {
    return shmctl(id, cmd, desc)
}
