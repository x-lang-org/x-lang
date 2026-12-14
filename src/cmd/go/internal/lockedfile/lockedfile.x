// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package lockedfile creates and manipulates files whose contents should only
// change atomically.

// Translated from go1.27.5 src/cmd/go/internal/lockedfile/lockedfile.go
module lockedfile

import fmt
import io
import io.fs
import os
import runtime
import syscall
import time

// A File is a locked *os.File.
// Closing the file releases the lock.
// If the program exits while a file is locked, the operating system releases
// the lock but may not do so promptly: callers must ensure that all locked
// files are closed before exiting.
export struct File {
    export os_file: OsFile,
    closed: boolean,
    cleanup: runtime::Cleanup,
}

export function (self_recv: File).chdir() -> Error {
    return self_recv.os_file.file.chdir()
}

export function (self_recv: File).chmod(mode: os::FileMode) -> Error {
    return self_recv.os_file.file.chmod(mode)
}

export function (self_recv: File).chown(uid: integer, gid: integer) -> Error {
    return self_recv.os_file.file.chown(uid, gid)
}

export function (self_recv: File).fd() -> uintptr {
    return self_recv.os_file.file.fd()
}

export function (self_recv: File).name() -> string {
    return self_recv.os_file.file.name()
}

export function (self_recv: File).read(b: [byte]) -> (integer, Error) {
    return self_recv.os_file.file.read(b)
}

export function (self_recv: File).read_at(b: [byte], off: int64) -> (integer, Error) {
    return self_recv.os_file.file.read_at(b, off)
}

export function (self_recv: File).read_dir(n: integer) -> ([os::DirEntry], Error) {
    return self_recv.os_file.file.read_dir(n)
}

export function (self_recv: File).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.os_file.file.read_from(r)
}

export function (self_recv: File).readdir(n: integer) -> ([os::FileInfo], Error) {
    return self_recv.os_file.file.readdir(n)
}

export function (self_recv: File).readdirnames(n: integer) -> ([string], Error) {
    return self_recv.os_file.file.readdirnames(n)
}

export function (self_recv: File).seek(offset: int64, whence: integer) -> (int64, Error) {
    return self_recv.os_file.file.seek(offset, whence)
}

export function (self_recv: File).set_deadline(t: time::Time) -> Error {
    return self_recv.os_file.file.set_deadline(t)
}

export function (self_recv: File).set_read_deadline(t: time::Time) -> Error {
    return self_recv.os_file.file.set_read_deadline(t)
}

export function (self_recv: File).set_write_deadline(t: time::Time) -> Error {
    return self_recv.os_file.file.set_write_deadline(t)
}

export function (self_recv: File).stat() -> (os::FileInfo, Error) {
    return self_recv.os_file.file.stat()
}

export function (self_recv: File).sync() -> Error {
    return self_recv.os_file.file.sync()
}

export function (self_recv: File).syscall_conn() -> (syscall::RawConn, Error) {
    return self_recv.os_file.file.syscall_conn()
}

export function (self_recv: File).truncate(size: int64) -> Error {
    return self_recv.os_file.file.truncate(size)
}

export function (self_recv: File).write(b: [byte]) -> (integer, Error) {
    return self_recv.os_file.file.write(b)
}

export function (self_recv: File).write_at(b: [byte], off: int64) -> (integer, Error) {
    return self_recv.os_file.file.write_at(b, off)
}

export function (self_recv: File).write_string(s: string) -> (integer, Error) {
    return self_recv.os_file.file.write_string(s)
}

export function (self_recv: File).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.os_file.file.write_to(w)
}

// OsFile embeds a *os.File while keeping the pointer itself unexported.
// (When we close a File, it must be the same file descriptor that we opened!)
struct OsFile {
    export file: &os::File,
}

export function (self_recv: OsFile).chdir() -> Error {
    return self_recv.file.chdir()
}

export function (self_recv: OsFile).chmod(mode: os::FileMode) -> Error {
    return self_recv.file.chmod(mode)
}

export function (self_recv: OsFile).chown(uid: integer, gid: integer) -> Error {
    return self_recv.file.chown(uid, gid)
}

export function (self_recv: OsFile).close() -> Error {
    return self_recv.file.close()
}

export function (self_recv: OsFile).fd() -> uintptr {
    return self_recv.file.fd()
}

export function (self_recv: OsFile).name() -> string {
    return self_recv.file.name()
}

export function (self_recv: OsFile).read(b: [byte]) -> (integer, Error) {
    return self_recv.file.read(b)
}

export function (self_recv: OsFile).read_at(b: [byte], off: int64) -> (integer, Error) {
    return self_recv.file.read_at(b, off)
}

export function (self_recv: OsFile).read_dir(n: integer) -> ([os::DirEntry], Error) {
    return self_recv.file.read_dir(n)
}

export function (self_recv: OsFile).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.file.read_from(r)
}

export function (self_recv: OsFile).readdir(n: integer) -> ([os::FileInfo], Error) {
    return self_recv.file.readdir(n)
}

export function (self_recv: OsFile).readdirnames(n: integer) -> ([string], Error) {
    return self_recv.file.readdirnames(n)
}

export function (self_recv: OsFile).seek(offset: int64, whence: integer) -> (int64, Error) {
    return self_recv.file.seek(offset, whence)
}

export function (self_recv: OsFile).set_deadline(t: time::Time) -> Error {
    return self_recv.file.set_deadline(t)
}

export function (self_recv: OsFile).set_read_deadline(t: time::Time) -> Error {
    return self_recv.file.set_read_deadline(t)
}

export function (self_recv: OsFile).set_write_deadline(t: time::Time) -> Error {
    return self_recv.file.set_write_deadline(t)
}

export function (self_recv: OsFile).stat() -> (os::FileInfo, Error) {
    return self_recv.file.stat()
}

export function (self_recv: OsFile).sync() -> Error {
    return self_recv.file.sync()
}

export function (self_recv: OsFile).syscall_conn() -> (syscall::RawConn, Error) {
    return self_recv.file.syscall_conn()
}

export function (self_recv: OsFile).truncate(size: int64) -> Error {
    return self_recv.file.truncate(size)
}

export function (self_recv: OsFile).write(b: [byte]) -> (integer, Error) {
    return self_recv.file.write(b)
}

export function (self_recv: OsFile).write_at(b: [byte], off: int64) -> (integer, Error) {
    return self_recv.file.write_at(b, off)
}

export function (self_recv: OsFile).write_string(s: string) -> (integer, Error) {
    return self_recv.file.write_string(s)
}

export function (self_recv: OsFile).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.file.write_to(w)
}

// open_file is like os.OpenFile, but returns a locked file.
// If flag includes os.O_WRONLY or os.O_RDWR, the file is write-locked;
// otherwise, it is read-locked.
export function open_file(name: string, flag: integer, perm: fs::FileMode) -> (&File, Error) {
    let mutable f = &File {}
    let mutable err: Error = nil
    (f.os_file.file, err) = open_file_inner(name, flag, perm)
    if err != nil {
        return (nil, err)
    }
    f.cleanup = runtime::add_cleanup(f, function(file_name: string) {
        panic(fmt::sprintf("lockedfile.File %s became unreachable without a call to Close", file_name))
    }, f.os_file.file.name())
    return (f, nil)
}

// open is like os.Open, but returns a read-locked file.
export function open(name: string) -> (&File, Error) {
    return open_file(name, os::O_RDONLY, 0)
}

// create is like os.Create, but returns a write-locked file.
export function create(name: string) -> (&File, Error) {
    return open_file(name, os::O_RDWR | os::O_CREATE | os::O_TRUNC, 0o666)
}

// edit creates the named file with mode 0666 (before umask),
// but does not truncate existing contents.
// If Edit succeeds, methods on the returned File can be used for I/O.
// The associated file descriptor has mode O_RDWR and the file is write-locked.
export function edit(name: string) -> (&File, Error) {
    return open_file(name, os::O_RDWR | os::O_CREATE, 0o666)
}

// File.close unlocks and closes the underlying file.
// Close may be called multiple times; all calls after the first will return a
// non-nil error.
export function (mutable f: &File).close() -> Error {
    if f.closed {
        return &fs::PathError { op: "close", path: f.os_file.file.name(), err: fs::err_closed }
    }
    f.closed = true
    let err = close_file(f.os_file.file)
    f.cleanup.stop()
    runtime::keep_alive(f)
    return err
}

// read opens the named file with a read-lock and returns its contents.
export function read(name: string) -> ([byte], Error) {
    let (mutable f, err) = open(name)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    return io::read_all(f)
}

// write opens the named file (creating it with the given permissions if needed),
// then write-locks it and overwrites it with the given content.
export function write(name: string, content: io::Reader, perm: fs::FileMode) -> Error {
    let mutable err: Error = nil
    let mutable f: &File = nil
    (f, err) = open_file(name, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, perm)
    if err != nil {
        return err
    }
    (_, err) = io::copy(f, content)
    {
        let close_err = f.close()
        if err == nil {
            err = close_err
        }
    }
    return err
}

// transform invokes t with the result of reading the named file, with its lock
// still held.
// If t returns a nil error, Transform then writes the returned contents back to
// the file, making a best effort to preserve existing contents on error.
// t must not modify the slice passed to it.
export function transform(name: string, t: ([byte]) -> ([byte], Error)) -> Error {
    let mutable err: Error = nil
    let mutable f: &File = nil
    (f, err) = edit(name)
    if err != nil {
        return err
    }
    defer f.close()
    let mutable old: [byte] = nil
    (old, err) = io::read_all(f)
    if err != nil {
        return err
    }
    let mutable new: [byte] = nil
    (new, err) = t(old)
    if err != nil {
        return err
    }
    if new.length() > old.length() {
        {
            let (_, err) = f.os_file.file.write_at(new[old.length()..], old.length() as int64)
            if err != nil {
                f.os_file.file.truncate(old.length() as int64)
                return err
            }
        }
    }
    defer function() {
        if err != nil {
            {
                let (_, err) = f.os_file.file.write_at(old, 0)
                if err == nil {
                    f.os_file.file.truncate(old.length() as int64)
                }
            }
        }
    }()
    if new.length() >= old.length() {
        {
            let (_, err) = f.os_file.file.write_at(new[..<old.length()], 0)
            if err != nil {
                return err
            }
        }
    } else {
        {
            let (_, err) = f.os_file.file.write_at(new, 0)
            if err != nil {
                return err
            }
        }
        {
            let err = f.os_file.file.truncate(new.length() as int64)
            if err != nil {
                return err
            }
        }
    }
    return nil
}
