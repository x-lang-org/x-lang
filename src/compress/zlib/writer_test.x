// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/zlib/writer_test.go
module zlib

import bytes
import fmt
import internal.testenv
import io
import os
import testing

let filenames = ["../testdata/gettysburg.txt", "../testdata/e.txt", "../testdata/pi.txt"]

let data = ["test a reasonable sized string that can be compressed"]

// Tests that compressing and then decompressing the given file at the given compression level and dictionary
// yields equivalent bytes to the original file.
function test_file_level_dict(mutable t: &testing::T, fn: string, level: integer, d: string) {
    let (mutable golden, err) = os::open(fn)
    if err != nil {
        t.common.errorf("%s (level=%d, dict=%q): %v", fn, level, d, err)
        return
    }
    defer golden.close()
    let (b0, err0) = io::read_all(golden)
    if err0 != nil {
        t.common.errorf("%s (level=%d, dict=%q): %v", fn, level, d, err0)
        return
    }
    test_level_dict(t, fn, b0, level, d)
}

function test_level_dict(mutable t: &testing::T, fn: string, b0: [byte], level: integer, d: string) {
    let mutable dict: [byte] = nil
    if d != "" {
        dict = d as [byte]
    }
    let (mutable piper, mutable pipew) = io::pipe()
    defer piper.close()
    concurrently { function() {
        defer pipew.close()
        let (mutable zlibw, mutable err) = new_writer_level_dict(pipew, level, dict)
        if err != nil {
            t.common.errorf("%s (level=%d, dict=%q): %v", fn, level, d, err)
            return
        }
        defer zlibw.close()
        (_, err) = zlibw.write(b0)
        if err != nil {
            t.common.errorf("%s (level=%d, dict=%q): %v", fn, level, d, err)
            return
        }
    }() }
    let (zlibr, err) = new_reader_dict(piper, dict)
    if err != nil {
        t.common.errorf("%s (level=%d, dict=%q): %v", fn, level, d, err)
        return
    }
    defer zlibr.close()
    let (b1, err1) = io::read_all(zlibr)
    if err1 != nil {
        t.common.errorf("%s (level=%d, dict=%q): %v", fn, level, d, err1)
        return
    }
    if b0.length() != b1.length() {
        t.common.errorf("%s (level=%d, dict=%q): length mismatch %d versus %d", fn, level, d, b0.length(), b1.length())
        return
    }
    {
        let mutable i = 0
        while i < b0.length() {
            if b0[i] != b1[i] {
                t.common.errorf("%s (level=%d, dict=%q): mismatch at %d, 0x%02x versus 0x%02x\n", fn, level, d, i, b0[i], b1[i])
                return
            }
            i += 1
        }
    }
}

function test_file_level_dict_reset(mutable t: &testing::T, fn: string, level: integer, dict: [byte]) {
    let mutable b0: [byte] = nil
    let mutable err: Error = nil
    if fn != "" {
        (b0, err) = os::read_file(fn)
        if err != nil {
            t.common.errorf("%s (level=%d): %v", fn, level, err)
            return
        }
    }
    let mutable buf = &bytes::Buffer {}
    let mutable zlibw: &Writer = nil
    if dict == nil {
        (zlibw, err) = new_writer_level(buf, level)
    } else {
        (zlibw, err) = new_writer_level_dict(buf, level, dict)
    }
    if err == nil {
        (_, err) = zlibw.write(b0)
    }
    if err == nil {
        err = zlibw.close()
    }
    if err != nil {
        t.common.errorf("%s (level=%d): %v", fn, level, err)
        return
    }
    let out = buf.string()
    let mutable buf2 = &bytes::Buffer {}
    zlibw.reset(buf2)
    (_, err) = zlibw.write(b0)
    if err == nil {
        err = zlibw.close()
    }
    if err != nil {
        t.common.errorf("%s (level=%d): %v", fn, level, err)
        return
    }
    let out2 = buf2.string()
    if out2 != out {
        t.common.errorf("%s (level=%d): different output after reset (got %d bytes, expected %d", fn, level, out2.length(), out.length())
    }
}

export function test_writer(t: &testing::T) {
    for (i, s) in data {
        let b = s as [byte]
        let tag = fmt::sprintf("#%d", i)
        test_level_dict(t, tag, b, DEFAULT_COMPRESSION, "")
        test_level_dict(t, tag, b, NO_COMPRESSION, "")
        test_level_dict(t, tag, b, HUFFMAN_ONLY, "")
        {
            let mutable level = BEST_SPEED
            while level <= BEST_COMPRESSION {
                test_level_dict(t, tag, b, level, "")
                level += 1
            }
        }
    }
}

export function test_writer_big(t: &testing::T) {
    for (i, fn) in filenames {
        test_file_level_dict(t, fn, DEFAULT_COMPRESSION, "")
        test_file_level_dict(t, fn, NO_COMPRESSION, "")
        test_file_level_dict(t, fn, HUFFMAN_ONLY, "")
        {
            let mutable level = BEST_SPEED
            while level <= BEST_COMPRESSION {
                test_file_level_dict(t, fn, level, "")
                if level >= 1 and testing::short() and testenv::builder() == "" {
                    break
                }
                level += 1
            }
        }
        if i == 0 and testing::short() and testenv::builder() == "" {
            break
        }
    }
}

export function test_writer_dict(t: &testing::T) {
    const DICTIONARY = "0123456789."
    for (i, fn) in filenames {
        test_file_level_dict(t, fn, DEFAULT_COMPRESSION, DICTIONARY)
        test_file_level_dict(t, fn, NO_COMPRESSION, DICTIONARY)
        test_file_level_dict(t, fn, HUFFMAN_ONLY, DICTIONARY)
        {
            let mutable level = BEST_SPEED
            while level <= BEST_COMPRESSION {
                test_file_level_dict(t, fn, level, DICTIONARY)
                if level >= 1 and testing::short() and testenv::builder() == "" {
                    break
                }
                level += 1
            }
        }
        if i == 0 and testing::short() and testenv::builder() == "" {
            break
        }
    }
}

export function test_writer_reset(t: &testing::T) {
    const DICTIONARY = "0123456789."
    for fn in filenames {
        test_file_level_dict_reset(t, fn, NO_COMPRESSION, nil)
        test_file_level_dict_reset(t, fn, DEFAULT_COMPRESSION, nil)
        test_file_level_dict_reset(t, fn, HUFFMAN_ONLY, nil)
        test_file_level_dict_reset(t, fn, NO_COMPRESSION, DICTIONARY as [byte])
        test_file_level_dict_reset(t, fn, DEFAULT_COMPRESSION, DICTIONARY as [byte])
        test_file_level_dict_reset(t, fn, HUFFMAN_ONLY, DICTIONARY as [byte])
        if testing::short() {
            break
        }
        {
            let mutable level = BEST_SPEED
            while level <= BEST_COMPRESSION {
                test_file_level_dict_reset(t, fn, level, nil)
                level += 1
            }
        }
    }
}

export function test_writer_dict_is_used(mutable t: &testing::T) {
    let input = "Lorem ipsum dolor sit amet, consectetur adipisicing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua." as [byte]
    let mutable buf = bytes::Buffer {}
    let (mutable compressor, err) = new_writer_level_dict(&buf, BEST_COMPRESSION, input)
    if err != nil {
        t.common.errorf("error in NewWriterLevelDict: %s", err)
        return
    }
    compressor.write(input)
    compressor.close()
    const EXPECTED_MAX_SIZE = 25
    let output = buf.bytes()
    if output.length() > EXPECTED_MAX_SIZE {
        t.common.errorf("result too large (got %d, want <= %d bytes). Is the dictionary being used?", output.length(), EXPECTED_MAX_SIZE)
    }
}
