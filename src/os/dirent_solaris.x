// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/os/dirent_solaris.x
module os

import syscall
import unsafe

//x:linkname dirent_ino os.direntIno
function dirent_ino(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(syscall::Dirent {}.ino), unsafe::sizeof(syscall::Dirent {}.ino))
}

//x:linkname dirent_reclen os.direntReclen
function dirent_reclen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(syscall::Dirent {}.reclen), unsafe::sizeof(syscall::Dirent {}.reclen))
}

//x:linkname dirent_namlen os.direntNamlen
function dirent_namlen(buf: [byte]) -> (uint64, boolean) {
    let (reclen, ok) = dirent_reclen(buf)
    if not ok {
        return (0, false)
    }
    return (reclen - (unsafe::offsetof(syscall::Dirent {}.name) as uint64), true)
}

//x:linkname dirent_type os.direntType
function dirent_type(buf: [byte]) -> FileMode {
    return ~(0 as FileMode)
}
