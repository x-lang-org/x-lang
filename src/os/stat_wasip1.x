// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build wasip1

// X 0.0.1 — src/os/stat_wasip1.x
module os

import internal.filepathlite
import syscall
import time
import unsafe as _

//x:linkname fill_file_stat_from_sys os.fillFileStatFromSys
function fill_file_stat_from_sys(mutable fs: &FileStat, name: string) {
    fs.name_field = filepathlite::base(name)
    fs.size_field = fs.sys_field.size as int64
    fs.mod_time_field = time::unix(0, fs.sys_field.mtime as int64)
    when fs.sys_field.filetype is {
        syscall::FILETYPE_BLOCK_DEVICE => {
            fs.mode_field |= MODE_DEVICE
        }
        syscall::FILETYPE_CHARACTER_DEVICE => {
            fs.mode_field |= MODE_DEVICE | MODE_CHAR_DEVICE
        }
        syscall::FILETYPE_DIRECTORY => {
            fs.mode_field |= MODE_DIR
        }
        syscall::FILETYPE_SOCKET_DGRAM => {
            fs.mode_field |= MODE_SOCKET
        }
        syscall::FILETYPE_SOCKET_STREAM => {
            fs.mode_field |= MODE_SOCKET
        }
        syscall::FILETYPE_SYMBOLIC_LINK => {
            fs.mode_field |= MODE_SYMLINK
        }
    }
    if fs.sys_field.filetype == syscall::FILETYPE_DIRECTORY {
        fs.mode_field |= 0o700
    } else {
        fs.mode_field |= 0o600
    }
}

//x:linkname atime_inner os.atime
// For testing.
function atime_inner(fi: FileInfo) -> time::Time {
    let st = assert_as<&syscall::Stat_t>(fi.sys())
    return time::unix(0, st.atime as int64)
}
