// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin || dragonfly || freebsd || wasip1 || linux || netbsd || openbsd || solaris

// Translated from go1.27.5 src/os/statat_unix.go
module os

import internal.syscall.unix

function (mutable f: &File).lstatat_nolog(name: string) -> (FileInfo, Error) {
    let mutable fs = FileStat {}
    {
        let mutable err = f.file.pfd.fstatat(name, &fs.sys_field, unix::AT_SYMLINK_NOFOLLOW)
        if err != nil {
            err = f.wrap_err("fstatat", err)
            {
                let (mutable pe, ok) = try_as<&PathError>(err)
                if ok {
                    pe.path = pe.path + (PATH_SEPARATOR as string) + name
                }
            }
            return (nil, err)
        }
    }
    fill_file_stat_from_sys(&fs, name)
    return (&fs, nil)
}
