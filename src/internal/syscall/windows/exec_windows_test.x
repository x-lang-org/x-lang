// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/internal/syscall/windows/exec_windows_test.go
module windows_test

import fmt
import internal.syscall.windows
import internal.testenv
import os
import os.exec
import syscall
import testing
import unsafe

//go:linkname test_run_at_low_integrity internal/syscall/windows.TestRunAtLowIntegrity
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
    let mutable cmd = exec::command(testenv::executable(t), "-test.run=^TestRunAtLowIntegrity$", "--")
    cmd.env = ["GO_WANT_HELPER_PROCESS=1"]
    let (token, mutable err) = get_integrity_level_token(SID_WIL_LOW)
    if err != nil {
        t.fatal(err)
    }
    defer token.close()
    cmd.sys_proc_attr = &syscall::SysProcAttr { token: token }
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        t.fatal(err)
    }
    if out as string != SID_WIL_LOW {
        t.fatalf("Child process did not run as low integrity level: %s", out as string)
    }
}

const SID_WIL_LOW = "S-1-16-4096"

//go:linkname get_process_integrity_level internal/syscall/windows.getProcessIntegrityLevel
function get_process_integrity_level() -> (string, Error) {
    let (proc_token, mutable err) = syscall::open_current_process_token()
    if err != nil {
        return ("", err)
    }
    defer proc_token.close()
    let mutable p: unsafe::Pointer = nil
    (p, err) = token_get_info(proc_token, syscall::TOKEN_INTEGRITY_LEVEL, 64)
    if err != nil {
        return ("", err)
    }
    let tml = p as &windows::TOKEN_MANDATORY_LABEL
    let mutable sid = tml.label.sid as unsafe::Pointer as &syscall::SID
    return sid.string()
}

//go:linkname token_get_info internal/syscall/windows.tokenGetInfo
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

//go:linkname get_integrity_level_token internal/syscall/windows.getIntegrityLevelToken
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
    let mutable sid: &syscall::SID = nil
    (sid, err) = syscall::string_to_sid(wns)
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
