// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/windows/version_windows_test.go
module windows_test

import errors
import internal.syscall.windows
import syscall
import testing
import unsafe as _

//go:linkname test_support_unix_socket internal/syscall/windows.TestSupportUnixSocket
export function test_support_unix_socket(mutable t: &testing::T) {
    let mutable d = syscall::WSAData {}
    {
        let err = syscall::wsa_startup(0x202 as uint32, &d)
        if err != nil {
            t.fatal(err)
        }
    }
    defer syscall::wsa_cleanup()
    let got = windows::support_unix_socket()
    let (s, err) = windows::wsa_socket(syscall::AF_UNIX, syscall::SOCK_STREAM, 0, nil, 0, windows::WSA_FLAG_NO_HANDLE_INHERIT)
    if err == nil {
        syscall::closesocket(s)
    }
    let want = not errors::is(err, windows::WSAEAFNOSUPPORT) and not errors::is(err, windows::WSAEINVAL)
    if want != got {
        t.errorf("SupportUnixSocket = %v; want %v", got, want)
    }
}
