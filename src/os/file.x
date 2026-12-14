// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package os provides a platform-independent interface to operating system
// functionality. The design is Unix-like, although the error handling is
// Go-like; failing calls return values of type error rather than error numbers.
// Often, more information is available within the error. For example,
// if a call that takes a file name fails, such as [Open] or [Stat], the error
// will include the failing file name when printed and will be of type
// [*PathError], which may be unpacked for more information.
//
// The os interface is intended to be uniform across all operating systems.
// Features not generally available appear in the system-specific package syscall.
//
// Here is a simple example, opening a file and reading some of it.
//
//	file, err := os.Open("file.go") // For read access.
//	if err != nil {
//		log.Fatal(err)
//	}
//
// If the open fails, the error string will be self-explanatory, like
//
//	open file.go: no such file or directory
//
// The file's data can then be read into a slice of bytes. Read and
// Write take their byte counts from the length of the argument slice.
//
//	data := make([]byte, 100)
//	count, err := file.Read(data)
//	if err != nil {
//		log.Fatal(err)
//	}
//	fmt.Printf("read %d bytes: %q\n", count, data[:count])
//
// # Concurrency
//
// The methods of [File] correspond to file system operations. All are
// safe for concurrent use. The maximum number of concurrent
// operations on a File may be limited by the OS or the system. The
// number should be high, but exceeding it may degrade performance or
// cause other issues.

// Translated from go1.27.5 src/os/file.go
module os

import errors
import internal.filepathlite
import internal.poll
import internal.testlog
import io
import io.fs
import runtime
import slices
import syscall
import time
import unsafe

// File.name returns the name of the file as presented to Open.
// It is safe to call Name after [Close].
export function (f: &File).name() -> string {
    return f.file.name
}

export let mutable stdin = new_file(syscall::stdin as uintptr, "/dev/stdin")

export let mutable stdout = new_file(syscall::stdout as uintptr, "/dev/stdout")

export let mutable stderr = new_file(syscall::stderr as uintptr, "/dev/stderr")

// Exactly one of O_RDONLY, O_WRONLY, or O_RDWR must be specified.
export const O_RDONLY: integer = syscall::O_RDONLY

export const O_WRONLY: integer = syscall::O_WRONLY

export const O_RDWR: integer = syscall::O_RDWR

// The remaining values may be or'ed in to control behavior.
export const O_APPEND: integer = syscall::O_APPEND

export const O_CREATE: integer = syscall::O_CREAT

export const O_EXCL: integer = syscall::O_EXCL

export const O_SYNC: integer = syscall::O_SYNC

export const O_TRUNC: integer = syscall::O_TRUNC

export const SEEK_SET: integer = 0

export const SEEK_CUR: integer = 1

export const SEEK_END: integer = 2

// LinkError records an error during a link or symlink or rename
// system call and the paths that caused it.
export struct LinkError {
    export op: string,
    export old: string,
    export new: string,
    export err: Error,
}

export function (e: &LinkError).error() -> string {
    return e.op + " " + e.old + " " + e.new + ": " + e.err.error()
}

export function (e: &LinkError).unwrap() -> Error {
    return e.err
}

// new_file returns a new `File` with the given file descriptor and name.
// The returned value will be nil if fd is not a valid file descriptor.
// NewFile's behavior differs on some platforms:
// - On Unix, if fd is in non-blocking mode, NewFile will attempt to return a pollable file.
// - On Windows, if fd is opened for asynchronous I/O (that is, `syscall::FILE_FLAG_OVERLAPPED`
// has been specified in the `syscall::create_file` call), NewFile will attempt to return a pollable
// file by associating fd with the Go runtime I/O completion port.
// The I/O operations will be performed synchronously if the association fails.
// Only pollable files support `File.set_deadline`, `File.set_read_deadline`, and `File.set_write_deadline`.
// After passing it to NewFile, fd may become invalid under the same conditions described
// in the comments of `File.fd`, and the same constraints apply.
export function new_file(fd: uintptr, name: string) -> &File {
    return new_file_from_new_file(fd, name)
}

// File.read reads up to b.length() bytes from the File and stores them in b.
// It returns the number of bytes read and any error encountered.
// At end of file, Read returns 0, io.EOF.
export function (mutable f: &File).read(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    {
        let err = f.check_valid("read")
        if err != nil {
            return (0, err)
        }
    }
    let mutable e: Error = nil
    (n, e) = f.read_inner(b)
    return (n, f.wrap_err("read", e))
}

// File.read_at reads b.length() bytes from the File starting at byte offset off.
// It returns the number of bytes read and the error, if any.
// ReadAt always returns a non-nil error when n < b.length().
// At end of file, that error is io.EOF.
export function (mutable f: &File).read_at(mutable b: [byte], mutable off: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    {
        let err = f.check_valid("read")
        if err != nil {
            return (0, err)
        }
    }
    if off < 0 {
        return (0, &PathError { op: "readat", path: f.file.name, err: errors::new("negative offset") })
    }
    while b.length() > 0 {
        let (m, e) = f.pread(b, off)
        if e != nil {
            err = f.wrap_err("read", e)
            break
        }
        n += m
        b = b[m..]
        off += m as int64
    }
    return (n, err)
}

// File.read_from implements io.ReaderFrom.
export function (mutable f: &File).read_from(r: io::Reader) -> (int64, Error) {
    let mutable n: int64 = 0
    {
        let err = f.check_valid("write")
        if err != nil {
            return (0, err)
        }
    }
    let mutable handled: boolean = false
    let mutable e: Error = nil
    (n, handled, e) = f.read_from_inner(r)
    if not handled {
        return generic_read_from(f, r)
    }
    return (n, f.wrap_err("write", e))
}

// NoReadFrom can be embedded alongside another type to
// hide the ReadFrom method of that other type.
struct NoReadFrom {}

// NoReadFrom.read_from hides another ReadFrom method.
// It should never be called.
export function (NoReadFrom).read_from(_: io::Reader) -> (int64, Error) {
    panic("can't happen")
}

// FileWithoutReadFrom implements all the methods of *File other
// than ReadFrom. This is used to permit ReadFrom to call io.Copy
// without leading to a recursive call to ReadFrom.
struct FileWithoutReadFrom {
    no_read_from: NoReadFrom,
    export file: &File,
}

export function (self_recv: FileWithoutReadFrom).chdir() -> Error {
    return self_recv.file.chdir()
}

export function (self_recv: FileWithoutReadFrom).chmod(mode: FileMode) -> Error {
    return self_recv.file.chmod(mode)
}

export function (self_recv: FileWithoutReadFrom).chown(uid: integer, gid: integer) -> Error {
    return self_recv.file.chown(uid, gid)
}

export function (self_recv: FileWithoutReadFrom).close() -> Error {
    return self_recv.file.close()
}

export function (self_recv: FileWithoutReadFrom).fd() -> uintptr {
    return self_recv.file.fd()
}

export function (self_recv: FileWithoutReadFrom).name() -> string {
    return self_recv.file.name()
}

export function (self_recv: FileWithoutReadFrom).read(b: [byte]) -> (integer, Error) {
    return self_recv.file.read(b)
}

export function (self_recv: FileWithoutReadFrom).read_at(b: [byte], off: int64) -> (integer, Error) {
    return self_recv.file.read_at(b, off)
}

export function (self_recv: FileWithoutReadFrom).read_dir(n: integer) -> ([DirEntry], Error) {
    return self_recv.file.read_dir(n)
}

export function (self_recv: FileWithoutReadFrom).readdir(n: integer) -> ([FileInfo], Error) {
    return self_recv.file.readdir(n)
}

export function (self_recv: FileWithoutReadFrom).readdirnames(n: integer) -> ([string], Error) {
    return self_recv.file.readdirnames(n)
}

export function (self_recv: FileWithoutReadFrom).seek(offset: int64, whence: integer) -> (int64, Error) {
    return self_recv.file.seek(offset, whence)
}

export function (self_recv: FileWithoutReadFrom).set_deadline(t: time::Time) -> Error {
    return self_recv.file.set_deadline(t)
}

export function (self_recv: FileWithoutReadFrom).set_read_deadline(t: time::Time) -> Error {
    return self_recv.file.set_read_deadline(t)
}

export function (self_recv: FileWithoutReadFrom).set_write_deadline(t: time::Time) -> Error {
    return self_recv.file.set_write_deadline(t)
}

export function (self_recv: FileWithoutReadFrom).stat() -> (FileInfo, Error) {
    return self_recv.file.stat()
}

export function (self_recv: FileWithoutReadFrom).sync() -> Error {
    return self_recv.file.sync()
}

export function (self_recv: FileWithoutReadFrom).syscall_conn() -> (syscall::RawConn, Error) {
    return self_recv.file.syscall_conn()
}

export function (self_recv: FileWithoutReadFrom).truncate(size: int64) -> Error {
    return self_recv.file.truncate(size)
}

export function (self_recv: FileWithoutReadFrom).write(b: [byte]) -> (integer, Error) {
    return self_recv.file.write(b)
}

export function (self_recv: FileWithoutReadFrom).write_at(b: [byte], off: int64) -> (integer, Error) {
    return self_recv.file.write_at(b, off)
}

export function (self_recv: FileWithoutReadFrom).write_string(s: string) -> (integer, Error) {
    return self_recv.file.write_string(s)
}

export function (self_recv: FileWithoutReadFrom).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.file.write_to(w)
}

function (self_recv: FileWithoutReadFrom).check_valid(op: string) -> Error {
    return self_recv.file.check_valid(op)
}

function (self_recv: FileWithoutReadFrom).chmod_inner(mode: FileMode) -> Error {
    return self_recv.file.chmod_inner(mode)
}

function (self_recv: FileWithoutReadFrom).copy_file_range(r: io::Reader) -> (int64, boolean, Error) {
    return self_recv.file.copy_file_range(r)
}

function (self_recv: FileWithoutReadFrom).fd_inner() -> uintptr {
    return self_recv.file.fd_inner()
}

function (self_recv: FileWithoutReadFrom).lstatat(name: string) -> (FileInfo, Error) {
    return self_recv.file.lstatat(name)
}

function (self_recv: FileWithoutReadFrom).lstatat_nolog(name: string) -> (FileInfo, Error) {
    return self_recv.file.lstatat_nolog(name)
}

function (self_recv: FileWithoutReadFrom).pread(b: [byte], off: int64) -> (integer, Error) {
    return self_recv.file.pread(b, off)
}

function (self_recv: FileWithoutReadFrom).pwrite(b: [byte], off: int64) -> (integer, Error) {
    return self_recv.file.pwrite(b, off)
}

function (self_recv: FileWithoutReadFrom).read_inner(b: [byte]) -> (integer, Error) {
    return self_recv.file.read_inner(b)
}

function (self_recv: FileWithoutReadFrom).read_from_inner(r: io::Reader) -> (int64, boolean, Error) {
    return self_recv.file.read_from_inner(r)
}

function (self_recv: FileWithoutReadFrom).readdir_inner(n: integer, mode: ReaddirMode) -> ([string], [DirEntry], [FileInfo], Error) {
    return self_recv.file.readdir_inner(n, mode)
}

function (self_recv: FileWithoutReadFrom).seek_inner(offset: int64, whence: integer) -> (int64, Error) {
    return self_recv.file.seek_inner(offset, whence)
}

function (self_recv: FileWithoutReadFrom).set_deadline_inner(t: time::Time) -> Error {
    return self_recv.file.set_deadline_inner(t)
}

function (self_recv: FileWithoutReadFrom).set_read_deadline_inner(t: time::Time) -> Error {
    return self_recv.file.set_read_deadline_inner(t)
}

function (self_recv: FileWithoutReadFrom).set_write_deadline_inner(t: time::Time) -> Error {
    return self_recv.file.set_write_deadline_inner(t)
}

function (self_recv: FileWithoutReadFrom).splice_to_file(r: io::Reader) -> (int64, boolean, Error) {
    return self_recv.file.splice_to_file(r)
}

function (self_recv: FileWithoutReadFrom).wrap_err(op: string, err: Error) -> Error {
    return self_recv.file.wrap_err(op, err)
}

function (self_recv: FileWithoutReadFrom).write_inner(b: [byte]) -> (integer, Error) {
    return self_recv.file.write_inner(b)
}

function (self_recv: FileWithoutReadFrom).write_to_inner(w: io::Writer) -> (int64, boolean, Error) {
    return self_recv.file.write_to_inner(w)
}

function generic_read_from(f: &File, r: io::Reader) -> (int64, Error) {
    return io::copy(FileWithoutReadFrom { file: f }, r)
}

// File.write writes b.length() bytes from b to the File.
// It returns the number of bytes written and an error, if any.
// Write returns a non-nil error when n != b.length().
export function (mutable f: &File).write(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    {
        let err = f.check_valid("write")
        if err != nil {
            return (0, err)
        }
    }
    let mutable e: Error = nil
    (n, e) = f.write_inner(b)
    if n < 0 {
        n = 0
    }
    if n != b.length() {
        err = io::err_short_write
    }
    epipecheck(f, e)
    if e != nil {
        err = f.wrap_err("write", e)
    }
    return (n, err)
}

let err_write_at_in_append_mode = errors::new("os: invalid use of WriteAt on file opened with O_APPEND")

// File.write_at writes b.length() bytes to the File starting at byte offset off.
// It returns the number of bytes written and an error, if any.
// WriteAt returns a non-nil error when n != b.length().
// If file was opened with the `O_APPEND` flag, WriteAt returns an error.
export function (mutable f: &File).write_at(mutable b: [byte], mutable off: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    {
        let err = f.check_valid("write")
        if err != nil {
            return (0, err)
        }
    }
    if f.file.append_mode {
        return (0, err_write_at_in_append_mode)
    }
    if off < 0 {
        return (0, &PathError { op: "writeat", path: f.file.name, err: errors::new("negative offset") })
    }
    while b.length() > 0 {
        let (m, e) = f.pwrite(b, off)
        if e != nil {
            err = f.wrap_err("write", e)
            break
        }
        n += m
        b = b[m..]
        off += m as int64
    }
    return (n, err)
}

// File.write_to implements io.WriterTo.
export function (mutable f: &File).write_to(w: io::Writer) -> (int64, Error) {
    let mutable n: int64 = 0
    {
        let err = f.check_valid("read")
        if err != nil {
            return (0, err)
        }
    }
    let mutable handled: boolean = false
    let mutable e: Error = nil
    (n, handled, e) = f.write_to_inner(w)
    if handled {
        return (n, f.wrap_err("read", e))
    }
    return generic_write_to(f, w)
}

// NoWriteTo can be embedded alongside another type to
// hide the WriteTo method of that other type.
struct NoWriteTo {}

// NoWriteTo.write_to hides another WriteTo method.
// It should never be called.
export function (NoWriteTo).write_to(_: io::Writer) -> (int64, Error) {
    panic("can't happen")
}

// FileWithoutWriteTo implements all the methods of *File other
// than WriteTo. This is used to permit WriteTo to call io.Copy
// without leading to a recursive call to WriteTo.
struct FileWithoutWriteTo {
    no_write_to: NoWriteTo,
    export file: &File,
}

export function (self_recv: FileWithoutWriteTo).chdir() -> Error {
    return self_recv.file.chdir()
}

export function (self_recv: FileWithoutWriteTo).chmod(mode: FileMode) -> Error {
    return self_recv.file.chmod(mode)
}

export function (self_recv: FileWithoutWriteTo).chown(uid: integer, gid: integer) -> Error {
    return self_recv.file.chown(uid, gid)
}

export function (self_recv: FileWithoutWriteTo).close() -> Error {
    return self_recv.file.close()
}

export function (self_recv: FileWithoutWriteTo).fd() -> uintptr {
    return self_recv.file.fd()
}

export function (self_recv: FileWithoutWriteTo).name() -> string {
    return self_recv.file.name()
}

export function (self_recv: FileWithoutWriteTo).read(b: [byte]) -> (integer, Error) {
    return self_recv.file.read(b)
}

export function (self_recv: FileWithoutWriteTo).read_at(b: [byte], off: int64) -> (integer, Error) {
    return self_recv.file.read_at(b, off)
}

export function (self_recv: FileWithoutWriteTo).read_dir(n: integer) -> ([DirEntry], Error) {
    return self_recv.file.read_dir(n)
}

export function (self_recv: FileWithoutWriteTo).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.file.read_from(r)
}

export function (self_recv: FileWithoutWriteTo).readdir(n: integer) -> ([FileInfo], Error) {
    return self_recv.file.readdir(n)
}

export function (self_recv: FileWithoutWriteTo).readdirnames(n: integer) -> ([string], Error) {
    return self_recv.file.readdirnames(n)
}

export function (self_recv: FileWithoutWriteTo).seek(offset: int64, whence: integer) -> (int64, Error) {
    return self_recv.file.seek(offset, whence)
}

export function (self_recv: FileWithoutWriteTo).set_deadline(t: time::Time) -> Error {
    return self_recv.file.set_deadline(t)
}

export function (self_recv: FileWithoutWriteTo).set_read_deadline(t: time::Time) -> Error {
    return self_recv.file.set_read_deadline(t)
}

export function (self_recv: FileWithoutWriteTo).set_write_deadline(t: time::Time) -> Error {
    return self_recv.file.set_write_deadline(t)
}

export function (self_recv: FileWithoutWriteTo).stat() -> (FileInfo, Error) {
    return self_recv.file.stat()
}

export function (self_recv: FileWithoutWriteTo).sync() -> Error {
    return self_recv.file.sync()
}

export function (self_recv: FileWithoutWriteTo).syscall_conn() -> (syscall::RawConn, Error) {
    return self_recv.file.syscall_conn()
}

export function (self_recv: FileWithoutWriteTo).truncate(size: int64) -> Error {
    return self_recv.file.truncate(size)
}

export function (self_recv: FileWithoutWriteTo).write(b: [byte]) -> (integer, Error) {
    return self_recv.file.write(b)
}

export function (self_recv: FileWithoutWriteTo).write_at(b: [byte], off: int64) -> (integer, Error) {
    return self_recv.file.write_at(b, off)
}

export function (self_recv: FileWithoutWriteTo).write_string(s: string) -> (integer, Error) {
    return self_recv.file.write_string(s)
}

function (self_recv: FileWithoutWriteTo).check_valid(op: string) -> Error {
    return self_recv.file.check_valid(op)
}

function (self_recv: FileWithoutWriteTo).chmod_inner(mode: FileMode) -> Error {
    return self_recv.file.chmod_inner(mode)
}

function (self_recv: FileWithoutWriteTo).copy_file_range(r: io::Reader) -> (int64, boolean, Error) {
    return self_recv.file.copy_file_range(r)
}

function (self_recv: FileWithoutWriteTo).fd_inner() -> uintptr {
    return self_recv.file.fd_inner()
}

function (self_recv: FileWithoutWriteTo).lstatat(name: string) -> (FileInfo, Error) {
    return self_recv.file.lstatat(name)
}

function (self_recv: FileWithoutWriteTo).lstatat_nolog(name: string) -> (FileInfo, Error) {
    return self_recv.file.lstatat_nolog(name)
}

function (self_recv: FileWithoutWriteTo).pread(b: [byte], off: int64) -> (integer, Error) {
    return self_recv.file.pread(b, off)
}

function (self_recv: FileWithoutWriteTo).pwrite(b: [byte], off: int64) -> (integer, Error) {
    return self_recv.file.pwrite(b, off)
}

function (self_recv: FileWithoutWriteTo).read_inner(b: [byte]) -> (integer, Error) {
    return self_recv.file.read_inner(b)
}

function (self_recv: FileWithoutWriteTo).read_from_inner(r: io::Reader) -> (int64, boolean, Error) {
    return self_recv.file.read_from_inner(r)
}

function (self_recv: FileWithoutWriteTo).readdir_inner(n: integer, mode: ReaddirMode) -> ([string], [DirEntry], [FileInfo], Error) {
    return self_recv.file.readdir_inner(n, mode)
}

function (self_recv: FileWithoutWriteTo).seek_inner(offset: int64, whence: integer) -> (int64, Error) {
    return self_recv.file.seek_inner(offset, whence)
}

function (self_recv: FileWithoutWriteTo).set_deadline_inner(t: time::Time) -> Error {
    return self_recv.file.set_deadline_inner(t)
}

function (self_recv: FileWithoutWriteTo).set_read_deadline_inner(t: time::Time) -> Error {
    return self_recv.file.set_read_deadline_inner(t)
}

function (self_recv: FileWithoutWriteTo).set_write_deadline_inner(t: time::Time) -> Error {
    return self_recv.file.set_write_deadline_inner(t)
}

function (self_recv: FileWithoutWriteTo).splice_to_file(r: io::Reader) -> (int64, boolean, Error) {
    return self_recv.file.splice_to_file(r)
}

function (self_recv: FileWithoutWriteTo).wrap_err(op: string, err: Error) -> Error {
    return self_recv.file.wrap_err(op, err)
}

function (self_recv: FileWithoutWriteTo).write_inner(b: [byte]) -> (integer, Error) {
    return self_recv.file.write_inner(b)
}

function (self_recv: FileWithoutWriteTo).write_to_inner(w: io::Writer) -> (int64, boolean, Error) {
    return self_recv.file.write_to_inner(w)
}

function generic_write_to(f: &File, w: io::Writer) -> (int64, Error) {
    return io::copy(w, FileWithoutWriteTo { file: f })
}

// File.seek sets the offset for the next Read or Write on file to offset, interpreted
// according to whence: 0 means relative to the origin of the file, 1 means
// relative to the current offset, and 2 means relative to the end.
// It returns the new offset and an error, if any.
// The behavior of Seek on a file opened with `O_APPEND` is not specified.
export function (mutable f: &File).seek(offset: int64, whence: integer) -> (int64, Error) {
    {
        let err = f.check_valid("seek")
        if err != nil {
            return (0, err)
        }
    }
    let (r, mutable e) = f.seek_inner(offset, whence)
    if e == nil and f.file.dirinfo.load() != nil and r != 0 {
        e = syscall::EISDIR
    }
    if e != nil {
        return (0, f.wrap_err("seek", e))
    }
    return (r, nil)
}

// File.write_string is like Write, but writes the contents of string s rather than
// a slice of bytes.
export function (mutable f: &File).write_string(s: string) -> (integer, Error) {
    let b = unsafe::slice(unsafe::string_data(s), s.length())
    return f.write(b)
}

// mkdir creates a new directory with the specified name and permission
// bits (before umask).
// If there is an error, it will be of type `&PathError`.
export function mkdir(name: string, perm: FileMode) -> Error {
    let long_name = fix_long_path(name)
    let mutable e = ignoring_eintr(function() -> Error {
        return syscall::mkdir(long_name, syscall_mode(perm))
    })
    if e != nil {
        return &PathError { op: "mkdir", path: name, err: e }
    }
    if not SUPPORTS_CREATE_WITH_STICKY_BIT and perm & MODE_STICKY != 0 {
        e = set_sticky_bit(name)
        if e != nil {
            remove(name)
            return e
        }
    }
    return nil
}

// set_sticky_bit adds ModeSticky to the permission bits of path, non atomic.
function set_sticky_bit(name: string) -> Error {
    let (fi, err) = stat(name)
    if err != nil {
        return err
    }
    return chmod(name, fi.mode() | MODE_STICKY)
}

// chdir changes the current working directory to the named directory.
// If there is an error, it will be of type `&PathError`.
export function chdir(dir: string) -> Error {
    {
        let e = syscall::chdir(dir)
        if e != nil {
            testlog::open(dir)
            return &PathError { op: "chdir", path: dir, err: e }
        }
    }
    if runtime::GOOS == "windows" {
        let abs = filepathlite::is_abs(dir)
        getwd_cache.mutex.lock()
        if abs {
            getwd_cache.dir = dir
        } else {
            getwd_cache.dir = ""
        }
        getwd_cache.mutex.unlock()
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

// open opens the named file for reading. If successful, methods on
// the returned file can be used for reading; the associated file
// descriptor has mode `O_RDONLY`.
// If there is an error, it will be of type `&PathError`.
export function open(name: string) -> (&File, Error) {
    return open_file(name, O_RDONLY, 0)
}

// create creates or truncates the named file. If the file already exists,
// it is truncated. If the file does not exist, it is created with mode 0o666
// (before umask). If successful, methods on the returned File can
// be used for I/O; the associated file descriptor has mode `O_RDWR`.
// The directory containing the file must already exist.
// If there is an error, it will be of type `&PathError`.
export function create(name: string) -> (&File, Error) {
    return open_file(name, O_RDWR | O_CREATE | O_TRUNC, 0o666)
}

// open_file is the generalized open call; most users will use Open
// or Create instead. It opens the named file with specified flag
// (`O_RDONLY` etc.). If the file does not exist, and the `O_CREATE` flag
// is passed, it is created with mode perm (before umask);
// the containing directory must exist. If successful,
// methods on the returned File can be used for I/O.
// If there is an error, it will be of type `&PathError`.
export function open_file(name: string, flag: integer, perm: FileMode) -> (&File, Error) {
    testlog::open(name)
    let (mutable f, err) = open_file_nolog(name, flag, perm)
    if err != nil {
        return (nil, err)
    }
    f.file.append_mode = flag & O_APPEND != 0
    return (f, nil)
}

let err_path_escapes = errors::new("path escapes from parent")

// open_dir opens a file which is assumed to be a directory. As such, it skips
// the syscalls that make the file descriptor non-blocking as these take time
// and will fail on file descriptors for directories.
function open_dir(name: string) -> (&File, Error) {
    testlog::open(name)
    return open_dir_nolog(name)
}

// rename renames (moves) oldpath to newpath.
// If newpath already exists and is not a directory, Rename replaces it.
// If newpath already exists and is a directory, Rename returns an error.
// OS-specific restrictions may apply when oldpath and newpath are in different directories.
// Even within the same directory, on non-Unix platforms Rename is not an atomic operation.
// If there is an error, it will be of type *LinkError.
export function rename(oldpath: string, newpath: string) -> Error {
    return rename_inner(oldpath, newpath)
}

// readlink returns the destination of the named symbolic link.
// If there is an error, it will be of type `&PathError`.
// If the link destination is relative, Readlink returns the relative path
// without resolving it to an absolute one.
export function readlink(name: string) -> (string, Error) {
    return readlink_inner(name)
}

// Many functions in package syscall return a count of -1 instead of 0.
// Using fixCount(call()) instead of call() corrects the count.
function fix_count(mutable n: integer, err: Error) -> (integer, Error) {
    if n < 0 {
        n = 0
    }
    return (n, err)
}

// check_wrap_err is the test hook to enable checking unexpected wrapped errors of poll.ErrFileClosing.
// It is set to true in the export_test.go for tests (including fuzz tests).
let check_wrap_err = false

// File.wrap_err wraps an error that occurred during an operation on an open file.
// It passes io.EOF through unchanged, otherwise converts
// poll.ErrFileClosing to ErrClosed and wraps the error in a PathError.
function (f: &File).wrap_err(op: string, mutable err: Error) -> Error {
    if err == nil or err == io::eof {
        return err
    }
    if err == poll::err_file_closing {
        err = err_closed
    } else if check_wrap_err and errors::is(err, poll::err_file_closing) {
        panic("unexpected error wrapping poll.ErrFileClosing: " + err.error())
    }
    return &PathError { op: op, path: f.file.name, err: err }
}

// temp_dir returns the default directory to use for temporary files.
// On Unix systems, it returns $TMPDIR if non-empty, else /tmp.
// On Windows, it uses GetTempPath, returning the first non-empty
// value from %TMP%, %TEMP%, %USERPROFILE%, or the Windows directory.
// On Plan 9, it returns /tmp.
// The directory is neither guaranteed to exist nor have accessible
// permissions.
export function temp_dir() -> string {
    return temp_dir_inner()
}

// user_cache_dir returns the default root directory to use for user-specific
// cached data. Users should create their own application-specific subdirectory
// within this one and use that.
// On Unix systems, it returns $XDG_CACHE_HOME as specified by
// https://specifications.freedesktop.org/basedir-spec/basedir-spec-latest.html if
// non-empty, else $HOME/.cache.
// On Darwin, it returns $HOME/Library/Caches.
// On Windows, it returns %LocalAppData%.
// On Plan 9, it returns $home/lib/cache.
// If the location cannot be determined (for example, $HOME is not defined) or
// the path in $XDG_CACHE_HOME is relative, then it will return an error.
export function user_cache_dir() -> (string, Error) {
    let mutable dir: string = ""
    when runtime::GOOS is {
        "windows" => {
            dir = getenv("LocalAppData")
            if dir == "" {
                return ("", errors::new("%LocalAppData% is not defined"))
            }
        }
        "darwin" | "ios" => {
            dir = getenv("HOME")
            if dir == "" {
                return ("", errors::new("$HOME is not defined"))
            }
            dir += "/Library/Caches"
        }
        "plan9" => {
            dir = getenv("home")
            if dir == "" {
                return ("", errors::new("$home is not defined"))
            }
            dir += "/lib/cache"
        }
        _ => {
            dir = getenv("XDG_CACHE_HOME")
            if dir == "" {
                dir = getenv("HOME")
                if dir == "" {
                    return ("", errors::new("neither $XDG_CACHE_HOME nor $HOME are defined"))
                }
                dir += "/.cache"
            } else if not filepathlite::is_abs(dir) {
                return ("", errors::new("path in $XDG_CACHE_HOME is relative"))
            }
        }
    }
    return (dir, nil)
}

// user_config_dir returns the default root directory to use for user-specific
// configuration data. Users should create their own application-specific
// subdirectory within this one and use that.
// On Unix systems, it returns $XDG_CONFIG_HOME as specified by
// https://specifications.freedesktop.org/basedir-spec/basedir-spec-latest.html if
// non-empty, else $HOME/.config.
// On Darwin, it returns $HOME/Library/Application Support.
// On Windows, it returns %AppData%.
// On Plan 9, it returns $home/lib.
// If the location cannot be determined (for example, $HOME is not defined) or
// the path in $XDG_CONFIG_HOME is relative, then it will return an error.
export function user_config_dir() -> (string, Error) {
    let mutable dir: string = ""
    when runtime::GOOS is {
        "windows" => {
            dir = getenv("AppData")
            if dir == "" {
                return ("", errors::new("%AppData% is not defined"))
            }
        }
        "darwin" | "ios" => {
            dir = getenv("HOME")
            if dir == "" {
                return ("", errors::new("$HOME is not defined"))
            }
            dir += "/Library/Application Support"
        }
        "plan9" => {
            dir = getenv("home")
            if dir == "" {
                return ("", errors::new("$home is not defined"))
            }
            dir += "/lib"
        }
        _ => {
            dir = getenv("XDG_CONFIG_HOME")
            if dir == "" {
                dir = getenv("HOME")
                if dir == "" {
                    return ("", errors::new("neither $XDG_CONFIG_HOME nor $HOME are defined"))
                }
                dir += "/.config"
            } else if not filepathlite::is_abs(dir) {
                return ("", errors::new("path in $XDG_CONFIG_HOME is relative"))
            }
        }
    }
    return (dir, nil)
}

// user_home_dir returns the current user's home directory.
// On Unix, including macOS, it returns the $HOME environment variable.
// On Windows, it returns %USERPROFILE%.
// On Plan 9, it returns the $home environment variable.
// If the expected variable is not set in the environment, UserHomeDir
// returns either a platform-specific default value or a non-nil error.
export function user_home_dir() -> (string, Error) {
    let mutable env = "HOME"
    let mutable enverr = "$HOME"
    when runtime::GOOS is {
        "windows" => {
            (env, enverr) = ("USERPROFILE", "%userprofile%")
        }
        "plan9" => {
            (env, enverr) = ("home", "$home")
        }
    }
    {
        let v = getenv(env)
        if v != "" {
            return (v, nil)
        }
    }
    when runtime::GOOS is {
        "android" => {
            return ("/sdcard", nil)
        }
        "ios" => {
            return ("/", nil)
        }
    }
    return ("", errors::new(enverr + " is not defined"))
}

// chmod changes the mode of the named file to mode.
// If the file is a symbolic link, it changes the mode of the link's target.
// If there is an error, it will be of type `&PathError`.
// A different subset of the mode bits are used, depending on the
// operating system.
// On Unix, the mode's permission bits, `MODE_SETUID`, `MODE_SETGID`, and
// `MODE_STICKY` are used.
// On Windows, only the 0o200 bit (owner writable) of mode is used; it
// controls whether the file's read-only attribute is set or cleared.
// The other bits are currently unused. For compatibility with Go 1.12
// and earlier, use a non-zero mode. Use mode 0o400 for a read-only
// file and 0o600 for a readable+writable file.
// On Plan 9, the mode's permission bits, `MODE_APPEND`, `MODE_EXCLUSIVE`,
// and `MODE_TEMPORARY` are used.
export function chmod(name: string, mode: FileMode) -> Error {
    return chmod_inner(name, mode)
}

// File.chmod changes the mode of the file to mode.
// If there is an error, it will be of type `&PathError`.
export function (mutable f: &File).chmod(mode: FileMode) -> Error {
    return f.chmod_inner(mode)
}

// File.set_deadline sets the read and write deadlines for a File.
// It is equivalent to calling both SetReadDeadline and SetWriteDeadline.
// Only some kinds of files support setting a deadline. Calls to SetDeadline
// for files that do not support deadlines will return ErrNoDeadline.
// On most systems ordinary files do not support deadlines, but pipes do.
// A deadline is an absolute time after which I/O operations fail with an
// error instead of blocking. The deadline applies to all future and pending
// I/O, not just the immediately following call to Read or Write.
// After a deadline has been exceeded, the connection can be refreshed
// by setting a deadline in the future.
// If the deadline is exceeded a call to Read or Write or to other I/O
// methods will return an error that wraps ErrDeadlineExceeded.
// This can be tested using errors.Is(err, os.ErrDeadlineExceeded).
// That error implements the Timeout method, and calling the Timeout
// method will return true, but there are other possible errors for which
// the Timeout will return true even if the deadline has not been exceeded.
// An idle timeout can be implemented by repeatedly extending
// the deadline after successful Read or Write calls.
// A zero value for t means I/O operations will not time out.
export function (mutable f: &File).set_deadline(t: time::Time) -> Error {
    return f.set_deadline_inner(t)
}

// File.set_read_deadline sets the deadline for future Read calls and any
// currently-blocked Read call.
// A zero value for t means Read will not time out.
// Not all files support setting deadlines; see SetDeadline.
export function (mutable f: &File).set_read_deadline(t: time::Time) -> Error {
    return f.set_read_deadline_inner(t)
}

// File.set_write_deadline sets the deadline for any future Write calls and any
// currently-blocked Write call.
// Even if Write times out, it may return n > 0, indicating that
// some of the data was successfully written.
// A zero value for t means Write will not time out.
// Not all files support setting deadlines; see SetDeadline.
export function (mutable f: &File).set_write_deadline(t: time::Time) -> Error {
    return f.set_write_deadline_inner(t)
}

// File.syscall_conn returns a raw file.
// This implements the syscall.Conn interface.
export function (mutable f: &File).syscall_conn() -> (syscall::RawConn, Error) {
    {
        let err = f.check_valid("SyscallConn")
        if err != nil {
            return (nil, err)
        }
    }
    return new_raw_conn(f)
}

// File.fd returns the system file descriptor or handle referencing the open file.
// If f is closed, the descriptor becomes invalid.
// If f is garbage collected, a finalizer may close the descriptor,
// making it invalid; see `runtime::set_finalizer` for more information on when
// a finalizer might be run.
// Do not close the returned descriptor; that could cause a later
// close of f to close an unrelated descriptor.
// Fd's behavior differs on some platforms:
// - On Unix and Windows, `File.set_deadline` methods will stop working.
// - On Windows, the file descriptor will be disassociated from the
// Go runtime I/O completion port if there are no concurrent I/O
// operations on the file.
// For most uses prefer the f.SyscallConn method.
export function (mutable f: &File).fd() -> uintptr {
    return f.fd_inner()
}

// dir_fs returns a file system (an fs.FS) for the tree of files rooted at the directory dir.
// Note that DirFS("/prefix") only guarantees that the Open calls it makes to the
// operating system will begin with "/prefix": DirFS("/prefix").Open("file") is the
// same as os.Open("/prefix/file"). So if /prefix/file is a symbolic link pointing outside
// the /prefix tree, then using DirFS does not stop the access any more than using
// os.Open does. Additionally, the root of the fs.FS returned for a relative path,
// DirFS("prefix"), will be affected by later calls to Chdir. DirFS is therefore not
// a general substitute for a chroot-style security mechanism when the directory tree
// contains arbitrary content.
// Use `Root.fs` to obtain a fs.FS that prevents escapes from the tree via symbolic links.
// The directory dir must not be "".
// The result implements [io/fs.StatFS], [io/fs.ReadFileFS], [io/fs.ReadDirFS], and
// [io/fs.ReadLinkFS].
export function dir_fs(dir: string) -> fs::FS {
    return dir as DirFS
}

type DirFS = string

export function (dir: DirFS).open(name: string) -> (fs::File, Error) {
    let (fullname, mutable err) = dir.join(name)
    if err != nil {
        return (nil, &PathError { op: "open", path: name, err: err })
    }
    let mutable f: &File = nil
    (f, err) = open(fullname)
    if err != nil {
        (assert_as<&PathError>(err)).path = name
        return (nil, err)
    }
    return (f, nil)
}

// The ReadFile method calls the `read_file` function for the file
// with the given name in the directory. The function provides
// robust handling for small files and special file systems.
// Through this method, dirFS implements [io/fs.ReadFileFS].
export function (dir: DirFS).read_file(name: string) -> ([byte], Error) {
    let (fullname, mutable err) = dir.join(name)
    if err != nil {
        return (nil, &PathError { op: "readfile", path: name, err: err })
    }
    let mutable b: [byte] = nil
    (b, err) = read_file(fullname)
    if err != nil {
        {
            let (mutable e, ok) = try_as<&PathError>(err)
            if ok {
                e.path = name
            }
        }
        return (nil, err)
    }
    return (b, nil)
}

// DirFS.read_dir reads the named directory, returning all its directory entries sorted
// by filename. Through this method, dirFS implements [io/fs.ReadDirFS].
export function (dir: DirFS).read_dir(name: string) -> ([DirEntry], Error) {
    let (fullname, mutable err) = dir.join(name)
    if err != nil {
        return (nil, &PathError { op: "readdir", path: name, err: err })
    }
    let mutable entries: [DirEntry] = nil
    (entries, err) = read_dir(fullname)
    if err != nil {
        {
            let (mutable e, ok) = try_as<&PathError>(err)
            if ok {
                e.path = name
            }
        }
        return (nil, err)
    }
    return (entries, nil)
}

export function (dir: DirFS).stat(name: string) -> (fs::FileInfo, Error) {
    let (fullname, mutable err) = dir.join(name)
    if err != nil {
        return (nil, &PathError { op: "stat", path: name, err: err })
    }
    let mutable f: FileInfo = nil
    (f, err) = stat(fullname)
    if err != nil {
        (assert_as<&PathError>(err)).path = name
        return (nil, err)
    }
    return (f, nil)
}

export function (dir: DirFS).lstat(name: string) -> (fs::FileInfo, Error) {
    let (fullname, mutable err) = dir.join(name)
    if err != nil {
        return (nil, &PathError { op: "lstat", path: name, err: err })
    }
    let mutable f: FileInfo = nil
    (f, err) = lstat(fullname)
    if err != nil {
        (assert_as<&PathError>(err)).path = name
        return (nil, err)
    }
    return (f, nil)
}

export function (dir: DirFS).read_link(name: string) -> (string, Error) {
    let (fullname, mutable err) = dir.join(name)
    if err != nil {
        return ("", &PathError { op: "readlink", path: name, err: err })
    }
    let mutable f: string = ""
    (f, err) = readlink(fullname)
    if err != nil {
        (assert_as<&PathError>(err)).path = name
        return ("", err)
    }
    return (f, nil)
}

// DirFS.join returns the path for name in dir.
function (dir: DirFS).join(mutable name: string) -> (string, Error) {
    if dir == "" {
        return ("", errors::new("os: DirFS with empty root"))
    }
    let mutable err: Error = nil
    (name, err) = filepathlite::localize(name)
    if err != nil {
        return ("", err_invalid)
    }
    if is_path_separator(dir[dir.length() - 1]) {
        return ((dir as string) + name, nil)
    }
    return ((dir as string) + (PATH_SEPARATOR as string) + name, nil)
}

// read_file reads the named file and returns the contents.
// A successful call returns err == nil, not err == EOF.
// Because ReadFile reads the whole file, it does not treat an EOF from Read
// as an error to be reported.
// If there is an error, it will be of type `&PathError`.
export function read_file(name: string) -> ([byte], Error) {
    let (mutable f, err) = open(name)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    return read_file_contents(stat_or_zero(f), f.read)
}

function stat_or_zero(mutable f: &File) -> int64 {
    {
        let (fi, err) = f.stat()
        if err == nil {
            return fi.size()
        }
    }
    return 0
}

// read_file_contents reads the contents of a file using the provided read function
// (*os.File.Read, except in tests) one or more times, until an error is seen.
// The provided size is the stat size of the file, which might be 0 for a
// /proc-like file that doesn't report a size.
function read_file_contents(stat_size: int64, read: ([byte]) -> (integer, Error)) -> ([byte], Error) {
    let zero_size = stat_size == 0
    let mutable size: integer = 0
    if stat_size as integer as int64 == stat_size {
        size = stat_size as integer
    }
    size += 1
    const MIN_BUF = 512
    if size < MIN_BUF {
        size = MIN_BUF
    }
    let mutable data = ([byte])::with_capacity(size)
    loop {
        let (n, mutable err) = read(data[data.length()..<data.capacity()])
        data = data[..<data.length() + n]
        if err != nil {
            if err == io::eof {
                err = nil
            }
            return (data, err)
        }
        let cap_remain = data.capacity() - data.length()
        if cap_remain == 0 or (zero_size and cap_remain < MIN_BUF) {
            data = slices::grow(data, MIN_BUF)
        }
    }
}

// write_file writes data to the named file, creating it if necessary.
// If the file does not exist, WriteFile creates it with permissions perm (before umask);
// otherwise WriteFile truncates it before writing, without changing permissions.
// Since WriteFile requires multiple system calls to complete, a failure mid-operation
// can leave the file in a partially written state.
export function write_file(name: string, data: [byte], perm: FileMode) -> Error {
    let (mutable f, mutable err) = open_file(name, O_WRONLY | O_CREATE | O_TRUNC, perm)
    if err != nil {
        return err
    }
    (_, err) = f.write(data)
    {
        let err1 = f.close()
        if err1 != nil and err == nil {
            err = err1
        }
    }
    return err
}
