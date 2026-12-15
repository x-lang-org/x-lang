// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package bio implements common I/O abstractions used within the Go toolchain.

// X 0.0.2 — src/cmd/internal/bio/buf.x
module bio

import bufio
import io
import log
import os

// Reader implements a seekable buffered io.Reader.
export struct Reader {
    f: &os::File,
    export reader: &bufio::Reader,
}

export function (self_recv: Reader).buffered() -> integer {
    return self_recv.reader.buffered()
}

export function (self_recv: Reader).discard(n: integer) -> (integer, Error) {
    return self_recv.reader.discard(n)
}

export function (self_recv: Reader).peek(n: integer) -> ([byte], Error) {
    return self_recv.reader.peek(n)
}

export function (self_recv: Reader).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

export function (self_recv: Reader).read_byte() -> (byte, Error) {
    return self_recv.reader.read_byte()
}

export function (self_recv: Reader).read_bytes(delim: byte) -> ([byte], Error) {
    return self_recv.reader.read_bytes(delim)
}

export function (self_recv: Reader).read_line() -> ([byte], boolean, Error) {
    return self_recv.reader.read_line()
}

export function (self_recv: Reader).read_rune() -> (int32, integer, Error) {
    return self_recv.reader.read_rune()
}

export function (self_recv: Reader).read_slice(delim: byte) -> ([byte], Error) {
    return self_recv.reader.read_slice(delim)
}

export function (self_recv: Reader).read_string(delim: byte) -> (string, Error) {
    return self_recv.reader.read_string(delim)
}

export function (self_recv: Reader).reset(r: io::Reader) {
    self_recv.reader.reset(r)
}

export function (self_recv: Reader).size() -> integer {
    return self_recv.reader.size()
}

export function (self_recv: Reader).unread_byte() -> Error {
    return self_recv.reader.unread_byte()
}

export function (self_recv: Reader).unread_rune() -> Error {
    return self_recv.reader.unread_rune()
}

export function (self_recv: Reader).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.reader.write_to(w)
}

// Writer implements a seekable buffered io.Writer.
export struct Writer {
    f: &os::File,
    export writer: &bufio::Writer,
}

export function (self_recv: Writer).available() -> integer {
    return self_recv.writer.available()
}

export function (self_recv: Writer).available_buffer() -> [byte] {
    return self_recv.writer.available_buffer()
}

export function (self_recv: Writer).buffered() -> integer {
    return self_recv.writer.buffered()
}

export function (self_recv: Writer).flush() -> Error {
    return self_recv.writer.flush()
}

export function (self_recv: Writer).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.writer.read_from(r)
}

export function (self_recv: Writer).reset(w: io::Writer) {
    self_recv.writer.reset(w)
}

export function (self_recv: Writer).size() -> integer {
    return self_recv.writer.size()
}

export function (self_recv: Writer).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

export function (self_recv: Writer).write_byte(c: byte) -> Error {
    return self_recv.writer.write_byte(c)
}

export function (self_recv: Writer).write_rune(r: int32) -> (integer, Error) {
    return self_recv.writer.write_rune(r)
}

export function (self_recv: Writer).write_string(s: string) -> (integer, Error) {
    return self_recv.writer.write_string(s)
}

// create creates the file named name and returns a Writer
// for that file.
export function create(name: string) -> (&Writer, Error) {
    let (f, err) = os::create(name)
    if err != nil {
        return (nil, err)
    }
    return (&Writer { f: f, writer: bufio::new_writer(f) }, nil)
}

// open returns a Reader for the file named name.
export function open(name: string) -> (&Reader, Error) {
    let (f, err) = os::open(name)
    if err != nil {
        return (nil, err)
    }
    return (new_reader(f), nil)
}

// new_reader returns a Reader from an open file.
export function new_reader(f: &os::File) -> &Reader {
    return &Reader { f: f, reader: bufio::new_reader(f) }
}

export function (mutable r: &Reader).must_seek(mutable offset: int64, whence: integer) -> int64 {
    if whence == 1 {
        offset -= r.reader.buffered() as int64
    }
    let (off, err) = r.f.seek(offset, whence)
    if err != nil {
        log::fatalf("seeking in output: %v", err)
    }
    r.reader.reset(r.f)
    return off
}

export function (mutable w: &Writer).must_seek(offset: int64, whence: integer) -> int64 {
    {
        let err = w.writer.flush()
        if err != nil {
            log::fatalf("writing output: %v", err)
        }
    }
    let (off, err) = w.f.seek(offset, whence)
    if err != nil {
        log::fatalf("seeking in output: %v", err)
    }
    return off
}

export function (mutable r: &Reader).offset() -> int64 {
    let (mutable off, err) = r.f.seek(0, 1)
    if err != nil {
        log::fatalf("seeking in output [0, 1]: %v", err)
    }
    off -= r.reader.buffered() as int64
    return off
}

export function (mutable w: &Writer).offset() -> int64 {
    {
        let err = w.writer.flush()
        if err != nil {
            log::fatalf("writing output: %v", err)
        }
    }
    let (off, err) = w.f.seek(0, 1)
    if err != nil {
        log::fatalf("seeking in output [0, 1]: %v", err)
    }
    return off
}

export function (mutable r: &Reader).close() -> Error {
    return r.f.close()
}

export function (mutable w: &Writer).close() -> Error {
    let mutable err = w.writer.flush()
    let err1 = w.f.close()
    if err == nil {
        err = err1
    }
    return err
}

export function (r: &Reader).file() -> &os::File {
    return r.f
}

export function (w: &Writer).file() -> &os::File {
    return w.f
}

// Reader.slice reads the next length bytes of r into a slice.
// This slice may be backed by mmap'ed memory. Currently, this memory
// will never be unmapped. The second result reports whether the
// backing memory is read-only.
export function (mutable r: &Reader).slice(length: uint64) -> ([byte], boolean, Error) {
    if length == 0 {
        return (([byte])::with_length(0), false, nil)
    }
    let (mutable data, ok) = r.slice_os(length)
    if ok {
        return (data, true, nil)
    }
    data = ([byte])::with_length(length)
    let (_, err) = io::read_full(r, data)
    if err != nil {
        return (nil, false, err)
    }
    return (data, false, nil)
}

// Reader.slice_ro returns a slice containing the next length bytes of r
// backed by a read-only mmap'd data. If the mmap cannot be
// established (limit exceeded, region too small, etc) a nil slice
// will be returned. If mmap succeeds, it will never be unmapped.
export function (mutable r: &Reader).slice_ro(length: uint64) -> [byte] {
    let (data, ok) = r.slice_os(length)
    if ok {
        return data
    }
    return nil
}
