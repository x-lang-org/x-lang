// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/fuzz_test.go
module flate

import bytes
import flag
import io
import strconv
import testing

// Fuzzing tweaks:
let fuzz_start_f = flag::int("start", HUFFMAN_ONLY, "Start fuzzing at this level")

let fuzz_end_f = flag::int("end", BEST_COMPRESSION, "End fuzzing at this level (inclusive)")

let fuzz_max_f = flag::int("max", 1 << 20, "Maximum input size")

// fuzz_encoding tests the fuzzer by doing roundtrips.
// Every input is run through the fuzzer at every level.
// Note: When running the fuzzer, it may hit the 10-second timeout on slower CPUs.
export function fuzz_encoding(mutable f: &testing::F) {
    let start_fuzz = *fuzz_start_f
    let end_fuzz = *fuzz_end_f
    let max_size = *fuzz_max_f
    let decoder = new_reader(nil)
    let mutable buf = &bytes::Buffer {}
    let mutable buf2 = &bytes::Buffer {}
    let mutable encs = ([&Writer])::with_length(end_fuzz - start_fuzz + 1)
    for i in 0..<encs.length() {
        let mutable err: Error = nil
        (encs[i], err) = new_writer(nil, i + start_fuzz)
        if err != nil {
            f.common.fatal(err.error())
        }
    }
    f.fuzz(function(mutable t: &testing::T, data: [byte]) {
        if data.length() > max_size {
            return
        }
        {
            let mutable level = start_fuzz
            while level <= end_fuzz {
                if level == DEFAULT_COMPRESSION {
                    level += 1
                    continue
                }
                let mutable msg = "level " + strconv::itoa(level) + ":"
                buf.reset()
                let mutable fw = encs[level - start_fuzz]
                fw.reset(buf)
                let (mutable n, mutable err) = fw.write(data)
                if n != data.length() {
                    t.common.fatal(msg, "short write")
                }
                if err != nil {
                    t.common.fatal(msg, err.error())
                }
                err = fw.close()
                if err != nil {
                    t.common.fatal(msg, err.error())
                }
                let compressed = buf.bytes()
                err = (assert_as<Resetter>(decoder)).reset(buf, nil)
                if err != nil {
                    t.common.fatal(msg, err.error())
                }
                let mutable data2: [byte] = nil
                (data2, err) = io::read_all(decoder)
                if err != nil {
                    t.common.fatal(msg, err.error())
                }
                if not bytes::equal(data, data2) {
                    t.common.fatal(msg + "decompressed not equal")
                }
                msg = "level " + strconv::itoa(level) + " (reset):"
                buf2.reset()
                fw.reset(buf2)
                (n, err) = fw.write(data)
                if n != data.length() {
                    t.common.fatal(msg + "short write")
                }
                if err != nil {
                    t.common.fatal(msg, err.error())
                }
                err = fw.close()
                if err != nil {
                    t.common.fatal(msg, err.error())
                }
                let compressed2 = buf2.bytes()
                err = (assert_as<Resetter>(decoder)).reset(buf2, nil)
                if err != nil {
                    t.common.fatal(msg, err.error())
                }
                (data2, err) = io::read_all(decoder)
                if err != nil {
                    t.common.fatal(msg, err.error())
                }
                if not bytes::equal(data, data2) {
                    t.common.fatal(msg, "decompressed not equal")
                }
                if not bytes::equal(compressed, compressed2) {
                    t.common.fatal(msg, "non-deterministic output")
                }
                level += 1
            }
        }
    })
}
