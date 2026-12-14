// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/archive/tar/stat_unix.go
module tar

import io.fs
import os.user
import runtime
import strconv
import sync
import syscall

function init() {
    sys_stat = stat_unix
}

// user_map and groupMap cache UID and GID lookups for performance reasons.
// The downside is that renaming uname or gname by the OS never takes effect.
let mutable user_map = sync::Map {}

let mutable group_map = sync::Map {}

function stat_unix(fi: fs::FileInfo, mutable h: &Header, do_name_lookups: boolean) -> Error {
    let (sys, ok) = try_as<&syscall::Stat_t>(fi.sys())
    if not ok {
        return nil
    }
    h.uid = sys.uid as integer
    h.gid = sys.gid as integer
    if do_name_lookups {
        {
            let (u, ok) = user_map.load(h.uid)
            if ok {
                h.uname = assert_as<string>(u)
            } else {
                {
                    let (u, err) = user::lookup_id(strconv::itoa(h.uid))
                    if err == nil {
                        h.uname = u.username
                        user_map.store(h.uid, h.uname)
                    }
                }
            }
        }
        {
            let (g, ok) = group_map.load(h.gid)
            if ok {
                h.gname = assert_as<string>(g)
            } else {
                {
                    let (g, err) = user::lookup_group_id(strconv::itoa(h.gid))
                    if err == nil {
                        h.gname = g.name
                        group_map.store(h.gid, h.gname)
                    }
                }
            }
        }
    }
    h.access_time = stat_atime(sys)
    h.change_time = stat_ctime(sys)
    if h.typeflag == TYPE_CHAR or h.typeflag == TYPE_BLOCK {
        let dev = sys.rdev as uint64
        when runtime::GOOS is {
            "aix" => {
                let mutable major: uint32 = 0
                let mutable minor: uint32 = 0
                major = ((dev & 0x3fffffff00000000) >> 32) as uint32
                minor = ((dev & 0x00000000ffffffff) >> 0) as uint32
                (h.devmajor, h.devminor) = (major as int64, minor as int64)
            }
            "linux" => {
                let mutable major = ((dev & 0x00000000000fff00) >> 8) as uint32
                major |= ((dev & 0xfffff00000000000) >> 32) as uint32
                let mutable minor = ((dev & 0x00000000000000ff) >> 0) as uint32
                minor |= ((dev & 0x00000ffffff00000) >> 12) as uint32
                (h.devmajor, h.devminor) = (major as int64, minor as int64)
            }
            "darwin" | "ios" => {
                let major = ((dev >> 24) & 0xff) as uint32
                let minor = (dev & 0xffffff) as uint32
                (h.devmajor, h.devminor) = (major as int64, minor as int64)
            }
            "dragonfly" => {
                let major = ((dev >> 8) & 0xff) as uint32
                let minor = (dev & 0xffff00ff) as uint32
                (h.devmajor, h.devminor) = (major as int64, minor as int64)
            }
            "freebsd" => {
                let major = ((dev >> 8) & 0xff) as uint32
                let minor = (dev & 0xffff00ff) as uint32
                (h.devmajor, h.devminor) = (major as int64, minor as int64)
            }
            "netbsd" => {
                let major = ((dev & 0x000fff00) >> 8) as uint32
                let mutable minor = ((dev & 0x000000ff) >> 0) as uint32
                minor |= ((dev & 0xfff00000) >> 12) as uint32
                (h.devmajor, h.devminor) = (major as int64, minor as int64)
            }
            "openbsd" => {
                let major = ((dev & 0x0000ff00) >> 8) as uint32
                let mutable minor = ((dev & 0x000000ff) >> 0) as uint32
                minor |= ((dev & 0xffff0000) >> 8) as uint32
                (h.devmajor, h.devminor) = (major as int64, minor as int64)
            }
            _ => {
            }
        }
    }
    return nil
}
