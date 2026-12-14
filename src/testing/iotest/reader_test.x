// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/iotest/reader_test.go
module iotest

import bytes
import errors
import io
import strings
import testing

export function test_one_byte_reader_non_empty_reader(mutable t: &testing::T) {
    let msg = "Hello, World!"
    let mutable buf = &bytes::Buffer {}
    buf.write_string(msg)
    let obr = one_byte_reader(buf)
    let mutable b: [byte] = nil
    let (mutable n, mutable err) = obr.read(b)
    if err != nil or n != 0 {
        t.common.errorf("Empty buffer read returned n=%d err=%v", n, err)
    }
    b = ([byte])::with_length(3)
    let mutable got = &strings::Builder {}
    {
        let mutable i = 0
        loop {
            (n, err) = obr.read(b)
            if err != nil {
                break
            }
            {
                let g = n
                let w = 1
                if g != w {
                    t.common.errorf("Iteration #%d read %d bytes, want %d", i, g, w)
                }
            }
            got.write(b[..<n])
            i += 1
        }
    }
    {
        let g = err
        let w = io::eof
        if g != w {
            t.common.errorf("Unexpected error after reading all bytes\n\tGot:  %v\n\tWant: %v", g, w)
        }
    }
    {
        let g = got.string()
        let w = "Hello, World!"
        if g != w {
            t.common.errorf("Read mismatch\n\tGot:  %q\n\tWant: %q", g, w)
        }
    }
}

export function test_one_byte_reader_empty_reader(mutable t: &testing::T) {
    let r = &bytes::Buffer {}
    let obr = one_byte_reader(r)
    let mutable b: [byte] = nil
    {
        let (n, err) = obr.read(b)
        if err != nil or n != 0 {
            t.common.errorf("Empty buffer read returned n=%d err=%v", n, err)
        }
    }
    b = ([byte])::with_length(5)
    let (n, err) = obr.read(b)
    {
        let g = err
        let w = io::eof
        if g != w {
            t.common.errorf("Error mismatch\n\tGot:  %v\n\tWant: %v", g, w)
        }
    }
    {
        let g = n
        let w = 0
        if g != w {
            t.common.errorf("Unexpectedly read %d bytes, wanted %d", g, w)
        }
    }
}

export function test_half_reader_non_empty_reader(mutable t: &testing::T) {
    let msg = "Hello, World!"
    let mutable buf = &bytes::Buffer {}
    buf.write_string(msg)
    let hr = half_reader(buf)
    let mutable b: [byte] = nil
    let (mutable n, mutable err) = hr.read(b)
    if err != nil or n != 0 {
        t.common.errorf("Empty buffer read returned n=%d err=%v", n, err)
    }
    b = ([byte])::with_length(2)
    let mutable got = &strings::Builder {}
    {
        let mutable i = 0
        loop {
            (n, err) = hr.read(b)
            if err != nil {
                break
            }
            {
                let g = n
                let w = 1
                if g != w {
                    t.common.errorf("Iteration #%d read %d bytes, want %d", i, g, w)
                }
            }
            got.write(b[..<n])
            i += 1
        }
    }
    {
        let g = err
        let w = io::eof
        if g != w {
            t.common.errorf("Unexpected error after reading all bytes\n\tGot:  %v\n\tWant: %v", g, w)
        }
    }
    {
        let g = got.string()
        let w = "Hello, World!"
        if g != w {
            t.common.errorf("Read mismatch\n\tGot:  %q\n\tWant: %q", g, w)
        }
    }
}

export function test_half_reader_empty_reader(mutable t: &testing::T) {
    let r = &bytes::Buffer {}
    let hr = half_reader(r)
    let mutable b: [byte] = nil
    {
        let (n, err) = hr.read(b)
        if err != nil or n != 0 {
            t.common.errorf("Empty buffer read returned n=%d err=%v", n, err)
        }
    }
    b = ([byte])::with_length(5)
    let (n, err) = hr.read(b)
    {
        let g = err
        let w = io::eof
        if g != w {
            t.common.errorf("Error mismatch\n\tGot:  %v\n\tWant: %v", g, w)
        }
    }
    {
        let g = n
        let w = 0
        if g != w {
            t.common.errorf("Unexpectedly read %d bytes, wanted %d", g, w)
        }
    }
}

export function test_time_out_reader_non_empty_reader(mutable t: &testing::T) {
    let msg = "Hello, World!"
    let mutable buf = &bytes::Buffer {}
    buf.write_string(msg)
    let tor = timeout_reader(buf)
    let mutable b: [byte] = nil
    let (mutable n, mutable err) = tor.read(b)
    if err != nil or n != 0 {
        t.common.errorf("Empty buffer read returned n=%d err=%v", n, err)
    }
    (n, err) = tor.read(b)
    {
        let g = err
        let w = err_timeout
        if g != w {
            t.common.errorf("Error mismatch\n\tGot:  %v\n\tWant: %v", g, w)
        }
    }
    {
        let g = n
        let w = 0
        if g != w {
            t.common.errorf("Unexpectedly read %d bytes, wanted %d", g, w)
        }
    }
    let tor2 = timeout_reader(buf)
    b = ([byte])::with_length(3)
    {
        let (n, err) = tor2.read(b)
        if err != nil or n == 0 {
            t.common.errorf("Empty buffer read returned n=%d err=%v", n, err)
        }
    }
    (n, err) = tor2.read(b)
    {
        let g = err
        let w = err_timeout
        if g != w {
            t.common.errorf("Error mismatch\n\tGot:  %v\n\tWant: %v", g, w)
        }
    }
    {
        let g = n
        let w = 0
        if g != w {
            t.common.errorf("Unexpectedly read %d bytes, wanted %d", g, w)
        }
    }
}

export function test_time_out_reader_empty_reader(mutable t: &testing::T) {
    let r = &bytes::Buffer {}
    let tor = timeout_reader(r)
    let mutable b: [byte] = nil
    {
        let (n, err) = tor.read(b)
        if err != nil or n != 0 {
            t.common.errorf("Empty buffer read returned n=%d err=%v", n, err)
        }
    }
    let (mutable n, mutable err) = tor.read(b)
    {
        let g = err
        let w = err_timeout
        if g != w {
            t.common.errorf("Error mismatch\n\tGot:  %v\n\tWant: %v", g, w)
        }
    }
    {
        let g = n
        let w = 0
        if g != w {
            t.common.errorf("Unexpectedly read %d bytes, wanted %d", g, w)
        }
    }
    let tor2 = timeout_reader(r)
    b = ([byte])::with_length(5)
    {
        let (n, err) = tor2.read(b)
        if err != io::eof or n != 0 {
            t.common.errorf("Empty buffer read returned n=%d err=%v", n, err)
        }
    }
    (n, err) = tor2.read(b)
    {
        let g = err
        let w = err_timeout
        if g != w {
            t.common.errorf("Error mismatch\n\tGot:  %v\n\tWant: %v", g, w)
        }
    }
    {
        let g = n
        let w = 0
        if g != w {
            t.common.errorf("Unexpectedly read %d bytes, wanted %d", g, w)
        }
    }
}

export function test_data_err_reader_non_empty_reader(mutable t: &testing::T) {
    let msg = "Hello, World!"
    let mutable buf = &bytes::Buffer {}
    buf.write_string(msg)
    let der = data_err_reader(buf)
    let b = ([byte])::with_length(3)
    let mutable got = &strings::Builder {}
    let mutable n: integer = 0
    let mutable err: Error = nil
    loop {
        (n, err) = der.read(b)
        got.write(b[..<n])
        if err != nil {
            break
        }
    }
    if err != io::eof or n == 0 {
        t.common.errorf("Last Read returned n=%d err=%v", n, err)
    }
    {
        let g = got.string()
        let w = "Hello, World!"
        if g != w {
            t.common.errorf("Read mismatch\n\tGot:  %q\n\tWant: %q", g, w)
        }
    }
}

export function test_data_err_reader_empty_reader(mutable t: &testing::T) {
    let r = &bytes::Buffer {}
    let der = data_err_reader(r)
    let mutable b: [byte] = nil
    {
        let (n, err) = der.read(b)
        if err != io::eof or n != 0 {
            t.common.errorf("Empty buffer read returned n=%d err=%v", n, err)
        }
    }
    b = ([byte])::with_length(5)
    let (n, err) = der.read(b)
    {
        let g = err
        let w = io::eof
        if g != w {
            t.common.errorf("Error mismatch\n\tGot:  %v\n\tWant: %v", g, w)
        }
    }
    {
        let g = n
        let w = 0
        if g != w {
            t.common.errorf("Unexpectedly read %d bytes, wanted %d", g, w)
        }
    }
}

export function test_err_reader(mutable t: &testing::T) {
    let cases: [struct { name: string, err: Error }] = [struct { name: string, err: Error } { name: "nil error", err: nil }, struct { name: string, err: Error } { name: "non-nil error", err: errors::new("io failure") }, struct { name: string, err: Error } { name: "io.EOF", err: io::eof }]
    for tt in cases {
        t.run(tt.name, function(mutable t: &testing::T) {
            let (n, err) = err_reader(tt.err).read(nil)
            if err != tt.err {
                t.common.fatalf("Error mismatch\nGot:  %v\nWant: %v", err, tt.err)
            }
            if n != 0 {
                t.common.fatalf("Byte count mismatch: got %d want 0", n)
            }
        })
    }
}

export function test_strings_reader(mutable t: &testing::T) {
    const MSG = "Now is the time for all good gophers."
    let r = strings::new_reader(MSG)
    {
        let err = test_reader(r, MSG as [byte])
        if err != nil {
            t.common.fatal(err)
        }
    }
}
