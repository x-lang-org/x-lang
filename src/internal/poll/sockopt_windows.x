// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/sockopt_windows.go
module poll

import syscall

// FD.wsa_ioctl wraps the WSAIoctl network call.
export function (mutable fd: &FD).wsa_ioctl(iocc: uint32, inbuf: &byte, cbif: uint32, outbuf: &byte, cbob: uint32, cbbr: &uint32, overlapped: &syscall::Overlapped, completion_routine: uintptr) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return syscall::wsa_ioctl(fd.sysfd, iocc, inbuf, cbif, outbuf, cbob, cbbr, overlapped, completion_routine)
}
