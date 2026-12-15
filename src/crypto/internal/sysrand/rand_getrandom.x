// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build dragonfly || freebsd || linux || solaris

// X 0.0.2 — src/crypto/internal/sysrand/rand_getrandom.x
module sysrand

import errors
import internal.syscall.unix
import math
import runtime
import syscall

function read_inner(mutable b: [byte]) -> Error {
    let mutable max_size = math::MAX_INT32
    if runtime::GOOS == "solaris" {
        max_size = 133120
    }
    while b.length() > 0 {
        let mutable size = b.length()
        if size > max_size {
            size = max_size
        }
        let (n, err) = unix::get_random(b[..<size], 0)
        if errors::is(err, syscall::ENOSYS) {
            return urandom_read(b)
        }
        if errors::is(err, syscall::EINTR) {
            continue
        }
        if err != nil {
            return err
        }
        b = b[n..]
    }
    return nil
}
