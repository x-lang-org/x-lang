// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/telemetry/internal/configstore/download_windows.go
module configstore

import os.exec
import syscall
import "golang.org/x/sys/windows"

function init() {
    need_no_console = need_no_console_windows
}

function need_no_console_windows(mutable cmd: &exec::Cmd) {
    cmd.sys_proc_attr = &syscall::SysProcAttr { creation_flags: windows::CREATE_NO_WINDOW }
}
