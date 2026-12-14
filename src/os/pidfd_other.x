// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (unix && !linux) || (js && wasm) || wasip1 || windows

// X 0.0.1 — src/os/pidfd_other.x
module os

import syscall
import unsafe as _

//x:linkname ensure_pidfd os.ensurePidfd
function ensure_pidfd(sys_attr: &syscall::SysProcAttr) -> (&syscall::SysProcAttr, boolean) {
    return (sys_attr, false)
}

//x:linkname get_pidfd os.getPidfd
function get_pidfd(_: &syscall::SysProcAttr, _: boolean) -> (uintptr, boolean) {
    return (0, false)
}

//x:linkname pidfd_find os.pidfdFind
function pidfd_find(_: integer) -> (uintptr, Error) {
    return (0, syscall::ENOSYS)
}

function (&Process).pidfd_wait() -> (&ProcessState, Error) {
    panic("unreachable")
}

function (&Process).pidfd_send_signal(_: syscall::Signal) -> Error {
    panic("unreachable")
}
