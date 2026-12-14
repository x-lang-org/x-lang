// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package iotest implements Readers and Writers useful mainly for testing.

// Translated from go1.27.5 src/testing/iotest/reader.go
module iotest

import bytes
import errors
import fmt
import io

// one_byte_reader returns a Reader that implements
// each non-empty Read by reading one byte from r.
export function one_byte_reader(r: io::Reader) -> io::Reader {
    return &OneByteReader { r: r }
}

struct OneByteReader {
    r: io::Reader,
}

export function (r: &OneByteReader).read(p: [byte]) -> (integer, Error) {
    if p.length() == 0 {
        return (0, nil)
    }
    return r.r.read(p[0..<1])
}

// half_reader returns a Reader that implements Read
// by reading half as many requested bytes from r.
export function half_reader(r: io::Reader) -> io::Reader {
    return &HalfReader { r: r }
}

struct HalfReader {
    r: io::Reader,
}

export function (r: &HalfReader).read(p: [byte]) -> (integer, Error) {
    return r.r.read(p[0..<(p.length() + 1) / 2])
}

// data_err_reader changes the way errors are handled by a Reader. Normally, a
// Reader returns an error (typically EOF) from the first Read call after the
// last piece of data is read. DataErrReader wraps a Reader and changes its
// behavior so the final error is returned along with the final data, instead
// of in the first call after the final data.
export function data_err_reader(r: io::Reader) -> io::Reader {
    return &DataErrReader { r: r, unread: nil, data: ([byte])::with_length(1024) }
}

struct DataErrReader {
    r: io::Reader,
    unread: [byte],
    data: [byte],
}

export function (mutable r: &DataErrReader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    loop {
        if r.unread.length() == 0 {
            let (n1, err1) = r.r.read(r.data)
            r.unread = r.data[0..<n1]
            err = err1
        }
        if n > 0 or err != nil {
            break
        }
        n = p.copy_from(r.unread)
        r.unread = r.unread[n..]
    }
    return (n, err)
}

// err_timeout is a fake timeout error.
export let err_timeout = errors::new("timeout")

// timeout_reader returns `err_timeout` on the second read
// with no data. Subsequent calls to read succeed.
export function timeout_reader(r: io::Reader) -> io::Reader {
    return &TimeoutReader { r: r, count: 0 }
}

struct TimeoutReader {
    r: io::Reader,
    count: integer,
}

export function (mutable r: &TimeoutReader).read(p: [byte]) -> (integer, Error) {
    r.count += 1
    if r.count == 2 {
        return (0, err_timeout)
    }
    return r.r.read(p)
}

// err_reader returns an `io::Reader` that returns 0, err from all Read calls.
export function err_reader(err: Error) -> io::Reader {
    return &ErrReader { err: err }
}

struct ErrReader {
    err: Error,
}

export function (r: &ErrReader).read(p: [byte]) -> (integer, Error) {
    return (0, r.err)
}

struct SmallByteReader {
    r: io::Reader,
    off: integer,
    n: integer,
}

export function (mutable r: &SmallByteReader).read(p: [byte]) -> (integer, Error) {
    if p.length() == 0 {
        return (0, nil)
    }
    r.n = r.n % 3 + 1
    let mutable n = r.n
    if n > p.length() {
        n = p.length()
    }
    let mutable err: Error = nil
    (n, err) = r.r.read(p[0..<n])
    if err != nil and err != io::eof {
        err = fmt::errorf("Read(%d bytes at offset %d): %v", n, r.off, err)
    }
    r.off += n
    return (n, err)
}

// test_reader tests that reading from r returns the expected file content.
// It does reads of different sizes, until EOF.
// If r implements `io::ReaderAt` or `io::Seeker`, TestReader also checks
// that those operations behave as they should.
// If TestReader finds any misbehaviors, it returns an error reporting them.
// The error text may span multiple lines.
export function test_reader(r: io::Reader, content: [byte]) -> Error {
    if content.length() > 0 {
        let (n, err) = r.read(nil)
        if n != 0 or err != nil {
            return fmt::errorf("Read(0) = %d, %v, want 0, nil", n, err)
        }
    }
    let (data, mutable err) = io::read_all(&SmallByteReader { r: r })
    if err != nil {
        return err
    }
    if not bytes::equal(data, content) {
        return fmt::errorf("ReadAll(small amounts) = %q\n\twant %q", data, content)
    }
    let mutable n: integer = 0
    (n, err) = r.read(([byte])::with_length(10))
    if n != 0 or err != io::eof {
        return fmt::errorf("Read(10) at EOF = %v, %v, want 0, EOF", n, err)
    }
    {
        let (r, ok) = try_as<io::ReadSeeker>(r)
        if ok {
            {
                let (off, err) = r.seek(0, 1)
                if off != content.length() as int64 or err != nil {
                    return fmt::errorf("Seek(0, 1) from EOF = %d, %v, want %d, nil", off, err, content.length())
                }
            }
            let middle = content.length() - content.length() / 3
            if middle > 0 {
                {
                    let (off, err) = r.seek(-1, 1)
                    if off != (content.length() - 1) as int64 or err != nil {
                        return fmt::errorf("Seek(-1, 1) from EOF = %d, %v, want %d, nil", -off, err, content.length() - 1)
                    }
                }
                {
                    let (off, err) = r.seek((-content.length() / 3) as int64, 1)
                    if off != (middle - 1) as int64 or err != nil {
                        return fmt::errorf("Seek(%d, 1) from %d = %d, %v, want %d, nil", -content.length() / 3, content.length() - 1, off, err, middle - 1)
                    }
                }
                {
                    let (off, err) = r.seek(+1, 1)
                    if off != middle as int64 or err != nil {
                        return fmt::errorf("Seek(+1, 1) from %d = %d, %v, want %d, nil", middle - 1, off, err, middle)
                    }
                }
            }
            {
                let (off, err) = r.seek(0, 1)
                if off != middle as int64 or err != nil {
                    return fmt::errorf("Seek(0, 1) from %d = %d, %v, want %d, nil", middle, off, err, middle)
                }
            }
            let (mutable data, mutable err) = io::read_all(&SmallByteReader { r: r })
            if err != nil {
                return fmt::errorf("ReadAll from offset %d: %v", middle, err)
            }
            if not bytes::equal(data, content[middle..]) {
                return fmt::errorf("ReadAll from offset %d = %q\n\twant %q", middle, data, content[middle..])
            }
            {
                let (off, err) = r.seek((middle / 2) as int64, 0)
                if off != (middle / 2) as int64 or err != nil {
                    return fmt::errorf("Seek(%d, 0) from EOF = %d, %v, want %d, nil", middle / 2, off, err, middle / 2)
                }
            }
            {
                let (off, err) = r.seek((-content.length() / 3) as int64, 2)
                if off != middle as int64 or err != nil {
                    return fmt::errorf("Seek(%d, 2) from %d = %d, %v, want %d, nil", -content.length() / 3, middle / 2, off, err, middle)
                }
            }
            (data, err) = io::read_all(&SmallByteReader { r: r })
            if err != nil {
                return fmt::errorf("ReadAll from offset %d: %v", middle, err)
            }
            if not bytes::equal(data, content[middle..]) {
                return fmt::errorf("ReadAll from offset %d = %q\n\twant %q", middle, data, content[middle..])
            }
            {
                let (off, err) = r.seek((middle / 2) as int64, 0)
                if off != (middle / 2) as int64 or err != nil {
                    return fmt::errorf("Seek(%d, 0) from EOF = %d, %v, want %d, nil", middle / 2, off, err, middle / 2)
                }
            }
            (data, err) = io::read_all(r)
            if err != nil {
                return fmt::errorf("ReadAll from offset %d: %v", middle / 2, err)
            }
            if not bytes::equal(data, content[middle / 2..]) {
                return fmt::errorf("ReadAll from offset %d = %q\n\twant %q", middle / 2, data, content[middle / 2..])
            }
        }
    }
    {
        let (r, ok) = try_as<io::ReaderAt>(r)
        if ok {
            let mutable data = ([byte])::with_length_and_capacity(content.length(), content.length() + 1)
            for i in 0..<data.length() {
                data[i] = 0xfe
            }
            let (mutable n, mutable err) = r.read_at(data, 0)
            if n != data.length() or (err != nil and err != io::eof) {
                return fmt::errorf("ReadAt(%d, 0) = %v, %v, want %d, nil or EOF", data.length(), n, err, data.length())
            }
            if not bytes::equal(data, content) {
                return fmt::errorf("ReadAt(%d, 0) = %q\n\twant %q", data.length(), data, content)
            }
            (n, err) = r.read_at(data[..<1], data.length() as int64)
            if n != 0 or err != io::eof {
                return fmt::errorf("ReadAt(1, %d) = %v, %v, want 0, EOF", data.length(), n, err)
            }
            for i in 0..<data.length() {
                data[i] = 0xfe
            }
            (n, err) = r.read_at(data[..<data.capacity()], 0)
            if n != data.length() or err != io::eof {
                return fmt::errorf("ReadAt(%d, 0) = %v, %v, want %d, EOF", data.capacity(), n, err, data.length())
            }
            if not bytes::equal(data, content) {
                return fmt::errorf("ReadAt(%d, 0) = %q\n\twant %q", data.length(), data, content)
            }
            for i in 0..<data.length() {
                data[i] = 0xfe
            }
            for i in 0..<data.length() {
                (n, err) = r.read_at(data[i..<i + 1], i as int64)
                if n != 1 or (err != nil and (i != data.length() - 1 or err != io::eof)) {
                    let mutable want = "nil"
                    if i == data.length() - 1 {
                        want = "nil or EOF"
                    }
                    return fmt::errorf("ReadAt(1, %d) = %v, %v, want 1, %s", i, n, err, want)
                }
                if data[i] != content[i] {
                    return fmt::errorf("ReadAt(1, %d) = %q want %q", i, data[i..<i + 1], content[i..<i + 1])
                }
            }
        }
    }
    return nil
}
