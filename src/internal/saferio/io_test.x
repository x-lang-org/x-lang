// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/saferio/io_test.go
module saferio

import bytes
import io
import testing

export function test_read_data(mutable t: &testing::T) {
    const COUNT = 100
    let input = bytes::repeat(['a'], COUNT)
    t.run("small", function(mutable t: &testing::T) {
        let (got, err) = read_data(bytes::new_reader(input), COUNT)
        if err != nil {
            t.common.fatal(err)
        }
        if not bytes::equal(got, input) {
            t.common.errorf("got %v, want %v", got, input)
        }
    })
    t.run("large", function(mutable t: &testing::T) {
        let (_, err) = read_data(bytes::new_reader(input), 10 << 30)
        if err == nil {
            t.common.error("large read succeeded unexpectedly")
        }
    })
    t.run("maxint", function(mutable t: &testing::T) {
        let (_, err) = read_data(bytes::new_reader(input), 1 << 62)
        if err == nil {
            t.common.error("large read succeeded unexpectedly")
        }
    })
    t.run("small-EOF", function(mutable t: &testing::T) {
        let (_, err) = read_data(bytes::new_reader(nil), CHUNK - 1)
        if err != io::eof {
            t.common.errorf("ReadData = %v, want io.EOF", err)
        }
    })
    t.run("large-EOF", function(mutable t: &testing::T) {
        let (_, err) = read_data(bytes::new_reader(nil), CHUNK + 1)
        if err != io::eof {
            t.common.errorf("ReadData = %v, want io.EOF", err)
        }
    })
    t.run("large-UnexpectedEOF", function(mutable t: &testing::T) {
        let (_, err) = read_data(bytes::new_reader(([byte])::with_length(CHUNK)), CHUNK + 1)
        if err != io::err_unexpected_eof {
            t.common.errorf("ReadData = %v, want io.ErrUnexpectedEOF", err)
        }
    })
}

export function test_read_data_at(mutable t: &testing::T) {
    const COUNT = 100
    let input = bytes::repeat(['a'], COUNT)
    t.run("small", function(mutable t: &testing::T) {
        let (got, err) = read_data_at(bytes::new_reader(input), COUNT, 0)
        if err != nil {
            t.common.fatal(err)
        }
        if not bytes::equal(got, input) {
            t.common.errorf("got %v, want %v", got, input)
        }
    })
    t.run("large", function(mutable t: &testing::T) {
        let (_, err) = read_data_at(bytes::new_reader(input), 10 << 30, 0)
        if err == nil {
            t.common.error("large read succeeded unexpectedly")
        }
    })
    t.run("maxint", function(mutable t: &testing::T) {
        let (_, err) = read_data_at(bytes::new_reader(input), 1 << 62, 0)
        if err == nil {
            t.common.error("large read succeeded unexpectedly")
        }
    })
    t.run("SectionReader", function(mutable t: &testing::T) {
        let sr = io::new_section_reader(bytes::new_reader(input), 0, 0)
        let (got, err) = read_data_at(sr, 0, 0)
        if err != nil {
            t.common.fatal(err)
        }
        if got.length() > 0 {
            t.common.errorf("got %d bytes, expected 0", got.length())
        }
    })
}

export function test_slice_cap(mutable t: &testing::T) {
    t.run("small", function(mutable t: &testing::T) {
        let c = slice_cap<integer>(10)
        if c != 10 {
            t.common.errorf("got capacity %d, want %d", c, 10)
        }
    })
    t.run("large", function(mutable t: &testing::T) {
        let c = slice_cap<byte>(1 << 30)
        if c < 0 {
            t.common.error("SliceCap failed unexpectedly")
        } else if c == 1 << 30 {
            t.common.errorf("got capacity %d which is too high", c)
        }
    })
    t.run("maxint", function(mutable t: &testing::T) {
        let c = slice_cap<byte>(1 << 63)
        if c >= 0 {
            t.common.errorf("SliceCap returned %d, expected failure", c)
        }
    })
    t.run("overflow", function(mutable t: &testing::T) {
        let c = slice_cap<int64>(1 << 62)
        if c >= 0 {
            t.common.errorf("SliceCap returned %d, expected failure", c)
        }
    })
}
