// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/syscall/fs_js.go
module syscall

import errors
import sync
import syscall.js
import unsafe as _

// Provided by package runtime.
extern function now() -> (int64, int32)

//go:linkname js_process syscall.jsProcess
let js_process = js::global().get("process")

//go:linkname js_path syscall.jsPath
let js_path = js::global().get("path")

//go:linkname js_fs syscall.jsFS
let js_fs = js::global().get("fs")

let constants = js_fs.get("constants")

//go:linkname uint8_array syscall.uint8Array
let uint8_array = js::global().get("Uint8Array")

//go:linkname node_wronly syscall.nodeWRONLY
let node_wronly = constants.get("O_WRONLY").int()

//go:linkname node_rdwr syscall.nodeRDWR
let node_rdwr = constants.get("O_RDWR").int()

//go:linkname node_create syscall.nodeCREATE
let node_create = constants.get("O_CREAT").int()

//go:linkname node_trunc syscall.nodeTRUNC
let node_trunc = constants.get("O_TRUNC").int()

//go:linkname node_append syscall.nodeAPPEND
let node_append = constants.get("O_APPEND").int()

//go:linkname node_excl syscall.nodeEXCL
let node_excl = constants.get("O_EXCL").int()

//go:linkname node_directory syscall.nodeDIRECTORY
// NodeJS on Windows does not support O_DIRECTORY, so we default
// to -1 and assign it in init if available.
// See https://nodejs.org/docs/latest/api/fs.html#file-open-constants.
let mutable node_directory = -1

function init() {
    let o_dir = constants.get("O_DIRECTORY")
    if not o_dir.is_undefined() {
        node_directory = o_dir.int()
    }
}

struct JsFile {
    path: string,
    entries: [string],
    dir_idx: integer,
    pos: int64,
    seeked: boolean,
}

//go:linkname files_mu syscall.filesMu
let mutable files_mu: sync::Mutex

let mutable files = { 0: &JsFile {}, 1: &JsFile {}, 2: &JsFile {} }

//go:linkname fd_to_file syscall.fdToFile
function fd_to_file(fd: integer) -> (&JsFile, Error) {
    files_mu.lock()
    let (f, ok) = files[fd]
    files_mu.unlock()
    if not ok {
        return (nil, EBADF)
    }
    return (f, nil)
}

//go:linkname open syscall.Open
export function open(mutable path: string, openmode: integer, perm: uint32) -> (integer, Error) {
    {
        let err = check_path(path)
        if err != nil {
            return (0, err)
        }
    }
    let mutable flags = 0
    if openmode & O_WRONLY != 0 {
        flags |= node_wronly
    }
    if openmode & O_RDWR != 0 {
        flags |= node_rdwr
    }
    if openmode & O_CREATE != 0 {
        flags |= node_create
    }
    if openmode & O_TRUNC != 0 {
        flags |= node_trunc
    }
    if openmode & O_APPEND != 0 {
        flags |= node_append
    }
    if openmode & O_EXCL != 0 {
        flags |= node_excl
    }
    if openmode & O_SYNC != 0 {
        return (0, errors::new("syscall.Open: O_SYNC is not supported by js/wasm"))
    }
    if openmode & O_DIRECTORY != 0 {
        if node_directory != -1 {
            flags |= node_directory
        } else {
            return (0, errors::new("syscall.Open: O_DIRECTORY is not supported on Windows"))
        }
    }
    let (js_fd, err) = fs_call("open", path, flags, perm)
    if err != nil {
        return (0, err)
    }
    let fd = js_fd.int()
    let mutable entries: [string] = nil
    {
        let (stat, err) = fs_call("fstat", fd)
        if err == nil and stat.call("isDirectory").bool() {
            let (dir, err) = fs_call("readdir", path)
            if err != nil {
                return (0, err)
            }
            entries = ([string])::with_length(dir.length())
            for i in 0..<entries.length() {
                entries[i] = dir.index(i).string()
            }
        }
    }
    path = js_path.call("resolve", path).string()
    let f = &JsFile { path: path, entries: entries }
    files_mu.lock()
    files[fd] = f
    files_mu.unlock()
    return (fd, nil)
}

//go:linkname close syscall.Close
export function close(fd: integer) -> Error {
    files_mu.lock()
    files.remove(fd)
    files_mu.unlock()
    let (_, err) = fs_call("close", fd)
    return err
}

//go:linkname close_on_exec syscall.CloseOnExec
export function close_on_exec(fd: integer) {
}

//go:linkname mkdir syscall.Mkdir
export function mkdir(path: string, perm: uint32) -> Error {
    {
        let err = check_path(path)
        if err != nil {
            return err
        }
    }
    let (_, err) = fs_call("mkdir", path, perm)
    return err
}

//go:linkname read_dirent syscall.ReadDirent
export function read_dirent(fd: integer, mutable buf: [byte]) -> (integer, Error) {
    let (mutable f, err) = fd_to_file(fd)
    if err != nil {
        return (0, err)
    }
    if f.entries == nil {
        return (0, EINVAL)
    }
    let mutable n = 0
    while f.dir_idx < f.entries.length() {
        let entry = f.entries[f.dir_idx]
        let l = 2 + entry.length()
        if l > buf.length() {
            break
        }
        buf[0] = l as byte
        buf[1] = (l >> 8) as byte
        buf[2..].copy_from(entry)
        buf = buf[l..]
        n += l
        f.dir_idx += 1
    }
    return (n, nil)
}

//go:linkname set_stat syscall.setStat
function set_stat(mutable st: &Stat_t, js_st: js::Value) {
    st.dev = js_st.get("dev").int() as int64
    st.ino = js_st.get("ino").int() as uint64
    st.mode = js_st.get("mode").int() as uint32
    st.nlink = js_st.get("nlink").int() as uint32
    st.uid = js_st.get("uid").int() as uint32
    st.gid = js_st.get("gid").int() as uint32
    st.rdev = js_st.get("rdev").int() as int64
    st.size = js_st.get("size").int() as int64
    st.blksize = js_st.get("blksize").int() as int32
    st.blocks = js_st.get("blocks").int() as int32
    let atime = js_st.get("atimeMs").int() as int64
    st.atime = atime / 1000
    st.atime_nsec = atime % 1000 * 1000000
    let mtime = js_st.get("mtimeMs").int() as int64
    st.mtime = mtime / 1000
    st.mtime_nsec = mtime % 1000 * 1000000
    let ctime = js_st.get("ctimeMs").int() as int64
    st.ctime = ctime / 1000
    st.ctime_nsec = ctime % 1000 * 1000000
}

//go:linkname stat syscall.Stat
export function stat(path: string, st: &Stat_t) -> Error {
    {
        let err = check_path(path)
        if err != nil {
            return err
        }
    }
    let (js_st, err) = fs_call("stat", path)
    if err != nil {
        return err
    }
    set_stat(st, js_st)
    return nil
}

//go:linkname lstat syscall.Lstat
export function lstat(path: string, st: &Stat_t) -> Error {
    {
        let err = check_path(path)
        if err != nil {
            return err
        }
    }
    let (js_st, err) = fs_call("lstat", path)
    if err != nil {
        return err
    }
    set_stat(st, js_st)
    return nil
}

//go:linkname fstat syscall.Fstat
export function fstat(fd: integer, st: &Stat_t) -> Error {
    let (js_st, err) = fs_call("fstat", fd)
    if err != nil {
        return err
    }
    set_stat(st, js_st)
    return nil
}

//go:linkname unlink syscall.Unlink
export function unlink(path: string) -> Error {
    {
        let err = check_path(path)
        if err != nil {
            return err
        }
    }
    let (_, err) = fs_call("unlink", path)
    return err
}

//go:linkname rmdir syscall.Rmdir
export function rmdir(path: string) -> Error {
    {
        let err = check_path(path)
        if err != nil {
            return err
        }
    }
    let (_, err) = fs_call("rmdir", path)
    return err
}

//go:linkname chmod syscall.Chmod
export function chmod(path: string, mode: uint32) -> Error {
    {
        let err = check_path(path)
        if err != nil {
            return err
        }
    }
    let (_, err) = fs_call("chmod", path, mode)
    return err
}

//go:linkname fchmod syscall.Fchmod
export function fchmod(fd: integer, mode: uint32) -> Error {
    let (_, err) = fs_call("fchmod", fd, mode)
    return err
}

//go:linkname chown syscall.Chown
export function chown(path: string, uid: integer, gid: integer) -> Error {
    {
        let err = check_path(path)
        if err != nil {
            return err
        }
    }
    let (_, err) = fs_call("chown", path, uid as uint32, gid as uint32)
    return err
}

//go:linkname fchown syscall.Fchown
export function fchown(fd: integer, uid: integer, gid: integer) -> Error {
    let (_, err) = fs_call("fchown", fd, uid as uint32, gid as uint32)
    return err
}

//go:linkname lchown syscall.Lchown
export function lchown(path: string, uid: integer, gid: integer) -> Error {
    {
        let err = check_path(path)
        if err != nil {
            return err
        }
    }
    if js_fs.get("lchown").is_undefined() {
        return ENOSYS
    }
    let (_, err) = fs_call("lchown", path, uid as uint32, gid as uint32)
    return err
}

//go:linkname utimes_nano syscall.UtimesNano
export function utimes_nano(path: string, ts: [Timespec]) -> Error {
    // UTIME_OMIT value must match internal/syscall/unix/at_js.go
    const UTIME_OMIT = -0x2
    {
        let err = check_path(path)
        if err != nil {
            return err
        }
    }
    if ts.length() != 2 {
        return EINVAL
    }
    let mutable atime = ts[0].sec
    let mutable mtime = ts[1].sec
    if atime == UTIME_OMIT or mtime == UTIME_OMIT {
        let mutable st = Stat_t {}
        {
            let err = stat(path, &st)
            if err != nil {
                return err
            }
        }
        if atime == UTIME_OMIT {
            atime = st.atime
        }
        if mtime == UTIME_OMIT {
            mtime = st.mtime
        }
    }
    let (_, err) = fs_call("utimes", path, atime, mtime)
    return err
}

//go:linkname rename syscall.Rename
export function rename(from: string, to: string) -> Error {
    {
        let err = check_path(from)
        if err != nil {
            return err
        }
    }
    {
        let err = check_path(to)
        if err != nil {
            return err
        }
    }
    let (_, err) = fs_call("rename", from, to)
    return err
}

//go:linkname truncate syscall.Truncate
export function truncate(path: string, length: int64) -> Error {
    {
        let err = check_path(path)
        if err != nil {
            return err
        }
    }
    let (_, err) = fs_call("truncate", path, length)
    return err
}

//go:linkname ftruncate syscall.Ftruncate
export function ftruncate(fd: integer, length: int64) -> Error {
    let (_, err) = fs_call("ftruncate", fd, length)
    return err
}

//go:linkname getcwd syscall.Getcwd
export function getcwd(buf: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    defer recover_err(&err)
    let cwd = js_process.call("cwd").string()
    n = buf.copy_from(cwd)
    return (n, err)
}

//go:linkname chdir syscall.Chdir
export function chdir(path: string) -> Error {
    let mutable err: Error = nil
    {
        let err = check_path(path)
        if err != nil {
            return err
        }
    }
    defer recover_err(&err)
    js_process.call("chdir", path)
    return err
}

//go:linkname fchdir syscall.Fchdir
export function fchdir(fd: integer) -> Error {
    let (f, err) = fd_to_file(fd)
    if err != nil {
        return err
    }
    return chdir(f.path)
}

//go:linkname readlink syscall.Readlink
export function readlink(path: string, buf: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    {
        let err = check_path(path)
        if err != nil {
            return (0, err)
        }
    }
    let mutable dst = js::Value {}
    (dst, err) = fs_call("readlink", path)
    if err != nil {
        return (0, err)
    }
    n = buf.copy_from(dst.string())
    return (n, nil)
}

//go:linkname link syscall.Link
export function link(path: string, link: string) -> Error {
    {
        let err = check_path(path)
        if err != nil {
            return err
        }
    }
    {
        let err = check_path(link)
        if err != nil {
            return err
        }
    }
    let (_, err) = fs_call("link", path, link)
    return err
}

//go:linkname symlink syscall.Symlink
export function symlink(path: string, link: string) -> Error {
    {
        let err = check_path(path)
        if err != nil {
            return err
        }
    }
    {
        let err = check_path(link)
        if err != nil {
            return err
        }
    }
    let (_, err) = fs_call("symlink", path, link)
    return err
}

//go:linkname fsync syscall.Fsync
export function fsync(fd: integer) -> Error {
    let (_, err) = fs_call("fsync", fd)
    return err
}

//go:linkname read syscall.Read
export function read(fd: integer, b: [byte]) -> (integer, Error) {
    let (mutable f, mutable err) = fd_to_file(fd)
    if err != nil {
        return (0, err)
    }
    if f.seeked {
        let (n, err) = pread(fd, b, f.pos)
        f.pos += n as int64
        return (n, err)
    }
    let buf = uint8_array.new(b.length())
    let mutable n = js::Value {}
    (n, err) = fs_call("read", fd, buf, 0, b.length(), nil)
    if err != nil {
        return (0, err)
    }
    let n2 = n.int()
    if n2 > 0 {
        js::copy_bytes_to_go(b[..<n2], buf)
    }
    f.pos += n2 as int64
    return (n2, err)
}

//go:linkname write syscall.Write
export function write(fd: integer, b: [byte]) -> (integer, Error) {
    let (mutable f, mutable err) = fd_to_file(fd)
    if err != nil {
        return (0, err)
    }
    if f.seeked {
        let (n, err) = pwrite(fd, b, f.pos)
        f.pos += n as int64
        return (n, err)
    }
    if FAKETIME and (fd == 1 or fd == 2) {
        let n = faketime_write(fd, b)
        if n < 0 {
            return (0, errno_err((-n) as Errno))
        }
        return (n, nil)
    }
    let buf = uint8_array.new(b.length())
    js::copy_bytes_to_js(buf, b)
    let mutable n = js::Value {}
    (n, err) = fs_call("write", fd, buf, 0, b.length(), nil)
    if err != nil {
        return (0, err)
    }
    let n2 = n.int()
    f.pos += n2 as int64
    return (n2, err)
}

//go:linkname pread syscall.Pread
export function pread(fd: integer, b: [byte], offset: int64) -> (integer, Error) {
    let buf = uint8_array.new(b.length())
    let (n, err) = fs_call("read", fd, buf, 0, b.length(), offset)
    if err != nil {
        return (0, err)
    }
    let n2 = n.int()
    if n2 > 0 {
        js::copy_bytes_to_go(b[..<n2], buf)
    }
    return (n2, nil)
}

//go:linkname pwrite syscall.Pwrite
export function pwrite(fd: integer, b: [byte], offset: int64) -> (integer, Error) {
    let buf = uint8_array.new(b.length())
    js::copy_bytes_to_js(buf, b)
    let (n, err) = fs_call("write", fd, buf, 0, b.length(), offset)
    if err != nil {
        return (0, err)
    }
    return (n.int(), nil)
}

//go:linkname seek syscall.Seek
export function seek(fd: integer, offset: int64, whence: integer) -> (int64, Error) {
    let (mutable f, err) = fd_to_file(fd)
    if err != nil {
        return (0, err)
    }
    let mutable new_pos: int64 = 0
    when whence is {
        0 => {
            new_pos = offset
        }
        1 => {
            new_pos = f.pos + offset
        }
        2 => {
            let mutable st = Stat_t {}
            {
                let err = fstat(fd, &st)
                if err != nil {
                    return (0, err)
                }
            }
            new_pos = st.size + offset
        }
        _ => {
            return (0, errno_err(EINVAL))
        }
    }
    if new_pos < 0 {
        return (0, errno_err(EINVAL))
    }
    f.seeked = true
    f.dir_idx = 0
    f.pos = new_pos
    return (new_pos, nil)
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

//go:linkname fs_call syscall.fsCall
function fs_call(name: string, args: [any]...) -> (js::Value, Error) {
    struct CallResult {
        val: js::Value,
        err: Error,
    }
    let c = Channel<CallResult>::new(1)
    let f = js::func_of(function(this: js::Value, args: [js::Value]) -> any {
        let mutable res = CallResult {}
        if args.length() >= 1 {
            {
                let js_err = args[0]
                if not js_err.is_null() {
                    res.err = map_js_error(js_err)
                }
            }
        }
        res.val = js::undefined()
        if args.length() >= 2 {
            res.val = args[1]
        }
        c.send(res)
        return nil
    })
    defer f.release()
    js_fs.call(name, args.appending(f)...)
    let res = c.receive()
    return (res.val, res.err)
}

//go:linkname check_path syscall.checkPath
// check_path checks that the path is not empty and that it contains no null characters.
function check_path(path: string) -> Error {
    if path == "" {
        return EINVAL
    }
    {
        let mutable i = 0
        while i < path.length() {
            if path[i] == '\x00' {
                return EINVAL
            }
            i += 1
        }
    }
    return nil
}

//go:linkname recover_err syscall.recoverErr
function recover_err(mutable err_ptr: &Error) {
    {
        let err = recover()
        if err != nil {
            let (js_err, ok) = try_as<js::ErrorValue>(err)
            if not ok {
                panic(err)
            }
            *err_ptr = map_js_error(js_err.value)
        }
    }
}

//go:linkname map_js_error syscall.mapJSError
// map_js_error maps an error given by Node.js to the appropriate Go error.
function map_js_error(js_err: js::Value) -> Error {
    let (errno, ok) = errno_by_code[js_err.get("code").string()]
    if not ok {
        panic(js_err)
    }
    return errno_err(errno as Errno)
}
