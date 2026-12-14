// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/quotedprintable/writer.go
module quotedprintable

import io

const LINE_MAX_LEN = 76

// A Writer is a quoted-printable writer that implements `io::WriteCloser`.
export struct Writer {
    export binary: boolean,
    w: io::Writer,
    i: integer,
    line: [byte; 78],
    cr: boolean,
}

// new_writer returns a new `Writer` that writes to w.
export function new_writer(w: io::Writer) -> &Writer {
    return &Writer { w: w }
}

// Writer.write encodes p using quoted-printable encoding and writes it to the
// underlying `io::Writer`. It limits line length to 76 characters. The encoded
// bytes are not necessarily flushed until the `Writer` is closed.
export function (mutable w: &Writer).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    for (i, b) in p {
        when {
            b >= '!' and b <= '~' and b != '=' => {
                continue
            }
            is_whitespace(b) or (not w.binary and (b == '\n' or b == '\r')) => {
                continue
            }
        }
        if i > n {
            {
                let err = w.write_inner(p[n..<i])
                if err != nil {
                    return (n, err)
                }
            }
            n = i
        }
        {
            let err = w.encode(b)
            if err != nil {
                return (n, err)
            }
        }
        n += 1
    }
    if n == p.length() {
        return (n, nil)
    }
    {
        let err = w.write_inner(p[n..])
        if err != nil {
            return (n, err)
        }
    }
    return (p.length(), nil)
}

// Writer.close closes the `Writer`, flushing any unwritten data to the underlying
// `io::Writer`, but does not close the underlying io.Writer.
export function (mutable w: &Writer).close() -> Error {
    {
        let err = w.check_last_byte()
        if err != nil {
            return err
        }
    }
    return w.flush()
}

// Writer.write_inner limits text encoded in quoted-printable to 76 characters per line.
function (mutable w: &Writer).write_inner(p: [byte]) -> Error {
    for b in p {
        if b == '\n' or b == '\r' {
            if w.cr and b == '\n' {
                w.cr = false
                continue
            }
            if b == '\r' {
                w.cr = true
            }
            {
                let err = w.check_last_byte()
                if err != nil {
                    return err
                }
            }
            {
                let err = w.insert_crlf()
                if err != nil {
                    return err
                }
            }
            continue
        }
        if w.i == LINE_MAX_LEN - 1 {
            {
                let err = w.insert_soft_line_break()
                if err != nil {
                    return err
                }
            }
        }
        w.line[w.i] = b
        w.i += 1
        w.cr = false
    }
    return nil
}

function (mutable w: &Writer).encode(b: byte) -> Error {
    if LINE_MAX_LEN - 1 - w.i < 3 {
        {
            let err = w.insert_soft_line_break()
            if err != nil {
                return err
            }
        }
    }
    w.line[w.i] = '='
    w.line[w.i + 1] = UPPERHEX[b >> 4]
    w.line[w.i + 2] = UPPERHEX[b & 0x0f]
    w.i += 3
    return nil
}

const UPPERHEX = "0123456789ABCDEF"

// Writer.check_last_byte encodes the last buffered byte if it is a space or a tab.
function (mutable w: &Writer).check_last_byte() -> Error {
    if w.i == 0 {
        return nil
    }
    let b = w.line[w.i - 1]
    if is_whitespace(b) {
        w.i -= 1
        {
            let err = w.encode(b)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

function (mutable w: &Writer).insert_soft_line_break() -> Error {
    w.line[w.i] = '='
    w.i += 1
    return w.insert_crlf()
}

function (mutable w: &Writer).insert_crlf() -> Error {
    w.line[w.i] = '\r'
    w.line[w.i + 1] = '\n'
    w.i += 2
    return w.flush()
}

function (mutable w: &Writer).flush() -> Error {
    {
        let (_, err) = w.w.write(w.line[..<w.i])
        if err != nil {
            return err
        }
    }
    w.i = 0
    return nil
}

function is_whitespace(b: byte) -> boolean {
    return b == ' ' or b == '\t'
}
