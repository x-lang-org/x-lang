// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/telemetry/start_posix.go
module telemetry

import os.exec
import syscall

function init() {
    daemonize = daemonize_posix
}

function daemonize_posix(mutable cmd: &exec::Cmd) {
    cmd.sys_proc_attr = &syscall::SysProcAttr { setsid: true }
}
