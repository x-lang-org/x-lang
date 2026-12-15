// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/os/stat_aix.x
module os

import internal.filepathlite
import syscall
import time
import unsafe as _

//x:linkname fill_file_stat_from_sys os.fillFileStatFromSys
function fill_file_stat_from_sys(mutable fs: &FileStat, name: string) {
    fs.name_field = filepathlite::base(name)
    fs.size_field = fs.sys_field.size as int64
    fs.mod_time_field = st_timespec_to_time(fs.sys_field.mtim)
    fs.mode_field = (fs.sys_field.mode & 0o777) as FileMode
    when fs.sys_field.mode & syscall::S_IFMT is {
        syscall::S_IFBLK => {
            fs.mode_field |= MODE_DEVICE
        }
        syscall::S_IFCHR => {
            fs.mode_field |= MODE_DEVICE | MODE_CHAR_DEVICE
        }
        syscall::S_IFDIR => {
            fs.mode_field |= MODE_DIR
        }
        syscall::S_IFIFO => {
            fs.mode_field |= MODE_NAMED_PIPE
        }
        syscall::S_IFLNK => {
            fs.mode_field |= MODE_SYMLINK
        }
        syscall::S_IFREG => {
        }
        syscall::S_IFSOCK => {
            fs.mode_field |= MODE_SOCKET
        }
    }
    if fs.sys_field.mode & syscall::S_ISGID != 0 {
        fs.mode_field |= MODE_SETGID
    }
    if fs.sys_field.mode & syscall::S_ISUID != 0 {
        fs.mode_field |= MODE_SETUID
    }
    if fs.sys_field.mode & syscall::S_ISVTX != 0 {
        fs.mode_field |= MODE_STICKY
    }
}

//x:linkname st_timespec_to_time os.stTimespecToTime
function st_timespec_to_time(ts: syscall::StTimespec_t) -> time::Time {
    return time::unix(ts.sec as int64, ts.nsec as int64)
}

//x:linkname atime_inner os.atime
// For testing.
function atime_inner(fi: FileInfo) -> time::Time {
    return st_timespec_to_time((assert_as<&syscall::Stat_t>(fi.sys())).atim)
}
