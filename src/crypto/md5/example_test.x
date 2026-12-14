// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/md5/example_test.go
module md5_test

import crypto.md5
import fmt
import io
import log
import os

export function example_new() {
    let h = md5::new()
    io::write_string(h, "The fog is getting thicker!")
    io::write_string(h, "And Leon's getting laaarger!")
    fmt::printf("%x", h.sum(nil))
}

export function example_sum() {
    let data = "These pretzels are making me thirsty." as [byte]
    fmt::printf("%x", md5::sum(data))
}

export function example_new_file() {
    let (mutable f, err) = os::open("file.txt")
    if err != nil {
        log::fatal(err)
    }
    defer f.close()
    let h = md5::new()
    {
        let (_, err) = io::copy(h, f)
        if err != nil {
            log::fatal(err)
        }
    }
    fmt::printf("%x", h.sum(nil))
}
