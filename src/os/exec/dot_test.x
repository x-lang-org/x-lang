// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/exec/dot_test.go
module exec_test

import errors
import internal.testenv
import os
import os.exec as .
import path.filepath
import runtime
import strings
import testing

let path_var: string = function() -> string {
    if runtime::GOOS == "plan9" {
        return "path"
    }
    return "PATH"
}()

export function test_look_path(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let tmp_dir = filepath::join(t.common.temp_dir(), "testdir")
    {
        let err = os::mkdir(tmp_dir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable executable = "execabs-test"
    if runtime::GOOS == "windows" {
        executable += ".exe"
    }
    {
        let err = os::write_file(filepath::join(tmp_dir, executable), [1, 2, 3], 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    t.chdir(tmp_dir)
    t.common.logf(". is %#q", tmp_dir)
    let orig_path = os::getenv(path_var)
    for errdot in ["1", "0"] {
        t.run("GODEBUG=execerrdot=" + errdot, function(mutable t: &testing::T) {
            t.setenv("GODEBUG", "execerrdot=" + errdot + ",execwait=2")
            for dir in [".", "../testdir"] {
                t.run(path_var + "=" + dir, function(mutable t: &testing::T) {
                    t.setenv(path_var, dir + (filepath::LIST_SEPARATOR as string) + orig_path)
                    let mutable good = dir + "/execabs-test"
                    {
                        let (found, err) = look_path(good)
                        if err != nil or not strings::has_prefix(found, good) {
                            t.common.fatalf("LookPath(%#q) = %#q, %v, want \"%s...\", nil", good, found, err, good)
                        }
                    }
                    if runtime::GOOS == "windows" {
                        good = dir + "\\execabs-test"
                        {
                            let (found, err) = look_path(good)
                            if err != nil or not strings::has_prefix(found, good) {
                                t.common.fatalf("LookPath(%#q) = %#q, %v, want \"%s...\", nil", good, found, err, good)
                            }
                        }
                    }
                    let (_, err) = look_path("execabs-test")
                    if errdot == "1" {
                        if err == nil {
                            t.common.fatalf("LookPath didn't fail when finding a non-relative path")
                        } else if not errors::is(err, err_dot) {
                            t.common.fatalf("LookPath returned unexpected error: want Is ErrDot, got %q", err)
                        }
                    } else {
                        if err != nil {
                            t.common.fatalf("LookPath failed unexpectedly: %v", err)
                        }
                    }
                    let mutable cmd = command("execabs-test")
                    if errdot == "1" {
                        if cmd.err == nil {
                            t.common.fatalf("Command didn't fail when finding a non-relative path")
                        } else if not errors::is(cmd.err, err_dot) {
                            t.common.fatalf("Command returned unexpected error: want Is ErrDot, got %q", cmd.err)
                        }
                        cmd.err = nil
                    } else {
                        if cmd.err != nil {
                            t.common.fatalf("Command failed unexpectedly: %v", err)
                        }
                    }
                    {
                        let err = cmd.run()
                        if err == nil {
                            t.common.fatalf("Run did not fail: expected exec error")
                        } else if errors::is(err, err_dot) {
                            t.common.fatalf("Run returned unexpected error ErrDot: want error like ENOEXEC: %q", err)
                        }
                    }
                })
            }
        })
    }
    t.run(path_var + "=$PWD", function(mutable t: &testing::T) {
        t.setenv(path_var, tmp_dir + (filepath::LIST_SEPARATOR as string) + orig_path)
        let good = filepath::join(tmp_dir, "execabs-test")
        {
            let (found, err) = look_path(good)
            if err != nil or not strings::has_prefix(found, good) {
                t.common.fatalf("LookPath(%#q) = %#q, %v, want \\\"%s...\\\", nil", good, found, err, good)
            }
        }
        {
            let (found, err) = look_path("execabs-test")
            if err != nil or not strings::has_prefix(found, good) {
                t.common.fatalf("LookPath(%#q) = %#q, %v, want \\\"%s...\\\", nil", "execabs-test", found, err, good)
            }
        }
        let cmd = command("execabs-test")
        if cmd.err != nil {
            t.common.fatalf("Command(%#q).Err = %v; want nil", "execabs-test", cmd.err)
        }
    })
    t.run(path_var + "=$OTHER", function(mutable t: &testing::T) {
        let mutable want_err_dot = false
        t.setenv(path_var, "")
        {
            let (found, err) = look_path("execabs-test")
            if errors::is(err, err_dot) {
                want_err_dot = true
            } else if err == nil {
                t.common.fatalf("with PATH='', LookPath(%#q) = %#q; want non-nil error", "execabs-test", found)
            }
        }
        let dir = t.common.temp_dir()
        let mutable executable = "execabs-test"
        if runtime::GOOS == "windows" {
            executable += ".exe"
        }
        {
            let err = os::write_file(filepath::join(dir, executable), [1, 2, 3], 0o777)
            if err != nil {
                t.common.fatal(err)
            }
        }
        t.setenv(path_var, dir + (filepath::LIST_SEPARATOR as string) + orig_path)
        let (found, err) = look_path("execabs-test")
        if want_err_dot {
            let want_found = filepath::join(".", executable)
            if found != want_found or not errors::is(err, err_dot) {
                t.common.fatalf("LookPath(%#q) = %#q, %v, want %#q, Is ErrDot", "execabs-test", found, err, want_found)
            }
        } else {
            let want_found = filepath::join(dir, executable)
            if found != want_found or err != nil {
                t.common.fatalf("LookPath(%#q) = %#q, %v, want %#q, nil", "execabs-test", found, err, want_found)
            }
        }
    })
    let checker = function(test: string) -> (&testing::T) -> unit {
        return function(mutable t: &testing::T) {
            t.common.helper()
            t.common.logf("PATH=%s", os::getenv("PATH"))
            let (p, err) = look_path(test)
            if err == nil {
                t.common.errorf("%q: error expected, got nil", test)
            }
            if p != "" {
                t.common.errorf("%q: path returned should be \"\". Got %q", test, p)
            }
        }
    }
    t.run(path_var + "=$OTHER2", function(mutable t: &testing::T) {
        t.run("empty", checker(""))
        t.run("dot", checker("."))
        t.run("dotdot1", checker("abc/.."))
        t.run("dotdot2", checker(".."))
    })
    t.run(path_var + "=exe", function(mutable t: &testing::T) {
        t.setenv(path_var, testenv::executable(t))
        t.run("empty", checker(""))
        t.run("dot", checker("."))
        t.run("dotdot1", checker("abc/.."))
        t.run("dotdot2", checker(".."))
    })
    t.run(path_var + "=exe/xx", function(mutable t: &testing::T) {
        t.setenv(path_var, filepath::join(testenv::executable(t), "xx"))
        t.run("empty", checker(""))
        t.run("dot", checker("."))
        t.run("dotdot1", checker("abc/.."))
        t.run("dotdot2", checker(".."))
    })
}
