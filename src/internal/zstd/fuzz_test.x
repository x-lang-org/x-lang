// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/zstd/fuzz_test.go
module zstd

import bytes
import io
import os
import os.exec
import testing

// bad_strings is some inputs that FuzzReader failed on earlier.
let bad_strings = [
    "(\xb5/\xfdd00,\x05\x00\xc4\x0400000000000000000000000000000000000000000000000000000000000000000000000000000 \xa07100000000000000000000000000000000000000000000000000000000000000000000000000aM\x8a2y0B\b",
    "(\xb5/\xfd00$\x05\x0020 00X70000a70000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
    "(\xb5/\xfd00$\x05\x0020 00B00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
    "(\xb5/\xfd00}\x00\x0020\x00\x9000000000000", "(\xb5/\xfd00}\x00\x00&0\x02\x830!000000000",
    "(\xb5/\xfd\x1002000$\x05\x0010\xcc0\xa8100000000100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
    "(\xb5/\xfd\x1002000$\x05\x0000\xcc0\xa8100d\x0000001000000000000000000000000000000000000000000000000000000000000000000000000\x000000000000000000000000000000000000000000000000000000000000000000000000000000",
    "(\xb5/\xfd001\x00\x0000000000000000000",
    "(\xb5/\xfd00\xec\x00\x00&@\x05\x05A7002\x02\x00\x02\x00\x02\x0000000000000000",
    "(\xb5/\xfd00\xec\x00\x00V@\x05\x0517002\x02\x00\x02\x00\x02\x0000000000000000",
    "\x50\x2a\x4d\x18\x02\x00\x00\x00", "(\xb5/\xfd\xe40000000\xfa20\x000"
]

// This is a simple fuzzer to see if the decompressor panics.
export function fuzz_reader(mutable f: &testing::F) {
    for test in tests {
        f.add(test.compressed as [byte])
    }
    for s in bad_strings {
        f.add(s as [byte])
    }
    f.fuzz(function(t: &testing::T, b: [byte]) {
        let r = new_reader(bytes::new_reader(b))
        io::copy(io::discard, r)
    })
}

// Fuzz test to verify that what we decompress is what we compress.
// This isn't a great fuzz test because the fuzzer can't efficiently
// explore the space of decompressor behavior, since it can't see
// what the compressor is doing. But it's better than nothing.
export function fuzz_decompressor(mutable f: &testing::F) {
    let zstd = find_zstd(f)
    for test in tests {
        f.add(test.uncompressed as [byte])
    }
    f.add(bytes::repeat("abcdefghijklmnop" as [byte], 256))
    let mutable buf = bytes::Buffer {}
    {
        let mutable i = 0
        while i < 256 {
            buf.write_byte(i as byte)
            i += 1
        }
    }
    f.add(bytes::repeat(buf.bytes(), 64))
    f.add(big_data(f))
    f.fuzz(function(mutable t: &testing::T, b: [byte]) {
        let mutable cmd = exec::command(zstd, "-z")
        cmd.stdin = bytes::new_reader(b)
        let mutable compressed = bytes::Buffer {}
        cmd.stdout = &compressed
        cmd.stderr = os::stderr
        {
            let err = cmd.run()
            if err != nil {
                t.common.errorf("running zstd failed: %v", err)
            }
        }
        let r = new_reader(bytes::new_reader(compressed.bytes()))
        let (got, err) = io::read_all(r)
        if err != nil {
            t.common.fatal(err)
        }
        if not bytes::equal(got, b) {
            show_diffs(t, got, b)
        }
    })
}

// Fuzz test to check that if we can decompress some data,
// so can zstd, and that we get the same result.
export function fuzz_reverse(mutable f: &testing::F) {
    let zstd = find_zstd(f)
    for test in tests {
        f.add(test.compressed as [byte])
    }
    fuzzing = true
    defer function() {
        fuzzing = false
    }()
    f.fuzz(function(mutable t: &testing::T, b: [byte]) {
        let r = new_reader(bytes::new_reader(b))
        let (mutable go_exp, go_err) = io::read_all(r)
        let mutable cmd = exec::command(zstd, "-d")
        cmd.stdin = bytes::new_reader(b)
        let mutable uncompressed = bytes::Buffer {}
        cmd.stdout = &uncompressed
        cmd.stderr = os::stderr
        let zstd_err = cmd.run()
        let mutable zstd_exp = uncompressed.bytes()
        if go_err == nil and zstd_err == nil {
            if not bytes::equal(zstd_exp, go_exp) {
                show_diffs(t, zstd_exp, go_exp)
            }
        } else {
            let mutable c = go_exp.length()
            if c > zstd_exp.length() {
                c = zstd_exp.length()
            }
            go_exp = go_exp[..<c]
            zstd_exp = zstd_exp[..<c]
            if not bytes::equal(go_exp, zstd_exp) {
                t.common.error("byte mismatch after error")
                t.common.logf("Go error: %v\n", go_err)
                t.common.logf("zstd error: %v\n", zstd_err)
                show_diffs(t, zstd_exp, go_exp)
            }
        }
    })
}
