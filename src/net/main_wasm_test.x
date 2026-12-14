// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1 || js

// Translated from go1.27.5 src/net/main_wasm_test.go
module net

import os.exec

function install_test_hooks() {
}

function uninstall_test_hooks() {
}

function force_close_sockets() {
}

function add_cmd_inherited_handle(cmd: &exec::Cmd, fd: uintptr) {
}
