// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/gzip/fuzz_test.go
module gzip

import bytes
import encoding.base64
import io
import os
import path.filepath
import strings
import testing

export function fuzz_reader(mutable f: &testing::F) {
    let inp = "Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat. Duis aute irure dolor in reprehenderit in voluptate velit esse cillum dolore eu fugiat nulla pariatur. Excepteur sint occaecat cupidatat non proident, sunt in culpa qui officia deserunt mollit anim id est laborum." as [byte]
    for level in [BEST_SPEED, BEST_COMPRESSION, DEFAULT_COMPRESSION, HUFFMAN_ONLY] {
        let mutable b = bytes::new_buffer(nil)
        let (mutable w, mutable err) = new_writer_level(b, level)
        if err != nil {
            f.common.fatalf("failed to construct writer: %s", err)
        }
        (_, err) = w.write(inp)
        if err != nil {
            f.common.fatalf("failed to write: %s", err)
        }
        f.add(b.bytes())
    }
    let (testdata, err) = os::read_dir("testdata")
    if err != nil {
        f.common.fatalf("failed to read testdata directory: %s", err)
    }
    for de in testdata {
        if de.is_dir() {
            continue
        }
        let (mutable b, mutable err) = os::read_file(filepath::join("testdata", de.name()))
        if err != nil {
            f.common.fatalf("failed to read testdata: %s", err)
        }
        if strings::has_prefix(de.name(), ".base64") {
            (b, err) = base64::std_encoding.decode_string(b as string)
            if err != nil {
                f.common.fatalf("failed to decode base64 testdata: %s", err)
            }
        }
        f.add(b)
    }
    f.fuzz(function(mutable t: &testing::T, b: [byte]) {
        for multistream in [true, false] {
            let (mutable r, err) = new_reader(bytes::new_buffer(b))
            if err != nil {
                continue
            }
            r.multistream(multistream)
            let mutable decompressed = bytes::new_buffer(nil)
            {
                let (_, err) = io::copy(decompressed, r)
                if err != nil {
                    continue
                }
            }
            {
                let err = r.close()
                if err != nil {
                    continue
                }
            }
            for level in [NO_COMPRESSION, BEST_SPEED, BEST_COMPRESSION, DEFAULT_COMPRESSION, HUFFMAN_ONLY] {
                let (mutable w, mutable err) = new_writer_level(io::discard, level)
                if err != nil {
                    t.common.fatalf("failed to construct writer: %s", err)
                }
                (_, err) = w.write(decompressed.bytes())
                if err != nil {
                    t.common.fatalf("failed to write: %s", err)
                }
                {
                    let err = w.flush()
                    if err != nil {
                        t.common.fatalf("failed to flush: %s", err)
                    }
                }
                {
                    let err = w.close()
                    if err != nil {
                        t.common.fatalf("failed to close: %s", err)
                    }
                }
            }
        }
    })
}
