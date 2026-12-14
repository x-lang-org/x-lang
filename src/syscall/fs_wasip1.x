// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/syscall/fs_wasip1.go
module syscall

import internal.stringslite
import runtime
import structs
import unsafe

function init() {
    set_nonblock(0, true)
    set_nonblock(1, true)
    set_nonblock(2, true)
}

alias Uintptr32 = uint32

alias Size = uint32

alias Fdflags = uint32

alias Filesize = uint64

alias Filetype_inner = uint8

alias Lookupflags = uint32

alias Oflags = uint32

alias Rights = uint64

alias Timestamp = uint64

alias Dircookie_inner = uint64

alias Filedelta = int64

alias Fstflags = uint32

struct Iovec {
    _host_layout: structs::HostLayout,
    buf: Uintptr32,
    buf_len: Size,
}

export const LOOKUP_SYMLINK_FOLLOW = 0x00000001

export const OFLAG_CREATE = 0x0001

export const OFLAG_DIRECTORY = 0x0002

export const OFLAG_EXCL = 0x0004

export const OFLAG_TRUNC = 0x0008

export const FDFLAG_APPEND = 0x0001

export const FDFLAG_DSYNC = 0x0002

export const FDFLAG_NONBLOCK = 0x0004

export const FDFLAG_RSYNC = 0x0008

export const FDFLAG_SYNC = 0x0010

export const RIGHT_FD_DATASYNC = 1

export const RIGHT_FD_READ = 2

export const RIGHT_FD_SEEK = 4

export const RIGHT_FDSTAT_SET_FLAGS = 8

export const RIGHT_FD_SYNC = 16

export const RIGHT_FD_TELL = 32

export const RIGHT_FD_WRITE = 64

export const RIGHT_FD_ADVISE = 128

export const RIGHT_FD_ALLOCATE = 256

export const RIGHT_PATH_CREATE_DIRECTORY = 512

export const RIGHT_PATH_CREATE_FILE = 1024

export const RIGHT_PATH_LINK_SOURCE = 2048

export const RIGHT_PATH_LINK_TARGET = 4096

export const RIGHT_PATH_OPEN = 8192

export const RIGHT_FD_READDIR = 16384

export const RIGHT_PATH_READLINK = 32768

export const RIGHT_PATH_RENAME_SOURCE = 65536

export const RIGHT_PATH_RENAME_TARGET = 131072

export const RIGHT_PATH_FILESTAT_GET = 262144

export const RIGHT_PATH_FILESTAT_SET_SIZE = 524288

export const RIGHT_PATH_FILESTAT_SET_TIMES = 1048576

export const RIGHT_FD_FILESTAT_GET = 2097152

export const RIGHT_FD_FILESTAT_SET_SIZE = 4194304

export const RIGHT_FD_FILESTAT_SET_TIMES = 8388608

export const RIGHT_PATH_SYMLINK = 16777216

export const RIGHT_PATH_REMOVE_DIRECTORY = 33554432

export const RIGHT_PATH_UNLINK_FILE = 67108864

export const RIGHT_POLL_FD_READWRITE = 134217728

export const RIGHT_SOCK_SHUTDOWN = 268435456

export const RIGHT_SOCK_ACCEPT = 536870912

export const WHENCE_SET = 0

export const WHENCE_CUR = 1

export const WHENCE_END = 2

export const FILESTAT_SET_ATIM = 0x0001

export const FILESTAT_SET_ATIM_NOW = 0x0002

export const FILESTAT_SET_MTIM = 0x0004

export const FILESTAT_SET_MTIM_NOW = 0x0008

// Despite the rights being defined as a 64 bits integer in the spec,
// wasmtime crashes the program if we set any of the upper 32 bits.
const FULL_RIGHTS = (~(0 as uint32)) as Rights

const READ_RIGHTS = (RIGHT_FD_READ | RIGHT_FD_READDIR) as Rights

const WRITE_RIGHTS = (RIGHT_FD_DATASYNC | RIGHT_FD_WRITE | RIGHT_FD_ALLOCATE | RIGHT_PATH_FILESTAT_SET_SIZE) as Rights

// Some runtimes have very strict expectations when it comes to which
// rights can be enabled on files opened by path_open. The fileRights
// constant is used as a mask to retain only bits for operations that
// are supported on files.
const FILE_RIGHTS: Rights = RIGHT_FD_DATASYNC | RIGHT_FD_READ | RIGHT_FD_SEEK | RIGHT_FDSTAT_SET_FLAGS | RIGHT_FD_SYNC | RIGHT_FD_TELL | RIGHT_FD_WRITE | RIGHT_FD_ADVISE | RIGHT_FD_ALLOCATE | RIGHT_PATH_CREATE_DIRECTORY | RIGHT_PATH_CREATE_FILE | RIGHT_PATH_LINK_SOURCE | RIGHT_PATH_LINK_TARGET | RIGHT_PATH_OPEN | RIGHT_FD_READDIR | RIGHT_PATH_READLINK | RIGHT_PATH_RENAME_SOURCE | RIGHT_PATH_RENAME_TARGET | RIGHT_PATH_FILESTAT_GET | RIGHT_PATH_FILESTAT_SET_SIZE | RIGHT_PATH_FILESTAT_SET_TIMES | RIGHT_FD_FILESTAT_GET | RIGHT_FD_FILESTAT_SET_SIZE | RIGHT_FD_FILESTAT_SET_TIMES | RIGHT_PATH_SYMLINK | RIGHT_PATH_REMOVE_DIRECTORY | RIGHT_PATH_UNLINK_FILE | RIGHT_POLL_FD_READWRITE

// Runtimes like wasmtime and wasmedge will refuse to open directories
// if the rights requested by the application exceed the operations that
// can be performed on a directory.
const DIR_RIGHTS: Rights = RIGHT_FD_SEEK | RIGHT_FDSTAT_SET_FLAGS | RIGHT_FD_SYNC | RIGHT_PATH_CREATE_DIRECTORY | RIGHT_PATH_CREATE_FILE | RIGHT_PATH_LINK_SOURCE | RIGHT_PATH_LINK_TARGET | RIGHT_PATH_OPEN | RIGHT_FD_READDIR | RIGHT_PATH_READLINK | RIGHT_PATH_RENAME_SOURCE | RIGHT_PATH_RENAME_TARGET | RIGHT_PATH_FILESTAT_GET | RIGHT_PATH_FILESTAT_SET_SIZE | RIGHT_PATH_FILESTAT_SET_TIMES | RIGHT_FD_FILESTAT_GET | RIGHT_FD_FILESTAT_SET_TIMES | RIGHT_PATH_SYMLINK | RIGHT_PATH_REMOVE_DIRECTORY | RIGHT_PATH_UNLINK_FILE

// https://github.com/WebAssembly/WASI/blob/a2b96e81c0586125cc4dc79a5be0b78d9a059925/legacy/preview1/docs.md#-fd_closefd-fd---result-errno
//go:wasmimport wasi_snapshot_preview1 fd_close
//go:noescape
extern function fd_close(fd: int32) -> Errno

// https://github.com/WebAssembly/WASI/blob/a2b96e81c0586125cc4dc79a5be0b78d9a059925/legacy/preview1/docs.md#-fd_filestat_set_sizefd-fd-size-filesize---result-errno
//go:wasmimport wasi_snapshot_preview1 fd_filestat_set_size
//go:noescape
extern function fd_filestat_set_size(fd: int32, set_size: Filesize) -> Errno

// https://github.com/WebAssembly/WASI/blob/a2b96e81c0586125cc4dc79a5be0b78d9a059925/legacy/preview1/docs.md#-fd_preadfd-fd-iovs-iovec_array-offset-filesize---resultsize-errno
//go:wasmimport wasi_snapshot_preview1 fd_pread
//go:noescape
extern function fd_pread(fd: int32, iovs: &Iovec, iovs_len: Size, offset: Filesize, nread: &Size) -> Errno

//go:wasmimport wasi_snapshot_preview1 fd_pwrite
//go:noescape
extern function fd_pwrite(fd: int32, iovs: &Iovec, iovs_len: Size, offset: Filesize, nwritten: &Size) -> Errno

//go:wasmimport wasi_snapshot_preview1 fd_read
//go:noescape
extern function fd_read(fd: int32, iovs: &Iovec, iovs_len: Size, nread: &Size) -> Errno

//go:wasmimport wasi_snapshot_preview1 fd_readdir
//go:noescape
extern function fd_readdir(fd: int32, buf: &byte, buf_len: Size, cookie: Dircookie_inner, nwritten: &Size) -> Errno

//go:wasmimport wasi_snapshot_preview1 fd_seek
//go:noescape
extern function fd_seek(fd: int32, offset: Filedelta, whence: uint32, newoffset: &Filesize) -> Errno

// https://github.com/WebAssembly/WASI/blob/a2b96e81c0586125cc4dc79a5be0b78d9a059925/legacy/preview1/docs.md#-fd_fdstat_set_rightsfd-fd-fs_rights_base-rights-fs_rights_inheriting-rights---result-errno
//go:wasmimport wasi_snapshot_preview1 fd_fdstat_set_rights
//go:noescape
extern function fd_fdstat_set_rights(fd: int32, rights_base: Rights, rights_inheriting: Rights) -> Errno

//go:wasmimport wasi_snapshot_preview1 fd_filestat_get
//go:noescape
extern function fd_filestat_get(fd: int32, buf: unsafe::Pointer) -> Errno

//go:wasmimport wasi_snapshot_preview1 fd_write
//go:noescape
extern function fd_write(fd: int32, iovs: &Iovec, iovs_len: Size, nwritten: &Size) -> Errno

//go:wasmimport wasi_snapshot_preview1 fd_sync
//go:noescape
extern function fd_sync(fd: int32) -> Errno

//go:wasmimport wasi_snapshot_preview1 path_create_directory
//go:noescape
extern function path_create_directory(fd: int32, path: &byte, path_len: Size) -> Errno

//go:wasmimport wasi_snapshot_preview1 path_filestat_get
//go:noescape
extern function path_filestat_get(fd: int32, flags: Lookupflags, path: &byte, path_len: Size, buf: unsafe::Pointer) -> Errno

//go:wasmimport wasi_snapshot_preview1 path_filestat_set_times
//go:noescape
extern function path_filestat_set_times(fd: int32, flags: Lookupflags, path: &byte, path_len: Size, atim: Timestamp, mtim: Timestamp, fstflags: Fstflags) -> Errno

//go:wasmimport wasi_snapshot_preview1 path_link
//go:noescape
extern function path_link(old_fd: int32, old_flags: Lookupflags, old_path: &byte, old_path_len: Size, new_fd: int32, new_path: &byte, new_path_len: Size) -> Errno

//go:wasmimport wasi_snapshot_preview1 path_readlink
//go:noescape
extern function path_readlink(fd: int32, path: &byte, path_len: Size, buf: &byte, buf_len: Size, nwritten: &Size) -> Errno

//go:wasmimport wasi_snapshot_preview1 path_remove_directory
//go:noescape
extern function path_remove_directory(fd: int32, path: &byte, path_len: Size) -> Errno

//go:wasmimport wasi_snapshot_preview1 path_rename
//go:noescape
extern function path_rename(old_fd: int32, old_path: &byte, old_path_len: Size, new_fd: int32, new_path: &byte, new_path_len: Size) -> Errno

//go:wasmimport wasi_snapshot_preview1 path_symlink
//go:noescape
extern function path_symlink(old_path: &byte, old_path_len: Size, fd: int32, new_path: &byte, new_path_len: Size) -> Errno

//go:wasmimport wasi_snapshot_preview1 path_unlink_file
//go:noescape
extern function path_unlink_file(fd: int32, path: &byte, path_len: Size) -> Errno

//go:wasmimport wasi_snapshot_preview1 path_open
//go:noescape
extern function path_open(root_fd: int32, dirflags: Lookupflags, path: &byte, path_len: Size, oflags: Oflags, fs_rights_base: Rights, fs_rights_inheriting: Rights, fs_flags: Fdflags, fd: &int32) -> Errno

//go:linkname random_get_inner syscall.random_get
//go:wasmimport wasi_snapshot_preview1 random_get
//go:noescape
extern function random_get_inner(buf: &byte, buf_len: Size) -> Errno

// https://github.com/WebAssembly/WASI/blob/a2b96e81c0586125cc4dc79a5be0b78d9a059925/legacy/preview1/docs.md#-fdstat-record
// fdflags must be at offset 2, hence the uint16 type rather than the
// fdflags (uint32) type.
struct Fdstat {
    _host_layout: structs::HostLayout,
    filetype: Filetype_inner,
    fdflags: uint16,
    rights_base: Rights,
    rights_inheriting: Rights,
}

//go:wasmimport wasi_snapshot_preview1 fd_fdstat_get
//go:noescape
extern function fd_fdstat_get(fd: int32, buf: &Fdstat) -> Errno

//go:wasmimport wasi_snapshot_preview1 fd_fdstat_set_flags
//go:noescape
extern function fd_fdstat_set_flags(fd: int32, flags: Fdflags) -> Errno

function fd_fdstat_get_flags(fd: integer) -> (uint32, Error) {
    let mutable stat = Fdstat {}
    let errno = fd_fdstat_get(fd as int32, &stat)
    return (stat.fdflags as uint32, errno_err(errno))
}

function fd_fdstat_get_type(fd: integer) -> (uint8, Error) {
    let mutable stat = Fdstat {}
    let errno = fd_fdstat_get(fd as int32, &stat)
    return (stat.filetype, errno_err(errno))
}

alias Preopentype = uint8

const PREOPENTYPE_DIR: Preopentype = 0

struct PrestatDir {
    _host_layout: structs::HostLayout,
    pr_name_len: Size,
}

struct Prestat {
    _host_layout: structs::HostLayout,
    typ: Preopentype,
    dir: PrestatDir,
}

//go:wasmimport wasi_snapshot_preview1 fd_prestat_get
//go:noescape
extern function fd_prestat_get(fd: int32, prestat: &Prestat) -> Errno

//go:wasmimport wasi_snapshot_preview1 fd_prestat_dir_name
//go:noescape
extern function fd_prestat_dir_name(fd: int32, path: &byte, path_len: Size) -> Errno

struct Opendir {
    fd: int32,
    name: string,
}

// List of preopen directories that were exposed by the runtime. The first one
// is assumed to the be root directory of the file system, and others are seen
// as mount points at sub paths of the root.
let mutable preopens: [Opendir]

// Current working directory. We maintain this as a string and resolve paths in
// the code because wasmtime does not allow relative path lookups outside of the
// scope of a directory; a previous approach we tried consisted in maintaining
// open a file descriptor to the current directory so we could perform relative
// path lookups from that location, but it resulted in breaking path resolution
// from the current directory to its parent.
let mutable cwd: string

function init() {
    let mutable dir_name_buf = ([byte])::with_length(256)
    {
        let mutable preopen_fd = 3 as int32
        loop {
            let mutable prestat = Prestat {}
            let mutable errno = fd_prestat_get(preopen_fd, &prestat)
            if errno == EBADF {
                break
            }
            if errno == ENOTDIR or prestat.typ != PREOPENTYPE_DIR {
                preopen_fd += 1
                continue
            }
            if errno != 0 {
                panic("fd_prestat: " + errno.error())
            }
            if prestat.dir.pr_name_len as integer > dir_name_buf.length() {
                dir_name_buf = ([byte])::with_length(prestat.dir.pr_name_len)
            }
            errno = fd_prestat_dir_name(preopen_fd, &dir_name_buf[0], prestat.dir.pr_name_len)
            if errno != 0 {
                panic("fd_prestat_dir_name: " + errno.error())
            }
            preopens = preopens.appending(Opendir { fd: preopen_fd, name: dir_name_buf[..<prestat.dir.pr_name_len] as string })
            preopen_fd += 1
        }
    }
    {
        (cwd, _) = getenv("PWD")
        if cwd != "" {
            cwd = join_path("/", cwd)
        } else if preopens.length() > 0 {
            cwd = preopens[0].name
        }
    }
}

// Provided by package runtime.
extern function now() -> (int64, int32)

//go:linkname append_clean_path syscall.appendCleanPath
//go:nosplit
function append_clean_path(mutable buf: [byte], path: string, mutable lookup_parent: boolean) -> ([byte], boolean) {
    let mutable i = 0
    while i < path.length() {
        while i < path.length() and path[i] == '/' {
            i += 1
        }
        let mutable j = i
        while j < path.length() and path[j] != '/' {
            j += 1
        }
        let mutable s = path[i..<j]
        i = j
        when s is {
            "" => {
                continue
            }
            "." => {
                continue
            }
            ".." => {
                if not lookup_parent {
                    let mutable k = buf.length()
                    while k > 0 and buf[k - 1] != '/' {
                        k -= 1
                    }
                    while k > 1 and buf[k - 1] == '/' {
                        k -= 1
                    }
                    buf = buf[..<k]
                    if k == 0 {
                        lookup_parent = true
                    } else {
                        s = ""
                        continue
                    }
                }
            }
            _ => {
                lookup_parent = false
            }
        }
        if buf.length() > 0 and buf[buf.length() - 1] != '/' {
            buf = buf.appending('/')
        }
        buf = buf.extend(s)
    }
    return (buf, lookup_parent)
}

//go:linkname join_path syscall.joinPath
// join_path concatenates dir and file paths, producing a cleaned path where
// "." and ".." have been removed, unless dir is relative and the references
// to parent directories in file represented a location relative to a parent
// of dir.
// This function is used for path resolution of all wasi functions expecting
// a path argument; the returned string is heap allocated, which we may want
// to optimize in the future. Instead of returning a string, the function
// could append the result to an output buffer that the functions in this
// file can manage to have allocated on the stack (e.g. initializing to a
// fixed capacity). Since it will significantly increase code complexity,
// we prefer to optimize for readability and maintainability at this time.
function join_path(dir: string, file: string) -> string {
    let mutable buf = ([byte])::with_capacity(dir.length() + file.length() + 1)
    if is_abs(dir) {
        buf = buf.appending('/')
    }
    let mutable lookup_parent: boolean = false
    (buf, lookup_parent) = append_clean_path(buf, dir, false)
    (buf, _) = append_clean_path(buf, file, lookup_parent)
    if buf.length() == 0 {
        buf = buf.appending('.')
    }
    if buf[buf.length() - 1] != '/' and is_dir(file) {
        buf = buf.appending('/')
    }
    return unsafe::string(&buf[0], buf.length())
}

//go:linkname is_abs syscall.isAbs
function is_abs(path: string) -> boolean {
    return stringslite::has_prefix(path, "/")
}

//go:linkname is_dir syscall.isDir
function is_dir(path: string) -> boolean {
    return stringslite::has_suffix(path, "/")
}

//go:linkname prepare_path syscall.preparePath
// prepare_path returns the preopen file descriptor of the directory to perform
// path resolution from, along with the pair of pointer and length for the
// relative expression of path from the directory.
// If the path argument is not absolute, it is first appended to the current
// working directory before resolution.
function prepare_path(mutable path: string) -> (int32, &byte, Size) {
    let mutable dir_fd = (-1) as int32
    let mutable dir_name: string = ""
    let mutable dir = "/"
    if not is_abs(path) {
        dir = cwd
    }
    path = join_path(dir, path)
    for p in preopens {
        if p.name.length() > dir_name.length() and stringslite::has_prefix(path, p.name) {
            (dir_fd, dir_name) = (p.fd, p.name)
        }
    }
    path = path[dir_name.length()..]
    while is_abs(path) {
        path = path[1..]
    }
    if path.length() == 0 {
        path = "."
    }
    return (dir_fd, unsafe::string_data(path), path.length() as Size)
}

//go:linkname open syscall.Open
export function open(path: string, openmode: integer, perm: uint32) -> (integer, Error) {
    if path == "" {
        return (-1, EINVAL)
    }
    let (dir_fd, path_ptr, path_len) = prepare_path(path)
    return openat_inner(dir_fd, path_ptr, path_len, openmode, perm)
}

//go:linkname openat syscall.Openat
export function openat(dir_fd: integer, path: string, openmode: integer, perm: uint32) -> (integer, Error) {
    return openat_inner(dir_fd as int32, unsafe::string_data(path), path.length() as Size, openmode, perm)
}

//go:linkname openat_inner syscall.openat
function openat_inner(dir_fd: int32, path_ptr: &byte, path_len: Size, openmode: integer, perm: uint32) -> (integer, Error) {
    let mutable oflags: Oflags = 0
    if openmode & O_CREATE != 0 {
        oflags |= OFLAG_CREATE
    }
    if openmode & O_TRUNC != 0 {
        oflags |= OFLAG_TRUNC
    }
    if openmode & O_EXCL != 0 {
        oflags |= OFLAG_EXCL
    }
    let mutable rights: Rights = 0
    when openmode & (O_RDONLY | O_WRONLY | O_RDWR) is {
        O_RDONLY => {
            rights = FILE_RIGHTS & ~WRITE_RIGHTS
        }
        O_WRONLY => {
            rights = FILE_RIGHTS & ~READ_RIGHTS
        }
        O_RDWR => {
            rights = FILE_RIGHTS
        }
    }
    if openmode & O_DIRECTORY != 0 {
        if openmode & (O_WRONLY | O_RDWR) != 0 {
            return (-1, EISDIR)
        }
        oflags |= OFLAG_DIRECTORY
        rights &= DIR_RIGHTS
    }
    let mutable fdflags: Fdflags = 0
    if openmode & O_APPEND != 0 {
        fdflags |= FDFLAG_APPEND
    }
    if openmode & O_SYNC != 0 {
        fdflags |= FDFLAG_SYNC
    }
    let mutable lflags: Lookupflags = 0
    if openmode & O_NOFOLLOW == 0 {
        lflags = LOOKUP_SYMLINK_FOLLOW
    }
    let mutable fd: int32 = 0
    let mutable errno = path_open(dir_fd, lflags, path_ptr, path_len, oflags, rights, FILE_RIGHTS, fdflags, &fd)
    if errno == EISDIR and oflags == 0 and fdflags == 0 and rights & WRITE_RIGHTS == 0 {
        errno = path_open(dir_fd, LOOKUP_SYMLINK_FOLLOW, path_ptr, path_len, oflags | OFLAG_DIRECTORY, rights & DIR_RIGHTS, FILE_RIGHTS, fdflags, &fd)
    }
    return (fd as integer, errno_err(errno))
}

//go:linkname close syscall.Close
export function close(fd: integer) -> Error {
    let errno = fd_close(fd as int32)
    return errno_err(errno)
}

//go:linkname close_on_exec syscall.CloseOnExec
export function close_on_exec(fd: integer) {
}

//go:linkname mkdir syscall.Mkdir
export function mkdir(path: string, perm: uint32) -> Error {
    if path == "" {
        return EINVAL
    }
    let (dir_fd, path_ptr, path_len) = prepare_path(path)
    let errno = path_create_directory(dir_fd, path_ptr, path_len)
    return errno_err(errno)
}

//go:linkname read_dir syscall.ReadDir
export function read_dir(fd: integer, mutable buf: [byte], cookie: Dircookie_inner) -> (integer, Error) {
    let mutable nwritten: Size = 0
    let errno = fd_readdir(fd as int32, &buf[0], buf.length() as Size, cookie, &nwritten)
    return (nwritten as integer, errno_err(errno))
}

export struct Stat_t {
    export dev: uint64,
    export ino: uint64,
    export filetype: uint8,
    export nlink: uint64,
    export size: uint64,
    export atime: uint64,
    export mtime: uint64,
    export ctime: uint64,
    export mode: integer,
    export uid: uint32,
    export gid: uint32,
}

//go:linkname stat syscall.Stat
export function stat(path: string, st: &Stat_t) -> Error {
    if path == "" {
        return EINVAL
    }
    let (dir_fd, path_ptr, path_len) = prepare_path(path)
    let errno = path_filestat_get(dir_fd, LOOKUP_SYMLINK_FOLLOW, path_ptr, path_len, st as unsafe::Pointer)
    set_default_mode(st)
    return errno_err(errno)
}

//go:linkname lstat syscall.Lstat
export function lstat(path: string, st: &Stat_t) -> Error {
    if path == "" {
        return EINVAL
    }
    let (dir_fd, path_ptr, path_len) = prepare_path(path)
    let errno = path_filestat_get(dir_fd, 0, path_ptr, path_len, st as unsafe::Pointer)
    set_default_mode(st)
    return errno_err(errno)
}

//go:linkname fstat syscall.Fstat
export function fstat(fd: integer, st: &Stat_t) -> Error {
    let errno = fd_filestat_get(fd as int32, st as unsafe::Pointer)
    set_default_mode(st)
    return errno_err(errno)
}

//go:linkname set_default_mode syscall.setDefaultMode
function set_default_mode(mutable st: &Stat_t) {
    if st.filetype == FILETYPE_DIRECTORY {
        st.mode = 0o700
    } else {
        st.mode = 0o600
    }
}

//go:linkname unlink syscall.Unlink
export function unlink(path: string) -> Error {
    if path == "" {
        return EINVAL
    }
    let (dir_fd, path_ptr, path_len) = prepare_path(path)
    let errno = path_unlink_file(dir_fd, path_ptr, path_len)
    return errno_err(errno)
}

//go:linkname rmdir syscall.Rmdir
export function rmdir(path: string) -> Error {
    if path == "" {
        return EINVAL
    }
    let (dir_fd, path_ptr, path_len) = prepare_path(path)
    let errno = path_remove_directory(dir_fd, path_ptr, path_len)
    return errno_err(errno)
}

//go:linkname chmod syscall.Chmod
export function chmod(path: string, mode: uint32) -> Error {
    let mutable stat_1 = Stat_t {}
    return stat(path, &stat_1)
}

//go:linkname fchmod syscall.Fchmod
export function fchmod(fd: integer, mode: uint32) -> Error {
    let mutable stat = Stat_t {}
    return fstat(fd, &stat)
}

//go:linkname chown syscall.Chown
export function chown(path: string, uid: integer, gid: integer) -> Error {
    return ENOSYS
}

//go:linkname fchown syscall.Fchown
export function fchown(fd: integer, uid: integer, gid: integer) -> Error {
    return ENOSYS
}

//go:linkname lchown syscall.Lchown
export function lchown(path: string, uid: integer, gid: integer) -> Error {
    return ENOSYS
}

//go:linkname utimes_nano syscall.UtimesNano
export function utimes_nano(path: string, ts: [Timespec]) -> Error {
    // UTIME_OMIT value must match internal/syscall/unix/at_wasip1.go
    const UTIME_OMIT = -0x2
    if path == "" {
        return EINVAL
    }
    let (dir_fd, path_ptr, path_len) = prepare_path(path)
    let mutable atime = timespec_to_nsec(ts[0])
    let mutable mtime = timespec_to_nsec(ts[1])
    if ts[0].nsec == UTIME_OMIT or ts[1].nsec == UTIME_OMIT {
        let mutable st = Stat_t {}
        {
            let err = stat(path, &st)
            if err != nil {
                return err
            }
        }
        if ts[0].nsec == UTIME_OMIT {
            atime = st.atime as int64
        }
        if ts[1].nsec == UTIME_OMIT {
            mtime = st.mtime as int64
        }
    }
    let errno = path_filestat_set_times(dir_fd, LOOKUP_SYMLINK_FOLLOW, path_ptr, path_len, atime as Timestamp, mtime as Timestamp, FILESTAT_SET_ATIM | FILESTAT_SET_MTIM)
    return errno_err(errno)
}

//go:linkname rename syscall.Rename
export function rename(from: string, to: string) -> Error {
    if from == "" or to == "" {
        return EINVAL
    }
    let (old_dir_fd, old_path_ptr, old_path_len) = prepare_path(from)
    let (new_dir_fd, new_path_ptr, new_path_len) = prepare_path(to)
    let errno = path_rename(old_dir_fd, old_path_ptr, old_path_len, new_dir_fd, new_path_ptr, new_path_len)
    return errno_err(errno)
}

//go:linkname truncate syscall.Truncate
export function truncate(path: string, length: int64) -> Error {
    if path == "" {
        return EINVAL
    }
    let (fd, err) = open(path, O_WRONLY, 0)
    if err != nil {
        return err
    }
    defer close(fd)
    return ftruncate(fd, length)
}

//go:linkname ftruncate syscall.Ftruncate
export function ftruncate(fd: integer, length: int64) -> Error {
    let errno = fd_filestat_set_size(fd as int32, length as Filesize)
    return errno_err(errno)
}

export const IMPLEMENTS_GETWD = true

//go:linkname getwd syscall.Getwd
export function getwd() -> (string, Error) {
    return (cwd, nil)
}

//go:linkname chdir syscall.Chdir
export function chdir(mutable path: string) -> Error {
    if path == "" {
        return EINVAL
    }
    let mutable dir = "/"
    if not is_abs(path) {
        dir = cwd
    }
    path = join_path(dir, path)
    let mutable stat = Stat_t {}
    let (dir_fd, path_ptr, path_len) = prepare_path(path)
    let errno = path_filestat_get(dir_fd, LOOKUP_SYMLINK_FOLLOW, path_ptr, path_len, (&stat) as unsafe::Pointer)
    if errno != 0 {
        return errno_err(errno)
    }
    if stat.filetype != FILETYPE_DIRECTORY {
        return ENOTDIR
    }
    cwd = path
    return nil
}

//go:linkname readlink syscall.Readlink
export function readlink(path: string, mutable buf: [byte]) -> (integer, Error) {
    if path == "" {
        return (0, EINVAL)
    }
    if buf.length() == 0 {
        return (0, nil)
    }
    let (dir_fd, path_ptr, path_len) = prepare_path(path)
    let mutable nwritten: Size = 0
    let errno = path_readlink(dir_fd, path_ptr, path_len, &buf[0], buf.length() as Size, &nwritten)
    return (nwritten as integer, errno_err(errno))
}

//go:linkname link syscall.Link
export function link(path: string, link: string) -> Error {
    if path == "" or link == "" {
        return EINVAL
    }
    let (old_dir_fd, old_path_ptr, old_path_len) = prepare_path(path)
    let (new_dir_fd, new_path_ptr, new_path_len) = prepare_path(link)
    let errno = path_link(old_dir_fd, 0, old_path_ptr, old_path_len, new_dir_fd, new_path_ptr, new_path_len)
    return errno_err(errno)
}

//go:linkname symlink syscall.Symlink
export function symlink(path: string, link: string) -> Error {
    if path == "" or link == "" {
        return EINVAL
    }
    let (dir_fd, path_ptr, pathlen) = prepare_path(link)
    let errno = path_symlink(unsafe::string_data(path), path.length() as Size, dir_fd, path_ptr, pathlen)
    return errno_err(errno)
}

//go:linkname fsync syscall.Fsync
export function fsync(fd: integer) -> Error {
    let errno = fd_sync(fd as int32)
    return errno_err(errno)
}

//go:linkname make_io_vec syscall.makeIOVec
function make_io_vec(b: [byte]) -> &Iovec {
    return &Iovec { buf: unsafe::slice_data(b) as unsafe::Pointer as uintptr as Uintptr32, buf_len: b.length() as Size }
}

//go:linkname read syscall.Read
export function read(fd: integer, b: [byte]) -> (integer, Error) {
    let mutable nread: Size = 0
    let errno = fd_read(fd as int32, make_io_vec(b), 1, &nread)
    runtime::keep_alive(b)
    return (nread as integer, errno_err(errno))
}

//go:linkname write syscall.Write
export function write(fd: integer, b: [byte]) -> (integer, Error) {
    let mutable nwritten: Size = 0
    let errno = fd_write(fd as int32, make_io_vec(b), 1, &nwritten)
    runtime::keep_alive(b)
    return (nwritten as integer, errno_err(errno))
}

//go:linkname pread syscall.Pread
export function pread(fd: integer, b: [byte], offset: int64) -> (integer, Error) {
    let mutable nread: Size = 0
    let errno = fd_pread(fd as int32, make_io_vec(b), 1, offset as Filesize, &nread)
    runtime::keep_alive(b)
    return (nread as integer, errno_err(errno))
}

//go:linkname pwrite syscall.Pwrite
export function pwrite(fd: integer, b: [byte], offset: int64) -> (integer, Error) {
    let mutable nwritten: Size = 0
    let errno = fd_pwrite(fd as int32, make_io_vec(b), 1, offset as Filesize, &nwritten)
    runtime::keep_alive(b)
    return (nwritten as integer, errno_err(errno))
}

//go:linkname seek syscall.Seek
export function seek(fd: integer, offset: int64, whence: integer) -> (int64, Error) {
    let mutable newoffset: Filesize = 0
    let errno = fd_seek(fd as int32, offset as Filedelta, whence as uint32, &newoffset)
    return (newoffset as int64, errno_err(errno))
}

//go:linkname dup syscall.Dup
export function dup(fd: integer) -> (integer, Error) {
    return (0, ENOSYS)
}

//go:linkname dup2 syscall.Dup2
export function dup2(fd: integer, newfd: integer) -> Error {
    return ENOSYS
}

//go:linkname pipe syscall.Pipe
export function pipe(fd: [integer]) -> Error {
    return ENOSYS
}

//go:linkname random_get syscall.RandomGet
export function random_get(b: [byte]) -> Error {
    if b.length() as uint64 > (~(0 as Size)) as uint64 {
        return EINVAL
    }
    let errno = random_get_inner(unsafe::slice_data(b), b.length() as Size)
    return errno_err(errno)
}

//go:linkname fd_fdstat_get_flags syscall.fd_fdstat_get_flags
//go:linkname fd_fdstat_get_type syscall.fd_fdstat_get_type
