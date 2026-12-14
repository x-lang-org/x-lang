// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/dir_darwin.go
module os

import errors
import io
import runtime
import syscall
import unsafe

// Auxiliary information if the File describes a directory
struct DirInfo {
    dir: uintptr,
}

function (mutable d: &DirInfo).close() {
    if d.dir == 0 {
        return
    }
    closedir(d.dir)
    d.dir = 0
}

function (mutable f: &File).readdir_inner(mutable n: integer, mode: ReaddirMode) -> ([string], [DirEntry], [FileInfo], Error) {
    let mutable names: [string] = nil
    let mutable dirents: [DirEntry] = nil
    let mutable infos: [FileInfo] = nil
    let mutable d: &DirInfo = nil
    loop {
        d = f.file.dirinfo.load()
        if d != nil {
            break
        }
        let (dir, call, errno) = f.file.pfd.open_dir()
        if errno != nil {
            return (nil, nil, nil, &PathError { op: call, path: f.file.name, err: errno })
        }
        d = &DirInfo { dir: dir }
        if f.file.dirinfo.compare_and_swap(nil, d) {
            break
        }
        d.close()
    }
    let mutable size = n
    if size <= 0 {
        size = 100
        n = -1
    }
    let mutable dirent = syscall::Dirent {}
    let mutable entptr: &syscall::Dirent = nil
    while names.length() + dirents.length() + infos.length() < size or n == -1 {
        {
            let errno = readdir_r(d.dir, &dirent, &entptr)
            if errno != 0 {
                if errno == syscall::EINTR {
                    continue
                }
                return (names, dirents, infos, &PathError { op: "readdir", path: f.file.name, err: errno })
            }
        }
        if entptr == nil {
            break
        }
        if dirent.ino == 0 {
            continue
        }
        let mutable name = ((&dirent.name) as unsafe::Pointer as &[byte; syscall::Dirent {}.name.length()])[..]
        for (i, c) in name {
            if c == 0 {
                name = name[..<i]
                break
            }
        }
        if name as string == "." or name as string == ".." {
            continue
        }
        if mode == READDIR_NAME {
            names = names.appending(name as string)
        } else if mode == READDIR_DIR_ENTRY {
            let (de, err) = new_unix_dirent(f, name as string, dt_to_type(dirent.type))
            if is_not_exist(err) {
                continue
            }
            if errors::is(err, syscall::EBADF) {
                continue
            }
            if err != nil {
                return (nil, dirents, nil, err)
            }
            dirents = dirents.appending(de)
        } else {
            let (info, err) = f.lstatat(name as string)
            if is_not_exist(err) {
                continue
            }
            if err != nil {
                return (nil, nil, infos, err)
            }
            infos = infos.appending(info)
        }
        runtime::keep_alive(f)
    }
    if n > 0 and names.length() + dirents.length() + infos.length() == 0 {
        return (nil, nil, nil, io::eof)
    }
    return (names, dirents, infos, nil)
}

//go:linkname dt_to_type os.dtToType
function dt_to_type(typ: uint8) -> FileMode {
    when typ is {
        syscall::DT_BLK => {
            return MODE_DEVICE
        }
        syscall::DT_CHR => {
            return MODE_DEVICE | MODE_CHAR_DEVICE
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

//go:linkname closedir syscall.closedir
extern function closedir(dir: uintptr) -> Error

//go:linkname readdir_r syscall.readdir_r
extern function readdir_r(dir: uintptr, entry: &syscall::Dirent, result: &&syscall::Dirent) -> syscall::Errno
