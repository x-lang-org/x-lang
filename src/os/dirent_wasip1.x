// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/os/dirent_wasip1.go
module os

import syscall
import unsafe

// https://github.com/WebAssembly/WASI/blob/main/legacy/preview1/docs.md#-dirent-record
const SIZE_OF_DIRENT = 24

//go:linkname dirent_ino os.direntIno
function dirent_ino(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(syscall::Dirent {}.ino), unsafe::sizeof(syscall::Dirent {}.ino))
}

//go:linkname dirent_reclen os.direntReclen
function dirent_reclen(buf: [byte]) -> (uint64, boolean) {
    let (namelen, ok) = dirent_namlen(buf)
    return (SIZE_OF_DIRENT + namelen, ok)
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
    when buf[off] as syscall::Filetype is {
        syscall::FILETYPE_BLOCK_DEVICE => {
            return MODE_DEVICE
        }
        syscall::FILETYPE_CHARACTER_DEVICE => {
            return MODE_DEVICE | MODE_CHAR_DEVICE
        }
        syscall::FILETYPE_DIRECTORY => {
            return MODE_DIR
        }
        syscall::FILETYPE_REGULAR_FILE => {
            return 0
        }
        syscall::FILETYPE_SOCKET_DGRAM => {
            return MODE_SOCKET
        }
        syscall::FILETYPE_SOCKET_STREAM => {
            return MODE_SOCKET
        }
        syscall::FILETYPE_SYMBOLIC_LINK => {
            return MODE_SYMLINK
        }
    }
    return ~(0 as FileMode)
}
