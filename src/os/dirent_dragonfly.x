// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/dirent_dragonfly.go
module os

import syscall
import unsafe

//go:linkname dirent_ino os.direntIno
function dirent_ino(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(syscall::Dirent {}.fileno), unsafe::sizeof(syscall::Dirent {}.fileno))
}

//go:linkname dirent_reclen os.direntReclen
function dirent_reclen(buf: [byte]) -> (uint64, boolean) {
    let (namlen, ok) = dirent_namlen(buf)
    if not ok {
        return (0, false)
    }
    return ((16 + namlen + 1 + 7) & ~(7 as uint64), true)
}

//go:linkname dirent_namlen os.direntNamlen
function dirent_namlen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(syscall::Dirent {}.namlen), unsafe::sizeof(syscall::Dirent {}.namlen))
}

//go:linkname dirent_type os.direntType
function dirent_type(buf: [byte]) -> FileMode {
    let off = unsafe::offsetof(syscall::Dirent {}.type)
    if off >= buf.length() as uintptr {
        return ~(0 as FileMode)
    }
    let typ = buf[off]
    when typ is {
        syscall::DT_BLK => {
            return MODE_DEVICE
        }
        syscall::DT_CHR => {
            return MODE_DEVICE | MODE_CHAR_DEVICE
        }
        syscall::DT_DBF => {
            return 0
        }
        syscall::DT_DIR => {
            return MODE_DIR
        }
        syscall::DT_FIFO => {
            return MODE_NAMED_PIPE
        }
        syscall::DT_LNK => {
            return MODE_SYMLINK
        }
        syscall::DT_REG => {
            return 0
        }
        syscall::DT_SOCK => {
            return MODE_SOCKET
        }
    }
    return ~(0 as FileMode)
}
