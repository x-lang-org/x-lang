// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/os/getwd_unix_test.go
module os_test

import errors
import os as .
import path.filepath
import runtime
import strings
import syscall
import testing
import unsafe as _

//go:linkname test_getwd_deep os.TestGetwdDeep
export function test_getwd_deep(t: &testing::T) {
    test_getwd_deep_inner(t, false)
}

//go:linkname test_getwd_deep_with_pwd_set os.TestGetwdDeepWithPWDSet
export function test_getwd_deep_with_pwd_set(t: &testing::T) {
    test_getwd_deep_inner(t, true)
}

//go:linkname test_getwd_deep_inner os.testGetwdDeep
// test_getwd_deep_inner checks that os.Getwd is able to return paths
// longer than syscall.PathMax (with or without PWD set).
function test_getwd_deep_inner(mutable t: &testing::T, set_pwd: boolean) {
    let temp_dir = t.temp_dir()
    let mutable dir = temp_dir
    t.chdir(dir)
    if set_pwd {
        t.setenv("PWD", dir)
    } else {
        t.setenv("PWD", "")
    }
    let name = strings::repeat("a", 200)
    loop {
        {
            let err = mkdir(name, 0o700)
            if err != nil {
                t.fatal(err)
            }
        }
        {
            let err = chdir(name)
            if err != nil {
                t.fatal(err)
            }
        }
        if set_pwd {
            dir += "/" + name
            {
                let err = setenv("PWD", dir)
                if err != nil {
                    t.fatal(err)
                }
            }
            t.logf(" $PWD len: %d", dir.length())
        }
        let (wd, err) = getwd()
        t.logf("Getwd len: %d", wd.length())
        if err != nil {
            if errors::is(err, syscall::EACCES) or errors::is(err, syscall::EPERM) {
                t.logf("ignoring EACCES/EPERM error: %v", err)
                break
            }
            t.fatal(err)
        }
        if set_pwd and wd != dir {
            if dir.length() > 1000 {
                let (sym_dir, err) = filepath::eval_symlinks(temp_dir)
                if err == nil and sym_dir != temp_dir {
                    t.logf("EvalSymlinks(%q) = %q", temp_dir, sym_dir)
                    if strings::replace(dir, temp_dir, sym_dir, 1) == wd {
                        break
                    }
                }
            }
            t.fatalf("Getwd: got %q, want same value as $PWD: %q", wd, dir)
        }
        {
            let (_, err) = stat(wd)
            if err != nil or wd.length() > 4096 {
                t.logf("Done; len(wd)=%d", wd.length())
                when {
                    err == nil => {
                    }
                    errors::is(err, syscall::ENAMETOOLONG) => {
                    }
                    runtime::GOOS == "dragonfly" and errors::is(err, syscall::EFAULT) => {
                    }
                    _ => {
                        t.fatalf("unexpected Stat error: %v", err)
                    }
                }
                break
            }
        }
    }
}
