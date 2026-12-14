// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (unix && !linux) || (js && wasm) || wasip1 || windows

// Translated from go1.27.5 src/os/pidfd_other.go
module os

import syscall

function ensure_pidfd(sys_attr: &syscall::SysProcAttr) -> (&syscall::SysProcAttr, boolean) {
    return (sys_attr, false)
}

function get_pidfd(_: &syscall::SysProcAttr, _: boolean) -> (uintptr, boolean) {
    return (0, false)
}

function pidfd_find(_: integer) -> (uintptr, Error) {
    return (0, syscall::ENOSYS)
}

function (&Process).pidfd_wait() -> (&ProcessState, Error) {
    panic("unreachable")
}

function (&Process).pidfd_send_signal(_: syscall::Signal) -> Error {
    panic("unreachable")
}
