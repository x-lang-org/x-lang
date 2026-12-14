// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/dir_plan9.go
module os

import io
import io.fs
import syscall

function (mutable file: &File).readdir_inner(mutable n: integer, mode: ReaddirMode) -> ([string], [DirEntry], [FileInfo], Error) {
    let mutable names: [string] = nil
    let mutable dirents: [DirEntry] = nil
    let mutable infos: [FileInfo] = nil
    let mutable d: &DirInfo = nil
    loop {
        d = file.file.dirinfo.load()
        if d != nil {
            break
        }
        let new_d = &DirInfo {}
        if file.file.dirinfo.compare_and_swap(nil, new_d) {
            d = new_d
            break
        }
    }
    d.mu.lock()
    defer d.mu.unlock()
    let mutable size = n
    if size <= 0 {
        size = 100
        n = -1
    }
    while n != 0 {
        if d.bufp >= d.nbuf {
            let (nb, err) = file.read(d.buf[..])
            (d.bufp, d.nbuf) = (0, nb)
            if err != nil {
                if err == io::eof {
                    break
                }
                return (names, dirents, infos, &PathError { op: "readdir", path: file.file.name, err: err })
            }
            if nb < syscall::STATFIXLEN {
                return (names, dirents, infos, &PathError { op: "readdir", path: file.file.name, err: syscall::err_short_stat })
            }
        }
        let b = d.buf[d.bufp..]
        let m = (((b[0] as uint16) | ((b[1] as uint16) << 8)) as integer) + 2
        if m < syscall::STATFIXLEN {
            return (names, dirents, infos, &PathError { op: "readdir", path: file.file.name, err: syscall::err_short_stat })
        }
        let (dir, err) = syscall::unmarshal_dir(b[..<m])
        if err != nil {
            return (names, dirents, infos, &PathError { op: "readdir", path: file.file.name, err: err })
        }
        if mode == READDIR_NAME {
            names = names.appending(dir.name)
        } else {
            let f = file_info_from_stat(dir)
            if mode == READDIR_DIR_ENTRY {
                dirents = dirents.appending(DirEntry_inner { fs: f })
            } else {
                infos = infos.appending(f)
            }
        }
        d.bufp += m
        n -= 1
    }
    if n > 0 and names.length() + dirents.length() + infos.length() == 0 {
        return (nil, nil, nil, io::eof)
    }
    return (names, dirents, infos, nil)
}

struct DirEntry_inner {
    fs: &FileStat,
}

export function (mutable de: DirEntry_inner).name() -> string {
    return de.fs.name()
}

export function (mutable de: DirEntry_inner).is_dir() -> boolean {
    return de.fs.is_dir()
}

export function (mutable de: DirEntry_inner).type() -> FileMode {
    return de.fs.mode().type()
}

export function (de: DirEntry_inner).info() -> (FileInfo, Error) {
    return (de.fs, nil)
}

export function (de: DirEntry_inner).string() -> string {
    return fs::format_dir_entry(de)
}
