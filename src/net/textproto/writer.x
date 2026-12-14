// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/textproto/writer.go
module textproto

import bufio
import fmt
import io

// A Writer implements convenience methods for writing
// requests or responses to a text protocol network connection.
export struct Writer {
    export w: &bufio::Writer,
    dot: &DotWriter,
}

// new_writer returns a new `Writer` writing to w.
export function new_writer(w: &bufio::Writer) -> &Writer {
    return &Writer { w: w }
}

let crnl: [byte] = ['\r', '\n']

let dotcrnl: [byte] = ['.', '\r', '\n']

// Writer.printf_line writes the formatted output followed by \r\n.
export function (mutable w: &Writer).printf_line(format: string, args: [any]...) -> Error {
    w.close_dot()
    fmt::fprintf(w.w, format, args...)
    w.w.write(crnl)
    return w.w.flush()
}

// Writer.dot_writer returns a writer that can be used to write a dot-encoding to w.
// It takes care of inserting leading dots when necessary,
// translating line-ending \n into \r\n, and adding the final .\r\n line
// when the DotWriter is closed. The caller should close the
// DotWriter before the next call to a method on w.
// See the documentation for the `Reader.dot_reader` method for details about dot-encoding.
export function (mutable w: &Writer).dot_writer() -> io::WriteCloser {
    w.close_dot()
    w.dot = &DotWriter { w: w }
    return w.dot
}

function (mutable w: &Writer).close_dot() {
    if w.dot != nil {
        w.dot.close()
    }
}

struct DotWriter {
    w: &Writer,
    state: integer,
}

const WSTATE_BEGIN = 0

const WSTATE_BEGIN_LINE = 1

const WSTATE_CR = 2

const WSTATE_DATA = 3

export function (mutable d: &DotWriter).write(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable bw = d.w.w
    while n < b.length() {
        let c = b[n]
        when d.state is {
            WSTATE_BEGIN | WSTATE_BEGIN_LINE => {
                d.state = WSTATE_DATA
                if c == '.' {
                    bw.write_byte('.')
                }
                {
                    if c == '\r' {
                        d.state = WSTATE_CR
                    }
                    if c == '\n' {
                        bw.write_byte('\r')
                        d.state = WSTATE_BEGIN_LINE
                    }
                }
            }
            WSTATE_DATA => {
                if c == '\r' {
                    d.state = WSTATE_CR
                }
                if c == '\n' {
                    bw.write_byte('\r')
                    d.state = WSTATE_BEGIN_LINE
                }
            }
            WSTATE_CR => {
                d.state = WSTATE_DATA
                if c == '\n' {
                    d.state = WSTATE_BEGIN_LINE
                }
            }
        }
        {
            err = bw.write_byte(c)
            if err != nil {
                break
            }
        }
        n += 1
    }
    return (n, err)
}

export function (mutable d: &DotWriter).close() -> Error {
    if d.w.dot == d {
        d.w.dot = nil
    }
    let mutable bw = d.w.w
    when d.state is {
        WSTATE_CR => {
            bw.write_byte('\n')
            {
                bw.write(dotcrnl)
            }
        }
        WSTATE_BEGIN_LINE => {
            bw.write(dotcrnl)
        }
        _ => {
            bw.write_byte('\r')
            {
                bw.write_byte('\n')
            }
            {
                bw.write(dotcrnl)
            }
        }
    }
    return bw.flush()
}
