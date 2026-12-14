// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/main_plan9_test.go
module net

import os.exec

function install_test_hooks() {
}

function uninstall_test_hooks() {
}

// force_close_sockets must be called only from TestMain.
function force_close_sockets() {
}

function enable_socket_connect() {
}

function disable_socket_connect(network: string) {
}

function add_cmd_inherited_handle(cmd: &exec::Cmd, fd: uintptr) {
}
