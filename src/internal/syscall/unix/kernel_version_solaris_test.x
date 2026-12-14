// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build solaris

// Translated from go1.27.5 src/internal/syscall/unix/kernel_version_solaris_test.go
module unix_test

import internal.syscall.unix
import runtime
import syscall
import testing
import unsafe as _

//go:linkname test_support_sock_nonblock_cloexec internal/syscall/unix.TestSupportSockNonblockCloexec
export function test_support_sock_nonblock_cloexec(mutable t: &testing::T) {
    let (s, mutable err) = syscall::socket(syscall::AF_INET, syscall::SOCK_STREAM | syscall::SOCK_NONBLOCK | syscall::SOCK_CLOEXEC, 0)
    if err == nil {
        syscall::close(s)
    }
    let want_sock = err != syscall::EPROTONOSUPPORT and err != syscall::EINVAL
    let got_sock = unix::support_sock_nonblock_cloexec()
    if want_sock != got_sock {
        t.fatalf("SupportSockNonblockCloexec, got %t; want %t", got_sock, want_sock)
    }
    loop {
        (_, _, err) = syscall::accept4(0, syscall::SOCK_NONBLOCK | syscall::SOCK_CLOEXEC)
        if err != syscall::EINTR {
            break
        }
    }
    let want_accept4 = err != syscall::ENOSYS
    let got_accept4 = unix::support_accept4()
    if want_accept4 != got_accept4 {
        t.fatalf("SupportAccept4, got %t; want %t", got_accept4, want_accept4)
    }
    let (major, minor) = unix::kernel_version()
    t.logf("Kernel version: %d.%d", major, minor)
    if runtime::GOOS == "illumos" {
        if got_sock and got_accept4 and (major < 5 or (major == 5 and minor < 11)) {
            t.fatalf("SupportSockNonblockCloexec and SupportAccept4 are true, but kernel version is older than 5.11, SunOS version: %d.%d", major, minor)
        }
        if not got_sock and not got_accept4 and (major > 5 or (major == 5 and minor >= 11)) {
            t.errorf("SupportSockNonblockCloexec and SupportAccept4 are false, but kernel version is 5.11 or newer, SunOS version: %d.%d", major, minor)
        }
    } else {
        if got_sock and got_accept4 and (major < 11 or (major == 11 and minor < 4)) {
            t.fatalf("SupportSockNonblockCloexec and SupportAccept4 are true, but kernel version is older than 11.4, Solaris version: %d.%d", major, minor)
        }
        if not got_sock and not got_accept4 and (major > 11 or (major == 11 and minor >= 4)) {
            t.errorf("SupportSockNonblockCloexec and SupportAccept4 are false, but kernel version is 11.4 or newer, Solaris version: %d.%d", major, minor)
        }
    }
}
