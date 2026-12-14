// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/iotest/logger_test.go
module iotest

import bytes
import errors
import fmt
import log
import strings
import testing

struct ErrWriter {
    err: Error,
}

export function (w: ErrWriter).write(_: [byte]) -> (integer, Error) {
    return (0, w.err)
}

export function test_write_logger(mutable t: &testing::T) {
    let olw = log::writer()
    let olf = log::flags()
    let olp = log::prefix()
    defer function() {
        log::set_flags(olf)
        log::set_prefix(olp)
        log::set_output(olw)
    }()
    let mutable l_out = &strings::Builder {}
    log::set_prefix("lw: ")
    log::set_output(l_out)
    log::set_flags(0)
    let mutable lw = &strings::Builder {}
    let wl = new_write_logger("write:", lw)
    {
        let (_, err) = wl.write("Hello, World!" as [byte])
        if err != nil {
            t.common.fatalf("Unexpectedly failed to write: %v", err)
        }
    }
    {
        let g = lw.string()
        let w = "Hello, World!"
        if g != w {
            t.common.errorf("WriteLogger mismatch\n\tgot:  %q\n\twant: %q", g, w)
        }
    }
    let want_log_with_hex = fmt::sprintf("lw: write: %x\n", "Hello, World!")
    {
        let g = l_out.string()
        let w = want_log_with_hex
        if g != w {
            t.common.errorf("WriteLogger mismatch\n\tgot:  %q\n\twant: %q", g, w)
        }
    }
}

export function test_write_logger_error_on_write(mutable t: &testing::T) {
    let olw = log::writer()
    let olf = log::flags()
    let olp = log::prefix()
    defer function() {
        log::set_flags(olf)
        log::set_prefix(olp)
        log::set_output(olw)
    }()
    let mutable l_out = &strings::Builder {}
    log::set_prefix("lw: ")
    log::set_output(l_out)
    log::set_flags(0)
    let lw = ErrWriter { err: errors::new("Write Error!") }
    let wl = new_write_logger("write:", lw)
    {
        let (_, err) = wl.write("Hello, World!" as [byte])
        if err == nil {
            t.common.fatalf("Unexpectedly succeeded to write: %v", err)
        }
    }
    let want_log_with_hex = fmt::sprintf("lw: write: %x: %v\n", "", "Write Error!")
    {
        let g = l_out.string()
        let w = want_log_with_hex
        if g != w {
            t.common.errorf("WriteLogger mismatch\n\tgot:  %q\n\twant: %q", g, w)
        }
    }
}

export function test_read_logger(mutable t: &testing::T) {
    let olw = log::writer()
    let olf = log::flags()
    let olp = log::prefix()
    defer function() {
        log::set_flags(olf)
        log::set_prefix(olp)
        log::set_output(olw)
    }()
    let mutable l_out = &strings::Builder {}
    log::set_prefix("lr: ")
    log::set_output(l_out)
    log::set_flags(0)
    let data = "Hello, World!" as [byte]
    let p = ([byte])::with_length(data.length())
    let lr = bytes::new_reader(data)
    let rl = new_read_logger("read:", lr)
    let (n, err) = rl.read(p)
    if err != nil {
        t.common.fatalf("Unexpectedly failed to read: %v", err)
    }
    {
        let g = p[..<n]
        let w = data
        if not bytes::equal(g, w) {
            t.common.errorf("ReadLogger mismatch\n\tgot:  %q\n\twant: %q", g, w)
        }
    }
    let want_log_with_hex = fmt::sprintf("lr: read: %x\n", "Hello, World!")
    {
        let g = l_out.string()
        let w = want_log_with_hex
        if g != w {
            t.common.errorf("ReadLogger mismatch\n\tgot:  %q\n\twant: %q", g, w)
        }
    }
}

export function test_read_logger_error_on_read(mutable t: &testing::T) {
    let olw = log::writer()
    let olf = log::flags()
    let olp = log::prefix()
    defer function() {
        log::set_flags(olf)
        log::set_prefix(olp)
        log::set_output(olw)
    }()
    let mutable l_out = &strings::Builder {}
    log::set_prefix("lr: ")
    log::set_output(l_out)
    log::set_flags(0)
    let data = "Hello, World!" as [byte]
    let p = ([byte])::with_length(data.length())
    let lr = err_reader(errors::new("io failure"))
    let rl = new_read_logger("read", lr)
    let (n, err) = rl.read(p)
    if err == nil {
        t.common.fatalf("Unexpectedly succeeded to read: %v", err)
    }
    let want_log_with_hex = fmt::sprintf("lr: read %x: io failure\n", p[..<n])
    {
        let g = l_out.string()
        let w = want_log_with_hex
        if g != w {
            t.common.errorf("ReadLogger mismatch\n\tgot:  %q\n\twant: %q", g, w)
        }
    }
}
