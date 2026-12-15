// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build windows

// X 0.0.3 — src/internal/syscall/windows/exec_windows_test.x
module windows_test

import fmt
import internal.syscall.windows
import internal.testenv
import os
import os.exec
import syscall
import testing
import unsafe

export function test_run_at_low_integrity(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        let (wil, err) = get_process_integrity_level()
        if err != nil {
            fmt::fprintf(os::stderr, "error: %s\n", err.error())
            os::exit(9)
            return
        }
        fmt::printf("%s", wil)
        os::exit(0)
        return
    }
    let mutable cmd = exec::command(testenv::executable(t), "-test.run=^test_run_at_low_integrity$", "--")
    cmd.env = ["GO_WANT_HELPER_PROCESS=1"]
    let (token, mutable err) = get_integrity_level_token(SID_WIL_LOW)
    if err != nil {
        t.fatal(err)
    }
    defer token.close()
    cmd.sys_proc_attr = &syscall::SysProcAttr { token: token }
    let (out, _re_0_1) = cmd.combined_output()
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    if out as string != SID_WIL_LOW {
        t.fatalf("Child process did not run as low integrity level: %s", out as string)
    }
}

const SID_WIL_LOW = "S-1-16-4096"

function get_process_integrity_level() -> (string, Error) {
    let (proc_token, mutable err) = syscall::open_current_process_token()
    if err != nil {
        return ("", err)
    }
    defer proc_token.close()
    let (p, _re_1_1) = token_get_info(proc_token, syscall::TOKEN_INTEGRITY_LEVEL, 64)
    err = _re_1_1
    if err != nil {
        return ("", err)
    }
    let tml = p as &windows::TOKEN_MANDATORY_LABEL
    let mutable sid = tml.label.sid as unsafe::Pointer as &syscall::SID
    return sid.string()
}

function token_get_info(t: syscall::Token, class_val: uint32, init_size: integer) -> (unsafe::Pointer, Error) {
    let mutable n = init_size as uint32
    loop {
        let mutable b = ([byte])::with_length(n)
        let e = syscall::get_token_information(t, class_val, &b[0], b.length() as uint32, &n)
        if e == nil {
            return ((&b[0]) as unsafe::Pointer, nil)
        }
        if e != syscall::ERROR_INSUFFICIENT_BUFFER {
            return (nil, e)
        }
        if n <= b.length() as uint32 {
            return (nil, e)
        }
    }
}

function get_integrity_level_token(wns: string) -> (syscall::Token, Error) {
    let mutable proc_token: syscall::Token = 0
    let mutable token: syscall::Token = 0
    let (proc, mutable err) = syscall::get_current_process()
    if err != nil {
        return (0, err)
    }
    defer syscall::close_handle(proc)
    err = syscall::open_process_token(proc, syscall::TOKEN_DUPLICATE | syscall::TOKEN_ADJUST_DEFAULT | syscall::TOKEN_QUERY | syscall::TOKEN_ASSIGN_PRIMARY, &proc_token)
    if err != nil {
        return (0, err)
    }
    defer proc_token.close()
    let (sid, _re_2_1) = syscall::string_to_sid(wns)
    err = _re_2_1
    if err != nil {
        return (0, err)
    }
    let mutable tml = &windows::TOKEN_MANDATORY_LABEL {}
    tml.label.attributes = windows::SE_GROUP_INTEGRITY
    tml.label.sid = sid
    err = windows::duplicate_token_ex(proc_token, 0, nil, windows::SECURITY_IMPERSONATION, windows::TOKEN_PRIMARY, &token)
    if err != nil {
        return (0, err)
    }
    err = windows::set_token_information(token, syscall::TOKEN_INTEGRITY_LEVEL, tml as unsafe::Pointer, tml.size())
    if err != nil {
        token.close()
        return (0, err)
    }
    return (token, nil)
}
