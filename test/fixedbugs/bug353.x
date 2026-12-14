// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 2089 - internal compiler error

// X 0.0.1 — test/fixedbugs/bug353.x
module main

import io
import os

function echo(fd: io::ReadWriterCloser) {
    let buf: [byte; 1024] = ([byte; 1024])::zero()
    loop {
        let (n, err) = fd.read(buf)
        if err != nil {
            break
        }
        fd.write(buf[0..<n])
    }
}

function main() {
    let (fd, _) = os::open("a.txt")
    echo(fd)
}
