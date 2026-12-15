// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/os/dir_windows.x
module os

import internal.syscall.windows
import io
import io.fs
import runtime
import sync
import syscall
import unsafe

// Auxiliary information if the File describes a directory
struct DirInfo {
    mu: sync::Mutex,
    buf: &[byte],
    bufp: integer,
    h: syscall::Handle,
    vol: uint32,
    class: uint32,
    path: string,
}

// DIR_BUF_SIZE is the size of the dirInfo buffer.
// The buffer must be big enough to hold at least a single entry.
// The filename alone can be 512 bytes (MAX_PATH*2), and the fixed part of
// the FILE_ID_BOTH_DIR_INFO structure is 105 bytes, so dirBufSize
// should not be set below 1024 bytes (512+105+safety buffer).
// Windows 8.1 and earlier only works with buffer sizes up to 64 kB.
const DIR_BUF_SIZE = 64 * 1024

//x:linkname dir_buf_pool os.dirBufPool
let mutable dir_buf_pool = sync::Pool { new: function() -> any {
    let mutable buf = ([byte])::with_length(DIR_BUF_SIZE)
    return &buf
} }

function (mutable d: &DirInfo).close() {
    d.h = 0
    if d.buf != nil {
        dir_buf_pool.put(d.buf)
        d.buf = nil
    }
}

//x:linkname allow_read_dir_file_id_inner os.allowReadDirFileID
// allow_read_dir_file_id_inner indicates whether File.readdir should try to use FILE_ID_BOTH_DIR_INFO
// if the underlying file system supports it.
// Useful for testing purposes.
let allow_read_dir_file_id_inner = true

function (mutable d: &DirInfo).init(h: syscall::Handle) {
    d.h = h
    d.class = windows::FILE_FULL_DIRECTORY_RESTART_INFO
    let mutable flags: uint32 = 0
    let err = windows::get_volume_information_by_handle(h, nil, 0, &d.vol, nil, &flags, nil, 0)
    if err != nil {
        d.vol = 0
        return
    }
    if flags & windows::FILE_SUPPORTS_OBJECT_IDS == 0 {
        return
    }
    if allow_read_dir_file_id_inner and flags & windows::FILE_SUPPORTS_OPEN_BY_FILE_ID != 0 {
        d.class = windows::FILE_ID_BOTH_DIRECTORY_RESTART_INFO
    } else {
        (d.path, _) = windows::final_path(h, windows::FILE_NAME_OPENED)
    }
}

function (mutable file: &File).readdir_inner(mutable n: integer, mode: ReaddirMode) -> ([string], [DirEntry], [FileInfo], Error) {
    let mutable names: [string] = nil
    let mutable dirents: [DirEntry] = nil
    let mutable infos: [FileInfo] = nil
    let mutable err: Error = nil
    let mutable d: &DirInfo = nil
    loop {
        d = file.file.dirinfo.load()
        if d != nil {
            break
        }
        d = &DirInfo {}
        d.init(file.file.pfd.sysfd)
        if file.file.dirinfo.compare_and_swap(nil, d) {
            break
        }
        d.close()
    }
    d.mu.lock()
    defer d.mu.unlock()
    if d.buf == nil {
        d.buf = assert_as<&[byte]>(dir_buf_pool.get())
    }
    let want_all = n <= 0
    if want_all {
        n = -1
    }
    while n != 0 {
        if d.bufp == 0 {
            err = windows::get_file_information_by_handle_ex(file.file.pfd.sysfd, d.class, (&(*d.buf)[0]) as unsafe::Pointer as &byte, (*d.buf).length() as uint32)
            runtime::keep_alive(file)
            if err != nil {
                if err == syscall::ERROR_NO_MORE_FILES {
                    dir_buf_pool.put(d.buf)
                    d.buf = nil
                    break
                }
                if err == syscall::ERROR_FILE_NOT_FOUND and (d.class == windows::FILE_ID_BOTH_DIRECTORY_RESTART_INFO or d.class == windows::FILE_FULL_DIRECTORY_RESTART_INFO) {
                    break
                }
                {
                    let (s, _) = file.stat()
                    if s != nil and not s.is_dir() {
                        err = &PathError { op: "readdir", path: file.file.name, err: syscall::ENOTDIR }
                    } else {
                        err = &PathError { op: "GetFileInformationByHandleEx", path: file.file.name, err: err }
                    }
                }
                return (names, dirents, infos, err)
            }
            if d.class == windows::FILE_ID_BOTH_DIRECTORY_RESTART_INFO {
                d.class = windows::FILE_ID_BOTH_DIRECTORY_INFO
            } else if d.class == windows::FILE_FULL_DIRECTORY_RESTART_INFO {
                d.class = windows::FILE_FULL_DIRECTORY_INFO
            }
        }
        let mutable islast: boolean = false
        while n != 0 and not islast {
            let mutable next_entry_offset: uint32 = 0
            let mutable nameslice: [uint16] = nil
            let entry = (&(*d.buf)[d.bufp]) as unsafe::Pointer
            if d.class == windows::FILE_ID_BOTH_DIRECTORY_INFO {
                let mutable info = entry as &windows::FILE_ID_BOTH_DIR_INFO
                next_entry_offset = info.next_entry_offset
                nameslice = unsafe::slice(&info.file_name[0], info.file_name_length / 2)
            } else {
                let mutable info = entry as &windows::FILE_FULL_DIR_INFO
                next_entry_offset = info.next_entry_offset
                nameslice = unsafe::slice(&info.file_name[0], info.file_name_length / 2)
            }
            d.bufp += next_entry_offset as integer
            islast = next_entry_offset == 0
            if islast {
                d.bufp = 0
            }
            if (nameslice.length() == 1 and nameslice[0] == '.') or (nameslice.length() == 2 and nameslice[0] == '.' and nameslice[1] == '.') {
                continue
            }
            let name = syscall::utf16_to_string(nameslice)
            if mode == READDIR_NAME {
                names = names.appending(name)
            } else {
                let mutable f: &FileStat = nil
                if d.class == windows::FILE_ID_BOTH_DIRECTORY_INFO {
                    f = new_file_stat_from_file_id_both_dir_info(entry as &windows::FILE_ID_BOTH_DIR_INFO)
                } else {
                    f = new_file_stat_from_file_full_dir_info(entry as &windows::FILE_FULL_DIR_INFO)
                    if d.path != "" {
                        f.append_name_to_path = true
                        f.path = d.path
                    }
                }
                f.name_field = name
                f.vol = d.vol
                if mode == READDIR_DIR_ENTRY {
                    dirents = dirents.appending(DirEntry_inner { fs: f })
                } else {
                    infos = infos.appending(f)
                }
            }
            n -= 1
        }
    }
    if not want_all and names.length() + dirents.length() + infos.length() == 0 {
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
