// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/sha1/example_test.go
module sha1_test

import crypto.sha1
import fmt
import io
import log
import os
import unsafe as _

//go:linkname example_new crypto/sha1.ExampleNew
export function example_new() {
    let h = sha1::new()
    io::write_string(h, "His money is twice tainted:")
    io::write_string(h, " 'taint yours and 'taint mine.")
    fmt::printf("% x", h.sum(nil))
}

//go:linkname example_sum crypto/sha1.ExampleSum
export function example_sum() {
    let data = "This page intentionally left blank." as [byte]
    fmt::printf("% x", sha1::sum(data))
}

//go:linkname example_new_file crypto/sha1.ExampleNew_file
export function example_new_file() {
    let (mutable f, err) = os::open("file.txt")
    if err != nil {
        log::fatal(err)
    }
    defer f.close()
    let h = sha1::new()
    {
        let (_, err) = io::copy(h, f)
        if err != nil {
            log::fatal(err)
        }
    }
    fmt::printf("% x", h.sum(nil))
}
