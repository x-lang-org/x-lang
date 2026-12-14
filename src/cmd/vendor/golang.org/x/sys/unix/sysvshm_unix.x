// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (darwin && !ios) || linux || zos

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/sysvshm_unix.go
module unix

import unsafe

//go:linkname sysv_shm_attach golang.org/x/sys/unix.SysvShmAttach
// sysv_shm_attach attaches the Sysv shared memory segment associated with the
// shared memory identifier id.
export function sysv_shm_attach(id: integer, mutable addr: uintptr, flag: integer) -> ([byte], Error) {
    let mutable errno: Error = nil
    (addr, errno) = shmat(id, addr, flag)
    if errno != nil {
        return (nil, errno)
    }
    let mutable info = SysvShmDesc {}
    let (_, err) = sysv_shm_ctl(id, IPC_STAT, &info)
    if err != nil {
        shmdt(addr)
        return (nil, err)
    }
    let b = unsafe::slice(addr as unsafe::Pointer as &byte, info.segsz as integer)
    return (b, nil)
}

//go:linkname sysv_shm_detach golang.org/x/sys/unix.SysvShmDetach
// sysv_shm_detach unmaps the shared memory slice returned from SysvShmAttach.
// It is not safe to use the slice after calling this function.
export function sysv_shm_detach(mutable data: [byte]) -> Error {
    if data.length() == 0 {
        return EINVAL
    }
    return shmdt((&data[0]) as unsafe::Pointer as uintptr)
}

//go:linkname sysv_shm_get golang.org/x/sys/unix.SysvShmGet
// sysv_shm_get returns the Sysv shared memory identifier associated with key.
// If the IPC_CREAT flag is specified a new segment is created.
export function sysv_shm_get(key: integer, size: integer, flag: integer) -> (integer, Error) {
    return shmget(key, size, flag)
}
