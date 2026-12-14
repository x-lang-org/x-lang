// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/elf/reader.go
module elf

import io
import os

// ErrorReader returns error from all operations.
struct ErrorReader {
    error: Error,
}

export function (r: ErrorReader).read(p: [byte]) -> (integer, Error) {
    return (0, r.error)
}

export function (r: ErrorReader).read_at(p: [byte], off: int64) -> (integer, Error) {
    return (0, r.error)
}

export function (r: ErrorReader).seek(offset: int64, whence: integer) -> (int64, Error) {
    return (0, r.error)
}

export function (r: ErrorReader).close() -> Error {
    return r.error
}

// ReadSeekerFromReader converts an io.Reader into an io.ReadSeeker.
// In general Seek may not be efficient, but it is optimized for
// common cases such as seeking to the end to find the length of the
// data.
struct ReadSeekerFromReader {
    reset: () -> (io::Reader, Error),
    r: io::Reader,
    size: int64,
    offset: int64,
}

function (mutable r: &ReadSeekerFromReader).start() {
    let (x, err) = r.reset()
    if err != nil {
        r.r = ErrorReader { error: err }
    } else {
        r.r = x
    }
    r.offset = 0
}

export function (mutable r: &ReadSeekerFromReader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if r.r == nil {
        r.start()
    }
    (n, err) = r.r.read(p)
    r.offset += n as int64
    return (n, err)
}

export function (mutable r: &ReadSeekerFromReader).seek(offset: int64, whence: integer) -> (int64, Error) {
    let mutable new_offset: int64 = 0
    when whence is {
        io::SEEK_START => {
            new_offset = offset
        }
        io::SEEK_CURRENT => {
            new_offset = r.offset + offset
        }
        io::SEEK_END => {
            new_offset = r.size + offset
        }
        _ => {
            return (0, os::err_invalid)
        }
    }
    when {
        new_offset == r.offset => {
            return (new_offset, nil)
        }
        new_offset < 0 | new_offset > r.size => {
            return (0, os::err_invalid)
        }
        new_offset == 0 => {
            r.r = nil
        }
        new_offset == r.size => {
            r.r = ErrorReader { error: io::eof }
        }
        _ => {
            if new_offset < r.offset {
                r.start()
            }
            let buf: [byte; 512] = ([byte; 512])::zero()
            while r.offset < new_offset {
                let mutable b = buf[..]
                if new_offset - r.offset < buf.length() as int64 {
                    b = buf[..<new_offset - r.offset]
                }
                {
                    let (_, err) = r.read(b)
                    if err != nil {
                        return (0, err)
                    }
                }
            }
        }
    }
    r.offset = new_offset
    return (r.offset, nil)
}
