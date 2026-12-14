// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/error_test.go
module os_test

import errors
import fmt
import io.fs
import os
import path.filepath
import testing
import unsafe as _

//go:linkname test_err_is_exist os.TestErrIsExist
export function test_err_is_exist(mutable t: &testing::T) {
    t.parallel()
    let (mutable f, mutable err) = os::create_temp("", "_Go_ErrIsExist")
    if err != nil {
        t.fatalf("open ErrIsExist tempfile: %s", err)
        return
    }
    defer os::remove(f.name())
    defer f.close()
    let mutable f2: &os::File = nil
    (f2, err) = os::open_file(f.name(), os::O_RDWR | os::O_CREATE | os::O_EXCL, 0o600)
    if err == nil {
        f2.close()
        t.fatal("Open should have failed")
    }
    {
        let s = check_error_predicate("os.IsExist", os::is_exist, err, fs::err_exist)
        if s != "" {
            t.fatal(s)
        }
    }
}

//go:linkname test_err_not_exist os.testErrNotExist
function test_err_not_exist(mutable t: &testing::T, name: string) -> string {
    let (original_wd, mutable err) = os::getwd()
    if err != nil {
        t.fatal(err)
    }
    let mutable f: &os::File = nil
    (f, err) = os::open(name)
    if err == nil {
        f.close()
        return "Open should have failed"
    }
    {
        let s = check_error_predicate("os.IsNotExist", os::is_not_exist, err, fs::err_not_exist)
        if s != "" {
            return s
        }
    }
    err = os::chdir(name)
    if err == nil {
        {
            let err = os::chdir(original_wd)
            if err != nil {
                t.fatalf("Chdir should have failed, failed to restore original working directory: %v", err)
            }
        }
        return "Chdir should have failed, restored original working directory"
    }
    {
        let s = check_error_predicate("os.IsNotExist", os::is_not_exist, err, fs::err_not_exist)
        if s != "" {
            return s
        }
    }
    return ""
}

//go:linkname test_err_is_not_exist os.TestErrIsNotExist
export function test_err_is_not_exist(mutable t: &testing::T) {
    let tmp_dir = t.temp_dir()
    let mutable name = filepath::join(tmp_dir, "NotExists")
    {
        let s = test_err_not_exist(t, name)
        if s != "" {
            t.fatal(s)
        }
    }
    name = filepath::join(name, "NotExists2")
    {
        let s = test_err_not_exist(t, name)
        if s != "" {
            t.fatal(s)
        }
    }
}

//go:linkname check_error_predicate os.checkErrorPredicate
function check_error_predicate(pred_name: string, pred: (Error) -> boolean, err: Error, target: Error) -> string {
    if not pred(err) {
        return fmt::sprintf("%s does not work as expected for %#v", pred_name, err)
    }
    if not errors::is(err, target) {
        return fmt::sprintf("errors.Is(%#v, %#v) = false, want true", err, target)
    }
    return ""
}

struct IsExistTest {
    err: Error,
    is: boolean,
    isnot: boolean,
}

//go:linkname is_exist_tests os.isExistTests
let mutable is_exist_tests: [IsExistTest] = [
    IsExistTest { err: &fs::PathError { err: fs::err_invalid }, is: false, isnot: false },
    IsExistTest { err: &fs::PathError { err: fs::err_permission }, is: false, isnot: false },
    IsExistTest { err: &fs::PathError { err: fs::err_exist }, is: true, isnot: false },
    IsExistTest { err: &fs::PathError { err: fs::err_not_exist }, is: false, isnot: true },
    IsExistTest { err: &fs::PathError { err: fs::err_closed }, is: false, isnot: false },
    IsExistTest { err: &os::LinkError { err: fs::err_invalid }, is: false, isnot: false },
    IsExistTest { err: &os::LinkError { err: fs::err_permission }, is: false, isnot: false },
    IsExistTest { err: &os::LinkError { err: fs::err_exist }, is: true, isnot: false },
    IsExistTest { err: &os::LinkError { err: fs::err_not_exist }, is: false, isnot: true },
    IsExistTest { err: &os::LinkError { err: fs::err_closed }, is: false, isnot: false },
    IsExistTest { err: &os::SyscallError { err: fs::err_not_exist }, is: false, isnot: true },
    IsExistTest { err: &os::SyscallError { err: fs::err_exist }, is: true, isnot: false },
    IsExistTest { err: nil, is: false, isnot: false }
]

//go:linkname test_is_exist os.TestIsExist
export function test_is_exist(mutable t: &testing::T) {
    for tt in is_exist_tests {
        {
            let is = os::is_exist(tt.err)
            if is != tt.is {
                t.errorf("os.IsExist(%T %v) = %v, want %v", tt.err, tt.err, is, tt.is)
            }
        }
        {
            let is = errors::is(tt.err, fs::err_exist)
            if is != tt.is {
                t.errorf("errors.Is(%T %v, fs.ErrExist) = %v, want %v", tt.err, tt.err, is, tt.is)
            }
        }
        {
            let isnot = os::is_not_exist(tt.err)
            if isnot != tt.isnot {
                t.errorf("os.IsNotExist(%T %v) = %v, want %v", tt.err, tt.err, isnot, tt.isnot)
            }
        }
        {
            let isnot = errors::is(tt.err, fs::err_not_exist)
            if isnot != tt.isnot {
                t.errorf("errors.Is(%T %v, fs.ErrNotExist) = %v, want %v", tt.err, tt.err, isnot, tt.isnot)
            }
        }
    }
}

struct IsPermissionTest {
    err: Error,
    want: boolean,
}

//go:linkname is_permission_tests os.isPermissionTests
let mutable is_permission_tests: [IsPermissionTest] = [IsPermissionTest { err: nil, want: false }, IsPermissionTest { err: &fs::PathError { err: fs::err_permission }, want: true }, IsPermissionTest { err: &os::SyscallError { err: fs::err_permission }, want: true }]

//go:linkname test_is_permission os.TestIsPermission
export function test_is_permission(mutable t: &testing::T) {
    for tt in is_permission_tests {
        {
            let got = os::is_permission(tt.err)
            if got != tt.want {
                t.errorf("os.IsPermission(%#v) = %v; want %v", tt.err, got, tt.want)
            }
        }
        {
            let got = errors::is(tt.err, fs::err_permission)
            if got != tt.want {
                t.errorf("errors.Is(%#v, fs.ErrPermission) = %v; want %v", tt.err, got, tt.want)
            }
        }
    }
}

//go:linkname test_err_path_nul os.TestErrPathNUL
export function test_err_path_nul(mutable t: &testing::T) {
    t.parallel()
    let (mutable f, mutable err) = os::create_temp("", "_Go_ErrPathNUL\x00")
    if err == nil {
        f.close()
        t.fatal("TempFile should have failed")
    }
    (f, err) = os::create_temp("", "_Go_ErrPathNUL")
    if err != nil {
        t.fatalf("open ErrPathNUL tempfile: %s", err)
    }
    defer os::remove(f.name())
    defer f.close()
    let mutable f2: &os::File = nil
    (f2, err) = os::open_file(f.name(), os::O_RDWR, 0o600)
    if err != nil {
        t.fatalf("open ErrPathNUL: %s", err)
    }
    f2.close()
    (f2, err) = os::open_file(f.name() + "\x00", os::O_RDWR, 0o600)
    if err == nil {
        f2.close()
        t.fatal("Open should have failed")
    }
}

//go:linkname test_path_error_unwrap os.TestPathErrorUnwrap
export function test_path_error_unwrap(mutable t: &testing::T) {
    let pe = &fs::PathError { err: fs::err_invalid }
    if not errors::is(pe, fs::err_invalid) {
        t.error("errors.Is failed, wanted success")
    }
}

struct MyErrorIs {
    error_field: Error,
}

export function (self_recv: MyErrorIs).error() -> string {
    return self_recv.error_field.error()
}

export function (e: MyErrorIs).is(target: Error) -> boolean {
    return target == e.error_field
}

//go:linkname test_error_is_methods os.TestErrorIsMethods
export function test_error_is_methods(mutable t: &testing::T) {
    if os::is_permission(MyErrorIs { error_field: fs::err_permission }) {
        t.error("os.IsPermission(err) = true when err.Is(fs.ErrPermission), wanted false")
    }
}
