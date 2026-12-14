// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package log implements a simple logging package. It defines a type, [Logger],
// with methods for formatting output. It also has a predefined 'standard'
// Logger accessible through helper functions Print[f|ln], Fatal[f|ln], and
// Panic[f|ln], which are easier to use than creating a Logger manually.
// That logger writes to standard error and prints the date and time
// of each logged message.
// Every log message is output on a separate line: if the message being
// printed does not end in a newline, the logger will add one.
// The Fatal functions call [os.Exit](1) after writing the log message.
// The Panic functions call panic after writing the log message.

// Translated from go1.27.5 src/log/log.go
module log

import fmt
import io
import log.internal
import os
import runtime
import sync
import sync.atomic
import time

export const LDATE = 1

export const LTIME = 2

export const LMICROSECONDS = 4

export const LLONGFILE = 8

export const LSHORTFILE = 16

export const LUTC = 32

export const LMSGPREFIX = 64

export const LSTD_FLAGS = LDATE | LTIME

// A Logger represents an active logging object that generates lines of
// output to an `io::Writer`. Each logging operation makes a single call to
// the Writer's Write method. A Logger can be used simultaneously from
// multiple tasks; it guarantees to serialize access to the Writer.
export struct Logger {
    out_mu: sync::Mutex,
    out: io::Writer,
    prefix_field: atomic::Pointer<string>,
    flag: atomic::Int32,
    is_discard: atomic::Bool,
}

// new creates a new `Logger`. The out variable sets the
// destination to which log data will be written.
// The prefix appears at the beginning of each generated log line, or
// after the log header if the `LMSGPREFIX` flag is provided.
// The flag argument defines the logging properties.
export function new(out: io::Writer, prefix: string, flag: integer) -> &Logger {
    let mutable l = &Logger {}
    l.set_output(out)
    l.set_prefix(prefix)
    l.set_flags(flag)
    return l
}

// Logger.set_output sets the output destination for the logger.
export function (mutable l: &Logger).set_output(w: io::Writer) {
    l.out_mu.lock()
    defer l.out_mu.unlock()
    l.out = w
    l.is_discard.store(w == io::discard)
}

let mutable std = new(os::stderr, "", LSTD_FLAGS)

// default returns the standard logger used by the package-level output functions.
export function default() -> &Logger {
    return std
}

// Cheap integer to fixed-width decimal ASCII. Give a negative width to avoid zero-padding.
function itoa(mutable buf: &[byte], mutable i: integer, mutable wid: integer) {
    let mutable b: [byte; 20] = ([byte; 20])::zero()
    let mutable bp = b.length() - 1
    while i >= 10 or wid > 1 {
        wid -= 1
        let q = i / 10
        b[bp] = ('0' + i - q * 10) as byte
        bp -= 1
        i = q
    }
    b[bp] = ('0' + i) as byte
    *buf = (*buf).extend(b[bp..])
}

// format_header writes log header to buf in following order:
// - l.prefix (if it's not blank and Lmsgprefix is unset),
// - date and/or time (if corresponding flags are provided),
// - file and line number (if corresponding flags are provided),
// - l.prefix (if it's not blank and Lmsgprefix is set).
function format_header(mutable buf: &[byte], mutable t: time::Time, prefix: string, flag: integer, mutable file: string, line: integer) {
    if flag & LMSGPREFIX == 0 {
        *buf = (*buf).extend(prefix)
    }
    if flag & (LDATE | LTIME | LMICROSECONDS) != 0 {
        if flag & LUTC != 0 {
            t = t.utc()
        }
        if flag & LDATE != 0 {
            let (year, month, day) = t.date()
            itoa(buf, year, 4)
            *buf = (*buf).appending('/')
            itoa(buf, month as integer, 2)
            *buf = (*buf).appending('/')
            itoa(buf, day, 2)
            *buf = (*buf).appending(' ')
        }
        if flag & (LTIME | LMICROSECONDS) != 0 {
            let (hour, min, sec) = t.clock()
            itoa(buf, hour, 2)
            *buf = (*buf).appending(':')
            itoa(buf, min, 2)
            *buf = (*buf).appending(':')
            itoa(buf, sec, 2)
            if flag & LMICROSECONDS != 0 {
                *buf = (*buf).appending('.')
                itoa(buf, t.nanosecond() / 1e3, 6)
            }
            *buf = (*buf).appending(' ')
        }
    }
    if flag & (LSHORTFILE | LLONGFILE) != 0 {
        if flag & LSHORTFILE != 0 {
            let mutable short = file
            {
                let mutable i = file.length() - 1
                while i > 0 {
                    if file[i] == '/' {
                        short = file[i + 1..]
                        break
                    }
                    i -= 1
                }
            }
            file = short
        }
        *buf = (*buf).extend(file)
        *buf = (*buf).appending(':')
        itoa(buf, line, -1)
        *buf = (*buf).extend(": ")
    }
    if flag & LMSGPREFIX != 0 {
        *buf = (*buf).extend(prefix)
    }
}

let mutable buffer_pool = sync::Pool { new: function() -> any {
    return &([byte])::zero()
} }

function get_buffer() -> &[byte] {
    let mutable p = assert_as<&[byte]>(buffer_pool.get())
    *p = (*p)[..<0]
    return p
}

function put_buffer(mutable p: &[byte]) {
    if (*p).capacity() > 64 << 10 {
        *p = nil
    }
    buffer_pool.put(p)
}

// Logger.output writes the output for a logging event. The string s contains
// the text to print after the prefix specified by the flags of the
// Logger. A newline is appended if the last character of s is not
// already a newline. Calldepth is used to recover the PC and is
// provided for generality, although at the moment on all pre-defined
// paths it will be 2.
export function (mutable l: &Logger).output(calldepth: integer, s: string) -> Error {
    return l.output_inner(0, calldepth + 1, function(b: [byte]) -> [byte] {
        return b.extend(s)
    })
}

// Logger.output_inner can take either a calldepth or a pc to get source line information.
// It uses the pc if it is non-zero.
function (mutable l: &Logger).output_inner(pc: uintptr, calldepth: integer, append_output: ([byte]) -> [byte]) -> Error {
    if l.is_discard.load() {
        return nil
    }
    let now = time::now()
    let prefix = l.prefix()
    let flag = l.flags()
    let mutable file: string = ""
    let mutable line: integer = 0
    if flag & (LSHORTFILE | LLONGFILE) != 0 {
        if pc == 0 {
            let mutable ok: boolean = false
            (_, file, line, ok) = runtime::caller(calldepth)
            if not ok {
                file = "???"
                line = 0
            }
        } else {
            let mutable fs = runtime::callers_frames([pc])
            let (f, _) = fs.next()
            file = f.file
            if file == "" {
                file = "???"
            }
            line = f.line
        }
    }
    let mutable buf = get_buffer()
    defer put_buffer(buf)
    format_header(buf, now, prefix, flag, file, line)
    *buf = append_output(*buf)
    if (*buf).length() == 0 or (*buf)[(*buf).length() - 1] != '\n' {
        *buf = (*buf).appending('\n')
    }
    l.out_mu.lock()
    defer l.out_mu.unlock()
    let (_, err) = l.out.write(*buf)
    return err
}

function init() {
    internal::default_output = function(pc: uintptr, data: [byte]) -> Error {
        return std.output_inner(pc, 0, function(buf: [byte]) -> [byte] {
            return buf.extend(data)
        })
    }
}

// Logger.print calls l.Output to print to the logger.
// Arguments are handled in the manner of `fmt::print`.
export function (mutable l: &Logger).print(v: [any]...) {
    l.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return fmt::append(b, v...)
    })
}

// Logger.printf calls l.Output to print to the logger.
// Arguments are handled in the manner of `fmt::printf`.
export function (mutable l: &Logger).printf(format: string, v: [any]...) {
    l.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return fmt::appendf(b, format, v...)
    })
}

// Logger.println calls l.Output to print to the logger.
// Arguments are handled in the manner of `fmt::println`.
export function (mutable l: &Logger).println(v: [any]...) {
    l.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return fmt::appendln(b, v...)
    })
}

// Logger.fatal is equivalent to l.Print() followed by a call to [os.Exit](1).
export function (mutable l: &Logger).fatal(v: [any]...) {
    l.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return fmt::append(b, v...)
    })
    os::exit(1)
}

// Logger.fatalf is equivalent to l.Printf() followed by a call to [os.Exit](1).
export function (mutable l: &Logger).fatalf(format: string, v: [any]...) {
    l.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return fmt::appendf(b, format, v...)
    })
    os::exit(1)
}

// Logger.fatalln is equivalent to l.Println() followed by a call to [os.Exit](1).
export function (mutable l: &Logger).fatalln(v: [any]...) {
    l.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return fmt::appendln(b, v...)
    })
    os::exit(1)
}

// Logger.panic is equivalent to l.Print() followed by a call to panic().
export function (mutable l: &Logger).panic(v: [any]...) {
    let s = fmt::sprint(v...)
    l.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return b.extend(s)
    })
    panic(s)
}

// Logger.panicf is equivalent to l.Printf() followed by a call to panic().
export function (mutable l: &Logger).panicf(format: string, v: [any]...) {
    let s = fmt::sprintf(format, v...)
    l.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return b.extend(s)
    })
    panic(s)
}

// Logger.panicln is equivalent to l.Println() followed by a call to panic().
export function (mutable l: &Logger).panicln(v: [any]...) {
    let s = fmt::sprintln(v...)
    l.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return b.extend(s)
    })
    panic(s)
}

// Logger.flags returns the output flags for the logger.
// The flag bits are `LDATE`, `LTIME`, and so on.
export function (mutable l: &Logger).flags() -> integer {
    return l.flag.load() as integer
}

// Logger.set_flags sets the output flags for the logger.
// The flag bits are `LDATE`, `LTIME`, and so on.
export function (mutable l: &Logger).set_flags(flag: integer) {
    l.flag.store(flag as int32)
}

// Logger.prefix returns the output prefix for the logger.
export function (mutable l: &Logger).prefix() -> string {
    {
        let p = l.prefix_field.load()
        if p != nil {
            return *p
        }
    }
    return ""
}

// Logger.set_prefix sets the output prefix for the logger.
export function (mutable l: &Logger).set_prefix(mutable prefix: string) {
    l.prefix_field.store(&prefix)
}

// Logger.writer returns the output destination for the logger.
export function (mutable l: &Logger).writer() -> io::Writer {
    l.out_mu.lock()
    defer l.out_mu.unlock()
    return l.out
}

// set_output sets the output destination for the standard logger.
export function set_output(w: io::Writer) {
    std.set_output(w)
}

// flags returns the output flags for the standard logger.
// The flag bits are `LDATE`, `LTIME`, and so on.
export function flags() -> integer {
    return std.flags()
}

// set_flags sets the output flags for the standard logger.
// The flag bits are `LDATE`, `LTIME`, and so on.
export function set_flags(flag: integer) {
    std.set_flags(flag)
}

// prefix returns the output prefix for the standard logger.
export function prefix() -> string {
    return std.prefix()
}

// set_prefix sets the output prefix for the standard logger.
export function set_prefix(prefix: string) {
    std.set_prefix(prefix)
}

// writer returns the output destination for the standard logger.
export function writer() -> io::Writer {
    return std.writer()
}

// print calls Output to print to the standard logger.
// Arguments are handled in the manner of `fmt::print`.
export function print(v: [any]...) {
    std.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return fmt::append(b, v...)
    })
}

// printf calls Output to print to the standard logger.
// Arguments are handled in the manner of `fmt::printf`.
export function printf(format: string, v: [any]...) {
    std.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return fmt::appendf(b, format, v...)
    })
}

// println calls Output to print to the standard logger.
// Arguments are handled in the manner of `fmt::println`.
export function println(v: [any]...) {
    std.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return fmt::appendln(b, v...)
    })
}

// fatal is equivalent to `print` followed by a call to [os.Exit](1).
export function fatal(v: [any]...) {
    std.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return fmt::append(b, v...)
    })
    os::exit(1)
}

// fatalf is equivalent to `printf` followed by a call to [os.Exit](1).
export function fatalf(format: string, v: [any]...) {
    std.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return fmt::appendf(b, format, v...)
    })
    os::exit(1)
}

// fatalln is equivalent to `println` followed by a call to [os.Exit](1).
export function fatalln(v: [any]...) {
    std.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return fmt::appendln(b, v...)
    })
    os::exit(1)
}

// panic is equivalent to `print` followed by a call to panic().
export function panic(v: [any]...) {
    let s = fmt::sprint(v...)
    std.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return b.extend(s)
    })
    panic(s)
}

// panicf is equivalent to `printf` followed by a call to panic().
export function panicf(format: string, v: [any]...) {
    let s = fmt::sprintf(format, v...)
    std.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return b.extend(s)
    })
    panic(s)
}

// panicln is equivalent to `println` followed by a call to panic().
export function panicln(v: [any]...) {
    let s = fmt::sprintln(v...)
    std.output_inner(0, 2, function(b: [byte]) -> [byte] {
        return b.extend(s)
    })
    panic(s)
}

// output writes the output for a logging event. The string s contains
// the text to print after the prefix specified by the flags of the
// Logger. A newline is appended if the last character of s is not
// already a newline. Calldepth is the count of the number of
// frames to skip when computing the file name and line number
// if `LLONGFILE` or `LSHORTFILE` is set; a value of 1 will print the details
// for the caller of Output.
export function output(calldepth: integer, s: string) -> Error {
    return std.output_inner(0, calldepth + 1, function(b: [byte]) -> [byte] {
        return b.extend(s)
    })
}
