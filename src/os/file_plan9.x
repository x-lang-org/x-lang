// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/file_plan9.go
module os

import internal.bytealg
import internal.poll
import internal.stringslite
import internal.testlog
import io
import runtime
import sync
import sync.atomic
import syscall
import time
import unsafe as _

//go:linkname fix_long_path os.fixLongPath
// fix_long_path is a noop on non-Windows platforms.
function fix_long_path(path: string) -> string {
    return path
}

// File_inner is the real representation of *File.
// The extra level of indirection ensures that no clients of os
// can overwrite this data, which could cause the finalizer
// to close the wrong file descriptor.
struct File_inner {
    fdmu: poll::FDMutex,
    sysfd: integer,
    name: string,
    dirinfo: atomic::Pointer<DirInfo>,
    append_mode: boolean,
}

// File.fd_inner is the Plan 9 implementation of Fd.
function (f: &File).fd_inner() -> uintptr {
    if f == nil {
        return ~(0 as uintptr)
    }
    return f.file.sysfd as uintptr
}

//go:linkname new_file_from_new_file os.newFileFromNewFile
// new_file_from_new_file is called by `new_file`.
function new_file_from_new_file(fd: uintptr, name: string) -> &File {
    let fdi = fd as integer
    if fdi < 0 {
        return nil
    }
    let f = &File { file: &File_inner { sysfd: fdi, name: name } }
    runtime::set_finalizer(f.file, (&File_inner)::close)
    return f
}

// Auxiliary information if the File describes a directory
struct DirInfo {
    mu: sync::Mutex,
    buf: [byte; syscall::STATMAX],
    nbuf: integer,
    bufp: integer,
}

function epipecheck(file: &File, e: Error) {
}

// DEV_NULL is the name of the operating system's “null device.”
// On Unix-like systems, it is "/dev/null"; on Windows, "NUL".
export const DEV_NULL = "/dev/null"

//go:linkname syscall_mode os.syscallMode
// syscall_mode returns the syscall-specific mode bits from Go's portable mode bits.
function syscall_mode(i: FileMode) -> uint32 {
    let mutable o: uint32 = 0
    o |= i.perm() as uint32
    if i & MODE_APPEND != 0 {
        o |= syscall::DMAPPEND
    }
    if i & MODE_EXCLUSIVE != 0 {
        o |= syscall::DMEXCL
    }
    if i & MODE_TEMPORARY != 0 {
        o |= syscall::DMTMP
    }
    return o
}

//go:linkname open_file_nolog os.openFileNolog
// open_file_nolog is the Plan 9 implementation of OpenFile.
function open_file_nolog(name: string, mutable flag: integer, perm: FileMode) -> (&File, Error) {
    let mutable fd: integer = 0
    let mutable e: Error = nil
    let mutable create: boolean = false
    let mutable excl: boolean = false
    let mutable trunc: boolean = false
    let mutable append: boolean = false
    if flag & O_CREATE == O_CREATE {
        flag = flag & ~O_CREATE
        create = true
    }
    if flag & O_EXCL == O_EXCL {
        excl = true
    }
    if flag & O_TRUNC == O_TRUNC {
        trunc = true
    }
    if flag & O_APPEND == O_APPEND {
        flag = flag & ~O_APPEND
        append = true
    }
    if (create and trunc) or excl {
        (fd, e) = syscall::create(name, flag, syscall_mode(perm))
    } else {
        (fd, e) = syscall::open(name, flag)
        if is_not_exist(e) and create {
            (fd, e) = syscall::create(name, flag, syscall_mode(perm))
            if e != nil {
                return (nil, &PathError { op: "create", path: name, err: e })
            }
        }
    }
    if e != nil {
        return (nil, &PathError { op: "open", path: name, err: e })
    }
    if append {
        {
            (_, e) = syscall::seek(fd, 0, io::SEEK_END)
            if e != nil {
                return (nil, &PathError { op: "seek", path: name, err: e })
            }
        }
    }
    return (new_file(fd as uintptr, name), nil)
}

//go:linkname open_dir_nolog os.openDirNolog
function open_dir_nolog(name: string) -> (&File, Error) {
    let (mutable f, mutable e) = open_file_nolog(name, O_RDONLY, 0)
    if e != nil {
        return (nil, e)
    }
    let mutable d: FileInfo = nil
    (d, e) = f.stat()
    if e != nil {
        f.close()
        return (nil, e)
    }
    if not d.is_dir() {
        f.close()
        return (nil, &PathError { op: "open", path: name, err: syscall::enotdir })
    }
    return (f, nil)
}

// File.close closes the File, rendering it unusable for I/O.
// On files that support SetDeadline, any pending I/O operations will
// be canceled and return immediately with an ErrClosed error.
// Close will return an error if it has already been called.
export function (mutable f: &File).close() -> Error {
    if f == nil {
        return err_invalid
    }
    return f.file.close()
}

function (mutable file: &File_inner).close() -> Error {
    if not file.fdmu.incref_and_close() {
        return &PathError { op: "close", path: file.name, err: err_closed }
    }
    let err = file.decref()
    runtime::set_finalizer(file, nil)
    return err
}

// File.destroy actually closes the descriptor. This is called when
// there are no remaining references, by the decref, readUnlock,
// and writeUnlock methods.
function (file: &File_inner).destroy() -> Error {
    let mutable err: Error = nil
    {
        let e = syscall::close(file.sysfd)
        if e != nil {
            err = &PathError { op: "close", path: file.name, err: e }
        }
    }
    return err
}

// File.stat returns the FileInfo structure describing file.
// If there is an error, it will be of type `&PathError`.
export function (f: &File).stat() -> (FileInfo, Error) {
    if f == nil {
        return (nil, err_invalid)
    }
    let (d, err) = dirstat(f)
    if err != nil {
        return (nil, err)
    }
    return (file_info_from_stat(d), nil)
}

// File.truncate changes the size of the file.
// It does not change the I/O offset.
// If there is an error, it will be of type `&PathError`.
export function (mutable f: &File).truncate(size: int64) -> Error {
    if f == nil {
        return err_invalid
    }
    let mutable d = syscall::Dir {}
    d.null()
    d.length = size
    let buf: [byte; syscall::STATFIXLEN] = ([byte; 49])::zero()
    let (n, mutable err) = d.marshal(buf[..])
    if err != nil {
        return &PathError { op: "truncate", path: f.file.name, err: err }
    }
    {
        let err = f.incref("truncate")
        if err != nil {
            return err
        }
    }
    defer f.file.decref()
    {
        err = syscall::fwstat(f.file.sysfd, buf[..<n])
        if err != nil {
            return &PathError { op: "truncate", path: f.file.name, err: err }
        }
    }
    return nil
}

const CHMOD_MASK = (syscall::DMAPPEND | syscall::DMEXCL | syscall::DMTMP | MODE_PERM) as uint32

function (mutable f: &File).chmod_inner(mode: FileMode) -> Error {
    if f == nil {
        return err_invalid
    }
    let mutable d = syscall::Dir {}
    let (odir, e) = dirstat(f)
    if e != nil {
        return &PathError { op: "chmod", path: f.file.name, err: e }
    }
    d.null()
    d.mode = (odir.mode & ~(CHMOD_MASK as uint32)) | (syscall_mode(mode) & CHMOD_MASK)
    let buf: [byte; syscall::STATFIXLEN] = ([byte; 49])::zero()
    let (n, mutable err) = d.marshal(buf[..])
    if err != nil {
        return &PathError { op: "chmod", path: f.file.name, err: err }
    }
    {
        let err = f.incref("chmod")
        if err != nil {
            return err
        }
    }
    defer f.file.decref()
    {
        err = syscall::fwstat(f.file.sysfd, buf[..<n])
        if err != nil {
            return &PathError { op: "chmod", path: f.file.name, err: err }
        }
    }
    return nil
}

// File.sync commits the current contents of the file to stable storage.
// Typically, this means flushing the file system's in-memory copy
// of recently written data to disk.
export function (mutable f: &File).sync() -> Error {
    if f == nil {
        return err_invalid
    }
    let mutable d = syscall::Dir {}
    d.null()
    let buf: [byte; syscall::STATFIXLEN] = ([byte; 49])::zero()
    let (n, mutable err) = d.marshal(buf[..])
    if err != nil {
        return &PathError { op: "sync", path: f.file.name, err: err }
    }
    {
        let err = f.incref("sync")
        if err != nil {
            return err
        }
    }
    defer f.file.decref()
    {
        err = syscall::fwstat(f.file.sysfd, buf[..<n])
        if err != nil {
            return &PathError { op: "sync", path: f.file.name, err: err }
        }
    }
    return nil
}

// File.read_inner reads up to b.length() bytes from the File.
// It returns the number of bytes read and an error, if any.
function (mutable f: &File).read_inner(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    {
        let err = f.file.read_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer f.file.read_unlock()
    let mutable e: Error = nil
    (n, e) = fix_count(syscall::read(f.file.sysfd, b))
    if n == 0 and b.length() > 0 and e == nil {
        return (0, io::eof)
    }
    return (n, e)
}

// File.pread reads b.length() bytes from the File starting at byte offset off.
// It returns the number of bytes read and the error, if any.
// EOF is signaled by a zero count with err set to nil.
function (mutable f: &File).pread(b: [byte], off: int64) -> (integer, Error) {
    let mutable n: integer = 0
    {
        let err = f.file.read_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer f.file.read_unlock()
    let mutable e: Error = nil
    (n, e) = fix_count(syscall::pread(f.file.sysfd, b, off))
    if n == 0 and b.length() > 0 and e == nil {
        return (0, io::eof)
    }
    return (n, e)
}

// File.write_inner writes b.length() bytes to the File.
// It returns the number of bytes written and an error, if any.
// Since Plan 9 preserves message boundaries, never allow
// a zero-byte write.
function (mutable f: &File).write_inner(b: [byte]) -> (integer, Error) {
    {
        let err = f.file.write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer f.file.write_unlock()
    if b.length() == 0 {
        return (0, nil)
    }
    return fix_count(syscall::write(f.file.sysfd, b))
}

// File.pwrite writes b.length() bytes to the File starting at byte offset off.
// It returns the number of bytes written and an error, if any.
// Since Plan 9 preserves message boundaries, never allow
// a zero-byte write.
function (mutable f: &File).pwrite(b: [byte], off: int64) -> (integer, Error) {
    {
        let err = f.file.write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer f.file.write_unlock()
    if b.length() == 0 {
        return (0, nil)
    }
    return fix_count(syscall::pwrite(f.file.sysfd, b, off))
}

// File.seek_inner sets the offset for the next Read or Write on file to offset, interpreted
// according to whence: 0 means relative to the origin of the file, 1 means
// relative to the current offset, and 2 means relative to the end.
// It returns the new offset and an error, if any.
function (mutable f: &File).seek_inner(offset: int64, whence: integer) -> (int64, Error) {
    {
        let err = f.incref("")
        if err != nil {
            return (0, err)
        }
    }
    defer f.file.decref()
    f.file.dirinfo.store(nil)
    return syscall::seek(f.file.sysfd, offset, whence)
}

//go:linkname truncate os.Truncate
// truncate changes the size of the named file.
// If the file is a symbolic link, it changes the size of the link's target.
// If there is an error, it will be of type `&PathError`.
export function truncate(name: string, size: int64) -> Error {
    let mutable d = syscall::Dir {}
    d.null()
    d.length = size
    let buf: [byte; syscall::STATFIXLEN] = ([byte; 49])::zero()
    let (n, mutable err) = d.marshal(buf[..])
    if err != nil {
        return &PathError { op: "truncate", path: name, err: err }
    }
    {
        err = syscall::wstat(name, buf[..<n])
        if err != nil {
            return &PathError { op: "truncate", path: name, err: err }
        }
    }
    return nil
}

//go:linkname remove os.Remove
// remove removes the named file or directory.
// If there is an error, it will be of type `&PathError`.
export function remove(name: string) -> Error {
    {
        let e = syscall::remove(name)
        if e != nil {
            return &PathError { op: "remove", path: name, err: e }
        }
    }
    return nil
}

//go:linkname rename_inner os.rename
function rename_inner(oldname: string, mutable newname: string) -> Error {
    let dirname = oldname[..<bytealg::last_index_byte_string(oldname, '/') + 1]
    if stringslite::has_prefix(newname, dirname) {
        newname = newname[dirname.length()..]
    } else {
        return &LinkError { op: "rename", old: oldname, new: newname, err: err_invalid }
    }
    if bytealg::last_index_byte_string(newname, '/') >= 0 {
        return &LinkError { op: "rename", old: oldname, new: newname, err: err_invalid }
    }
    let mutable d = syscall::Dir {}
    d.null()
    d.name = newname
    let buf = ([byte])::with_length(syscall::STATFIXLEN + d.name.length())
    let (n, mutable err) = d.marshal(buf[..])
    if err != nil {
        return &LinkError { op: "rename", old: oldname, new: newname, err: err }
    }
    let mutable f: FileInfo = nil
    (f, err) = stat(dirname + newname)
    if err == nil and not f.is_dir() {
        remove(dirname + newname)
    }
    {
        err = syscall::wstat(oldname, buf[..<n])
        if err != nil {
            return &LinkError { op: "rename", old: oldname, new: newname, err: err }
        }
    }
    return nil
}

//go:linkname chmod_inner os.chmod
// See docs in file.go:Chmod.
function chmod_inner(name: string, mode: FileMode) -> Error {
    let mutable d = syscall::Dir {}
    let (odir, e) = dirstat(name)
    if e != nil {
        return &PathError { op: "chmod", path: name, err: e }
    }
    d.null()
    d.mode = (odir.mode & ~(CHMOD_MASK as uint32)) | (syscall_mode(mode) & CHMOD_MASK)
    let buf: [byte; syscall::STATFIXLEN] = ([byte; 49])::zero()
    let (n, mutable err) = d.marshal(buf[..])
    if err != nil {
        return &PathError { op: "chmod", path: name, err: err }
    }
    {
        err = syscall::wstat(name, buf[..<n])
        if err != nil {
            return &PathError { op: "chmod", path: name, err: err }
        }
    }
    return nil
}

//go:linkname chtimes os.Chtimes
// chtimes changes the access and modification times of the named
// file, similar to the Unix utime() or utimes() functions.
// A zero time.Time value will leave the corresponding file time unchanged.
// The underlying filesystem may truncate or round the values to a
// less precise time unit.
// If there is an error, it will be of type `&PathError`.
export function chtimes(name: string, atime: time::Time, mtime: time::Time) -> Error {
    let mutable d = syscall::Dir {}
    d.null()
    d.atime = atime.unix() as uint32
    d.mtime = mtime.unix() as uint32
    if atime.is_zero() {
        d.atime = 0xFFFFFFFF
    }
    if mtime.is_zero() {
        d.mtime = 0xFFFFFFFF
    }
    let buf: [byte; syscall::STATFIXLEN] = ([byte; 49])::zero()
    let (n, mutable err) = d.marshal(buf[..])
    if err != nil {
        return &PathError { op: "chtimes", path: name, err: err }
    }
    {
        err = syscall::wstat(name, buf[..<n])
        if err != nil {
            return &PathError { op: "chtimes", path: name, err: err }
        }
    }
    return nil
}

//go:linkname pipe os.Pipe
// pipe returns a connected pair of Files; reads from r return bytes
// written to w. It returns the files and an error, if any.
export function pipe() -> (&File, &File, Error) {
    let p: [integer; 2] = ([integer; 2])::zero()
    {
        let e = syscall::pipe(p[0..])
        if e != nil {
            return (nil, nil, new_syscall_error("pipe", e))
        }
    }
    return (new_file(p[0] as uintptr, "|0"), new_file(p[1] as uintptr, "|1"), nil)
}

//go:linkname link os.Link
// link creates newname as a hard link to the oldname file.
// If there is an error, it will be of type *LinkError.
export function link(oldname: string, newname: string) -> Error {
    return &LinkError { op: "link", old: oldname, new: newname, err: syscall::eplan9 }
}

//go:linkname symlink os.Symlink
// symlink creates newname as a symbolic link to oldname.
// On Windows, a symlink to a non-existent oldname creates a file symlink;
// if oldname is later created as a directory the symlink will not work.
// If there is an error, it will be of type *LinkError.
export function symlink(oldname: string, newname: string) -> Error {
    return &LinkError { op: "symlink", old: oldname, new: newname, err: syscall::eplan9 }
}

//go:linkname readlink_inner os.readlink
function readlink_inner(name: string) -> (string, Error) {
    return ("", &PathError { op: "readlink", path: name, err: syscall::eplan9 })
}

//go:linkname chown os.Chown
// chown changes the numeric uid and gid of the named file.
// If the file is a symbolic link, it changes the uid and gid of the link's target.
// A uid or gid of -1 means to not change that value.
// If there is an error, it will be of type `&PathError`.
// On Windows or Plan 9, Chown always returns the `syscall::EWINDOWS` or
// `syscall::eplan9` error, wrapped in `&PathError`.
export function chown(name: string, uid: integer, gid: integer) -> Error {
    return &PathError { op: "chown", path: name, err: syscall::eplan9 }
}

//go:linkname lchown os.Lchown
// lchown changes the numeric uid and gid of the named file.
// If the file is a symbolic link, it changes the uid and gid of the link itself.
// If there is an error, it will be of type `&PathError`.
export function lchown(name: string, uid: integer, gid: integer) -> Error {
    return &PathError { op: "lchown", path: name, err: syscall::eplan9 }
}

// File.chown changes the numeric uid and gid of the named file.
// If there is an error, it will be of type `&PathError`.
export function (f: &File).chown(uid: integer, gid: integer) -> Error {
    if f == nil {
        return err_invalid
    }
    return &PathError { op: "chown", path: f.file.name, err: syscall::eplan9 }
}

//go:linkname temp_dir_inner os.tempDir
function temp_dir_inner() -> string {
    let mutable dir = getenv("TMPDIR")
    if dir == "" {
        dir = "/tmp"
    }
    return dir
}

// File.chdir changes the current working directory to the file,
// which must be a directory.
// If there is an error, it will be of type `&PathError`.
export function (mutable f: &File).chdir() -> Error {
    {
        let err = f.incref("chdir")
        if err != nil {
            return err
        }
    }
    defer f.file.decref()
    {
        let e = syscall::fchdir(f.file.sysfd)
        if e != nil {
            return &PathError { op: "chdir", path: f.file.name, err: e }
        }
    }
    {
        let log = testlog::logger()
        if log != nil {
            let (wd, err) = getwd()
            if err == nil {
                log.chdir(wd)
            }
        }
    }
    return nil
}

// File.set_deadline_inner sets the read and write deadline.
function (mutable f: &File).set_deadline_inner(_: time::Time) -> Error {
    {
        let err = f.check_valid("SetDeadline")
        if err != nil {
            return err
        }
    }
    return poll::err_no_deadline
}

// File.set_read_deadline_inner sets the read deadline.
function (mutable f: &File).set_read_deadline_inner(_: time::Time) -> Error {
    {
        let err = f.check_valid("SetReadDeadline")
        if err != nil {
            return err
        }
    }
    return poll::err_no_deadline
}

// File.set_write_deadline_inner sets the write deadline.
function (mutable f: &File).set_write_deadline_inner(_: time::Time) -> Error {
    {
        let err = f.check_valid("SetWriteDeadline")
        if err != nil {
            return err
        }
    }
    return poll::err_no_deadline
}

// File.check_valid checks whether f is valid for use, but does not prepare
// to actually use it. If f is not ready checkValid returns an appropriate
// error, perhaps incorporating the operation name op.
function (mutable f: &File).check_valid(op: string) -> Error {
    if f == nil {
        return err_invalid
    }
    {
        let err = f.incref(op)
        if err != nil {
            return err
        }
    }
    return f.file.decref()
}

struct RawConn {}

export function (c: &RawConn).control(f: (uintptr) -> unit) -> Error {
    return syscall::eplan9
}

export function (c: &RawConn).read(f: (uintptr) -> boolean) -> Error {
    return syscall::eplan9
}

export function (c: &RawConn).write(f: (uintptr) -> boolean) -> Error {
    return syscall::eplan9
}

//go:linkname new_raw_conn os.newRawConn
function new_raw_conn(file: &File) -> (&RawConn, Error) {
    return (nil, syscall::eplan9)
}

//go:linkname ignoring_eintr os.ignoringEINTR
function ignoring_eintr(fn: () -> Error) -> Error {
    return fn()
}

function ignoring_eintr2<T>(fn: () -> (T, Error)) -> (T, Error) {
    return fn()
}
