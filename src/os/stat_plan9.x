// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/os/stat_plan9.x
module os

import syscall
import time
import unsafe as _

const BIT_SIZE16 = 2

//x:linkname file_info_from_stat os.fileInfoFromStat
function file_info_from_stat(d: &syscall::Dir) -> &FileStat {
    let mutable fs = &FileStat { name_field: d.name, size_field: d.length, mod_time_field: time::unix(d.mtime as int64, 0), sys_field: d }
    fs.mode_field = (d.mode & 0o777) as FileMode
    if d.mode & syscall::DMDIR != 0 {
        fs.mode_field |= MODE_DIR
    }
    if d.mode & syscall::DMAPPEND != 0 {
        fs.mode_field |= MODE_APPEND
    }
    if d.mode & syscall::DMEXCL != 0 {
        fs.mode_field |= MODE_EXCLUSIVE
    }
    if d.mode & syscall::DMTMP != 0 {
        fs.mode_field |= MODE_TEMPORARY
    }
    if d.type != 'M' {
        fs.mode_field |= MODE_DEVICE
    }
    if d.type == 'c' {
        fs.mode_field |= MODE_CHAR_DEVICE
    }
    return fs
}

// arg is an open *File or a path string.
function dirstat(arg: any) -> (&syscall::Dir, Error) {
    let mutable name: string = ""
    let mutable err: Error = nil
    let mutable size = syscall::STATFIXLEN + 16 * 4
    {
        let mutable i = 0
        while i < 2 {
            let buf = ([byte])::with_length(BIT_SIZE16 + size)
            let mutable n: integer = 0
            when arg is {
                &File as a => {
                    name = a.file.name
                    {
                        let err = a.incref("fstat")
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    (n, err) = syscall::fstat(a.file.sysfd, buf)
                    a.file.decref()
                }
                string as a => {
                    name = a
                    (n, err) = syscall::stat(a, buf)
                }
                _ => {
                    panic("phase error in dirstat")
                }
            }
            if n < BIT_SIZE16 {
                return (nil, &PathError { op: "stat", path: name, err: err })
            }
            size = ((buf[0] as uint16) | ((buf[1] as uint16) << 8)) as integer
            if size <= n {
                let (d, err) = syscall::unmarshal_dir(buf[..<n])
                if err != nil {
                    return (nil, &PathError { op: "stat", path: name, err: err })
                }
                return (d, nil)
            }
            i += 1
        }
    }
    if err == nil {
        err = syscall::err_bad_stat
    }
    return (nil, &PathError { op: "stat", path: name, err: err })
}

//x:linkname stat_nolog os.statNolog
// stat_nolog implements Stat for Plan 9.
function stat_nolog(name: string) -> (FileInfo, Error) {
    let (d, err) = dirstat(name)
    if err != nil {
        return (nil, err)
    }
    return (file_info_from_stat(d), nil)
}

//x:linkname lstat_nolog os.lstatNolog
// lstat_nolog implements Lstat for Plan 9.
function lstat_nolog(name: string) -> (FileInfo, Error) {
    return stat_nolog(name)
}

//x:linkname atime_inner os.atime
// For testing.
function atime_inner(fi: FileInfo) -> time::Time {
    return time::unix((assert_as<&syscall::Dir>(fi.sys())).atime as int64, 0)
}
