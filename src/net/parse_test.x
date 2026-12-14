// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/parse_test.go
module net

import bufio
import os
import runtime
import testing

export function test_read_line(mutable t: &testing::T) {
    when runtime::GOOS is {
        "android" | "plan9" | "windows" | "wasip1" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    let filename = "/etc/services"
    let (mutable fd, mutable err) = os::open(filename)
    if err != nil {
        t.common.skipf("skipping because failed to open /etc/services: %v", err)
    }
    defer fd.close()
    let mutable br = bufio::new_reader(fd)
    let mutable file: &File = nil
    (file, err) = open(filename)
    if file == nil {
        t.common.fatal(err)
    }
    defer file.close()
    let mutable lineno = 1
    let mutable byteno = 0
    loop {
        let (mutable bline, berr) = br.read_string('\n')
        {
            let n = bline.length()
            if n > 0 {
                bline = bline[0..<n - 1]
            }
        }
        let (line, ok) = file.read_line()
        if (berr != nil) != not ok or bline != line {
            t.common.fatalf("%s:%d (#%d)\nbufio => %q, %v\nnet => %q, %v", filename, lineno, byteno, bline, berr, line, ok)
        }
        if not ok {
            break
        }
        lineno += 1
        byteno += line.length() + 1
    }
}

export function test_dtoi(mutable t: &testing::T) {
    for tt in [
        struct { in: string, out: integer, off: integer, ok: boolean } { in: "", out: 0, off: 0, ok: false },
        struct { in: string, out: integer, off: integer, ok: boolean } { in: "0", out: 0, off: 1, ok: true },
        struct { in: string, out: integer, off: integer, ok: boolean } { in: "65536", out: 65536, off: 5, ok: true },
        struct { in: string, out: integer, off: integer, ok: boolean } { in: "123456789", out: BIG, off: 8, ok: false },
        struct { in: string, out: integer, off: integer, ok: boolean } { in: "-0", out: 0, off: 0, ok: false },
        struct { in: string, out: integer, off: integer, ok: boolean } { in: "-1234", out: 0, off: 0, ok: false }
    ] {
        let (n, i, ok) = dtoi(tt.in)
        if n != tt.out or i != tt.off or ok != tt.ok {
            t.common.errorf("got %d, %d, %v; want %d, %d, %v", n, i, ok, tt.out, tt.off, tt.ok)
        }
    }
}
