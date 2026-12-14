// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || dragonfly || freebsd || (js && wasm) || wasip1 || linux || netbsd || openbsd || solaris

// Translated from go1.27.5 src/os/dir_unix.go
module os

import internal.byteorder
import internal.goarch
import io
import runtime
import sync
import syscall
import unsafe

// Auxiliary information if the File describes a directory
struct DirInfo {
    mu: sync::Mutex,
    buf: &[byte],
    nbuf: integer,
    bufp: integer,
}

// More than 5760 to work around https://golang.org/issue/24015.
const BLOCK_SIZE = 8192

//go:linkname dir_buf_pool os.dirBufPool
let mutable dir_buf_pool = sync::Pool { new: function() -> any {
    let mutable buf = ([byte])::with_length(BLOCK_SIZE)
    return &buf
} }

function (mutable d: &DirInfo).close() {
    if d.buf != nil {
        dir_buf_pool.put(d.buf)
        d.buf = nil
    }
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
        let new_d = &DirInfo {}
        if f.file.dirinfo.compare_and_swap(nil, new_d) {
            d = new_d
            break
        }
    }
    d.mu.lock()
    defer d.mu.unlock()
    if d.buf == nil {
        d.buf = assert_as<&[byte]>(dir_buf_pool.get())
    }
    if n == 0 {
        n = -1
    }
    while n != 0 {
        if d.bufp >= d.nbuf {
            d.bufp = 0
            let mutable errno: Error = nil
            (d.nbuf, errno) = f.file.pfd.read_dirent(*d.buf)
            runtime::keep_alive(f)
            if errno != nil {
                return (names, dirents, infos, &PathError { op: "readdirent", path: f.file.name, err: errno })
            }
            if d.nbuf <= 0 {
                dir_buf_pool.put(d.buf)
                d.buf = nil
                break
            }
        }
        let buf = (*d.buf)[d.bufp..<d.nbuf]
        let (reclen, mutable ok) = dirent_reclen(buf)
        if not ok or reclen > buf.length() as uint64 {
            break
        }
        let rec = buf[..<reclen]
        d.bufp += reclen as integer
        let mutable ino: uint64 = 0
        (ino, ok) = dirent_ino(rec)
        if not ok {
            break
        }
        if ino == 0 and runtime::GOOS != "linux" and runtime::GOOS != "wasip1" {
            continue
        }
        const NAMOFF = unsafe::offsetof(syscall::Dirent {}.name) as uint64
        let mutable namlen: uint64 = 0
        (namlen, ok) = dirent_namlen(rec)
        if not ok or NAMOFF + namlen > rec.length() as uint64 {
            break
        }
        let mutable name = rec[NAMOFF..<NAMOFF + namlen]
        for (i, c) in name {
            if c == 0 {
                name = name[..<i]
                break
            }
        }
        if name as string == "." or name as string == ".." {
            continue
        }
        if n > 0 {
            n -= 1
        }
        if mode == READDIR_NAME {
            names = names.appending(name as string)
        } else if mode == READDIR_DIR_ENTRY {
            let (de, err) = new_unix_dirent(f, name as string, dirent_type(rec))
            if is_not_exist(err) {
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
    }
    if n > 0 and names.length() + dirents.length() + infos.length() == 0 {
        return (nil, nil, nil, io::eof)
    }
    return (names, dirents, infos, nil)
}

//go:linkname read_int os.readInt
// read_int returns the size-bytes unsigned integer in native byte order at offset off.
function read_int(b: [byte], off: uintptr, size: uintptr) -> (uint64, boolean) {
    if b.length() < (off + size) as integer {
        return (0, false)
    }
    if goarch::BIG_ENDIAN {
        return (read_int_be(b[off..], size), true)
    }
    return (read_int_le(b[off..], size), true)
}

//go:linkname read_int_be os.readIntBE
function read_int_be(b: [byte], size: uintptr) -> uint64 {
    when size is {
        1 => {
            return b[0] as uint64
        }
        2 => {
            return byteorder::be_uint16(b) as uint64
        }
        4 => {
            return byteorder::be_uint32(b) as uint64
        }
        8 => {
            return byteorder::be_uint64(b) as uint64
        }
        _ => {
            panic("syscall: readInt with unsupported size")
        }
    }
}

//go:linkname read_int_le os.readIntLE
function read_int_le(b: [byte], size: uintptr) -> uint64 {
    when size is {
        1 => {
            return b[0] as uint64
        }
        2 => {
            return byteorder::le_uint16(b) as uint64
        }
        4 => {
            return byteorder::le_uint32(b) as uint64
        }
        8 => {
            return byteorder::le_uint64(b) as uint64
        }
        _ => {
            panic("syscall: readInt with unsupported size")
        }
    }
}
