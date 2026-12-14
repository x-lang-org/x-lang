// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/iotest/logger.go
module iotest

import io
import log

struct WriteLogger {
    prefix: string,
    w: io::Writer,
}

export function (l: &WriteLogger).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = l.w.write(p)
    if err != nil {
        log::printf("%s %x: %v", l.prefix, p[0..<n], err)
    } else {
        log::printf("%s %x", l.prefix, p[0..<n])
    }
    return (n, err)
}

// new_write_logger returns a writer that behaves like w except
// that it logs (using `log::printf`) each write to standard error,
// printing the prefix and the hexadecimal data written.
export function new_write_logger(prefix: string, w: io::Writer) -> io::Writer {
    return &WriteLogger { prefix: prefix, w: w }
}

struct ReadLogger {
    prefix: string,
    r: io::Reader,
}

export function (l: &ReadLogger).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = l.r.read(p)
    if err != nil {
        log::printf("%s %x: %v", l.prefix, p[0..<n], err)
    } else {
        log::printf("%s %x", l.prefix, p[0..<n])
    }
    return (n, err)
}

// new_read_logger returns a reader that behaves like r except
// that it logs (using `log::printf`) each read to standard error,
// printing the prefix and the hexadecimal data read.
export function new_read_logger(prefix: string, r: io::Reader) -> io::Reader {
    return &ReadLogger { prefix: prefix, r: r }
}
