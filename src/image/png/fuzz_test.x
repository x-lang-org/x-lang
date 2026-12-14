// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/png/fuzz_test.go
module png

import bytes
import image
import os
import path.filepath
import strings
import testing

export function fuzz_decode(mutable f: &testing::F) {
    if testing::short() {
        f.common.skip("Skipping in short mode")
    }
    let (testdata, err) = os::read_dir("../testdata")
    if err != nil {
        f.common.fatalf("failed to read testdata directory: %s", err)
    }
    for de in testdata {
        if de.is_dir() or not strings::has_suffix(de.name(), ".png") {
            continue
        }
        let (b, err) = os::read_file(filepath::join("../testdata", de.name()))
        if err != nil {
            f.common.fatalf("failed to read testdata: %s", err)
        }
        f.add(b)
    }
    f.fuzz(function(mutable t: &testing::T, b: [byte]) {
        let (cfg, _, mutable err) = image::decode_config(bytes::new_reader(b))
        if err != nil {
            return
        }
        if cfg.width * cfg.height > 1e6 {
            return
        }
        let mutable img: image::Image = nil
        let mutable typ: string = ""
        (img, typ, err) = image::decode(bytes::new_reader(b))
        if err != nil or typ != "png" {
            return
        }
        let levels: [CompressionLevel] = [DEFAULT_COMPRESSION, NO_COMPRESSION, BEST_SPEED, BEST_COMPRESSION]
        for l in levels {
            let mutable w = bytes::Buffer {}
            let mutable e = &Encoder { compression_level: l }
            err = e.encode(&w, img)
            if err != nil {
                t.common.errorf("failed to encode valid image: %s", err)
                continue
            }
            let (img1, err) = decode(&w)
            if err != nil {
                t.common.errorf("failed to decode roundtripped image: %s", err)
                continue
            }
            let got = img1.bounds()
            let want = img.bounds()
            if not got.eq(want) {
                t.common.errorf("roundtripped image bounds have changed, got: %s, want: %s", got, want)
            }
        }
    })
}
