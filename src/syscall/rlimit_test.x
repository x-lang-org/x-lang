// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.1 — src/syscall/rlimit_test.x
module syscall_test

import os
import runtime
import testing
import unsafe as _

//x:linkname test_open_file_limit syscall.TestOpenFileLimit
export function test_open_file_limit(mutable t: &testing::T) {
    let mutable file_count = 1200
    if runtime::GOOS == "openbsd" {
        file_count = 768
    }
    let mutable files: [&os::File] = nil
    {
        let mutable i = 0
        while i < file_count {
            let (f, err) = os::open("rlimit.go")
            if err != nil {
                t.error(err)
                break
            }
            files = files.appending(f)
            i += 1
        }
    }
    for f in files {
        f.close()
    }
}
