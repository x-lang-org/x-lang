// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || openbsd

// Translated from go1.27.5 src/syscall/syscall_bsd_test.go
module syscall_test

import os.exec
import syscall
import testing
import unsafe as _

export const MNT_WAIT = 1

export const MNT_NOWAIT = 2

//go:linkname test_getfsstat syscall.TestGetfsstat
export function test_getfsstat(mutable t: &testing::T) {
    const FLAGS = MNT_NOWAIT
    let (n, mutable err) = syscall::getfsstat(nil, FLAGS)
    t.logf("Getfsstat(nil, %d) = (%v, %v)", FLAGS, n, err)
    if err != nil {
        t.fatal(err)
    }
    let data = ([syscall::Statfs_t])::with_length(n)
    let mutable n2: integer = 0
    (n2, err) = syscall::getfsstat(data, FLAGS)
    t.logf("Getfsstat([]syscall.Statfs_t, %d) = (%v, %v)", FLAGS, n2, err)
    if err != nil {
        t.fatal(err)
    }
    if n != n2 {
        t.errorf("Getfsstat(nil) = %d, but subsequent Getfsstat(slice) = %d", n, n2)
    }
    for (i, stat) in data {
        if stat == syscall::Statfs_t {} {
            t.errorf("index %v is an empty Statfs_t struct", i)
        }
    }
    if t.failed() {
        for (i, stat) in data[..<n2] {
            t.logf("data[%v] = %+v", i, stat)
        }
        let (mount, err) = exec::command("mount").combined_output()
        if err != nil {
            t.logf("mount: %v\n%s", err, mount)
        } else {
            t.logf("mount: %s", mount)
        }
    }
}
