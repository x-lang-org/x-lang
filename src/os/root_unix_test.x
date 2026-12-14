// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm) || wasip1

// Translated from go1.27.5 src/os/root_unix_test.go
module os_test

import fmt
import os
import path.filepath
import runtime
import syscall
import testing
import unsafe as _

//go:linkname test_root_chown os.TestRootChown
export function test_root_chown(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        t.skip("Chown not supported on " + runtime::GOOS)
    }
    let mutable f = new_file(t)
    let (dir, mutable err) = f.stat()
    if err != nil {
        t.fatal(err)
    }
    let sys = assert_as<&syscall::Stat_t>(dir.sys())
    let mutable groups: [integer] = nil
    (groups, err) = os::getgroups()
    if err != nil {
        t.fatal(err)
    }
    groups = groups.appending(os::getgid())
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, target: string, mutable root: &os::Root) {
            if target != "" {
                {
                    let err = os::write_file(target, nil, 0o666)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            }
            for gid in groups {
                let err = root.chown(test.open, -1, gid)
                if err_ends_test(t, err, test.want_error, "root.Chown(%q, -1, %v)", test.open, gid) {
                    return
                }
                check_uid_gid(t, target, sys.uid as integer, gid)
            }
        })
    }
}

//go:linkname test_root_lchown os.TestRootLchown
export function test_root_lchown(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        t.skip("Lchown not supported on " + runtime::GOOS)
    }
    let mutable f = new_file(t)
    let (dir, mutable err) = f.stat()
    if err != nil {
        t.fatal(err)
    }
    let sys = assert_as<&syscall::Stat_t>(dir.sys())
    let mutable groups: [integer] = nil
    (groups, err) = os::getgroups()
    if err != nil {
        t.fatal(err)
    }
    groups = groups.appending(os::getgid())
    for test in root_test_cases {
        test.run(t, function(mutable t: &testing::T, mutable target: string, mutable root: &os::Root) {
            if test.ltarget != "" {
                test.want_error = false
                target = filepath::join(root.name(), test.ltarget)
            } else if target != "" {
                {
                    let err = os::write_file(target, nil, 0o666)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            }
            for gid in groups {
                let err = root.lchown(test.open, -1, gid)
                if err_ends_test(t, err, test.want_error, "root.Lchown(%q, -1, %v)", test.open, gid) {
                    return
                }
                check_uid_gid(t, target, sys.uid as integer, gid)
            }
        })
    }
}

//go:linkname test_root_consistency_chown os.TestRootConsistencyChown
export function test_root_consistency_chown(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        t.skip("Chown not supported on " + runtime::GOOS)
    }
    let (groups, err) = os::getgroups()
    if err != nil {
        t.fatal(err)
    }
    let mutable gid: integer = 0
    if groups.length() == 0 {
        gid = os::getgid()
    } else {
        gid = groups[0]
    }
    for test in root_consistency_test_cases {
        test.run(t, function(t: &testing::T, path: string, r: &os::Root) -> (string, Error) {
            let mutable chown = os::chown
            let mutable lstat = os::lstat
            if r != nil {
                chown = r.chown
                lstat = r.lstat
            }
            let mutable err = chown(path, -1, gid)
            if err != nil {
                return ("", err)
            }
            let mutable fi: os::FileInfo = nil
            (fi, err) = lstat(path)
            if err != nil {
                return ("", err)
            }
            let sys = assert_as<&syscall::Stat_t>(fi.sys())
            return (fmt::sprintf("%v %v", sys.uid, sys.gid), nil)
        })
    }
}

//go:linkname test_root_consistency_lchown os.TestRootConsistencyLchown
export function test_root_consistency_lchown(mutable t: &testing::T) {
    if runtime::GOOS == "wasip1" {
        t.skip("Lchown not supported on " + runtime::GOOS)
    }
    let (groups, err) = os::getgroups()
    if err != nil {
        t.fatal(err)
    }
    let mutable gid: integer = 0
    if groups.length() == 0 {
        gid = os::getgid()
    } else {
        gid = groups[0]
    }
    for test in root_consistency_test_cases {
        test.run(t, function(t: &testing::T, path: string, r: &os::Root) -> (string, Error) {
            let mutable lchown = os::lchown
            let mutable lstat = os::lstat
            if r != nil {
                lchown = r.lchown
                lstat = r.lstat
            }
            let mutable err = lchown(path, -1, gid)
            if err != nil {
                return ("", err)
            }
            let mutable fi: os::FileInfo = nil
            (fi, err) = lstat(path)
            if err != nil {
                return ("", err)
            }
            let sys = assert_as<&syscall::Stat_t>(fi.sys())
            return (fmt::sprintf("%v %v", sys.uid, sys.gid), nil)
        })
    }
}
