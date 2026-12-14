// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/telemetry/start_windows.go
module telemetry

import os.exec
import syscall
import "golang.org/x/sys/windows"

function init() {
    daemonize = daemonize_windows
}

function daemonize_windows(mutable cmd: &exec::Cmd) {
    cmd.sys_proc_attr = &syscall::SysProcAttr { creation_flags: windows::DETACHED_PROCESS }
}
