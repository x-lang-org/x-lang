// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// If you update this constraint, also update internal/platform.FuzzSupported.
//
//go:build !darwin && !freebsd && !linux && !openbsd && !windows

// Translated from go1.27.5 src/internal/fuzz/sys_unimplemented.go
module fuzz

import os
import os.exec

struct SharedMemSys {}

function shared_mem_map_file(f: &os::File, size: integer, remove_on_close: boolean) -> (&SharedMem, Error) {
    panic("not implemented")
}

export function (m: &SharedMem).close() -> Error {
    panic("not implemented")
}

function set_worker_comm(cmd: &exec::Cmd, comm: WorkerComm) {
    panic("not implemented")
}

function get_worker_comm() -> (WorkerComm, Error) {
    panic("not implemented")
}

function is_interrupt_error(err: Error) -> boolean {
    panic("not implemented")
}

function termination_signal(err: Error) -> (os::Signal, boolean) {
    panic("not implemented")
}

function is_crash_signal(signal: os::Signal) -> boolean {
    panic("not implemented")
}
