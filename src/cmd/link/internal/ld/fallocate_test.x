// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || freebsd || linux || (netbsd && go1.25)

// Translated from go1.27.5 src/cmd/link/internal/ld/fallocate_test.go
module ld

import errors
import os
import path.filepath
import runtime
import syscall
import testing

export function test_fallocate(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let filename = filepath::join(dir, "a.out")
    let mutable out = new_out_buf(nil)
    let mutable err = out.open(filename)
    if err != nil {
        t.common.fatalf("Open file failed: %v", err)
    }
    defer out.close()
    loop {
        err = out.fallocate(1 << 10)
        if errors::is(err, errors::err_unsupported) or err == err_no_fallocate {
            t.common.skip("fallocate is not supported")
        }
        if err == syscall::EINTR {
            continue
        }
        if err != nil {
            t.common.fatalf("fallocate failed: %v", err)
        }
        break
    }
    for sz in [1 << 20, 2 << 20, 3 << 20] {
        err = out.mmap(sz as uint64)
        if err != nil {
            t.common.fatalf("Mmap failed: %v", err)
        }
        let (stat, err) = os::stat(filename)
        if err != nil {
            t.common.fatalf("Stat failed: %v", err)
        }
        {
            let got = stat.size()
            if got != sz {
                t.common.errorf("unexpected file size: got %d, want %d", got, sz)
            }
        }
        if runtime::GOOS == "darwin" {
            {
                let got = (assert_as<&syscall::Stat_t>(stat.sys())).blocks
                let want = (sz + 511) / 512
                if got < want {
                    t.common.errorf("unexpected disk usage: got %d blocks, want at least %d", got, want)
                }
            }
        }
        out.munmap()
    }
}
