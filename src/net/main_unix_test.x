// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/net/main_unix_test.go
module net

import internal.poll
import os.exec

// Placeholders for saving original socket system calls.
let orig_socket = socket_func

let orig_close = poll::close_func

let orig_connect = connect_func

let orig_listen = listen_func

let orig_accept = poll::accept_func

let orig_getsockopt_int = getsockopt_int_func

let mutable extra_test_hook_installers: [() -> unit] = nil

let mutable extra_test_hook_uninstallers: [() -> unit] = nil

function install_test_hooks() {
    socket_func = sw.socket
    poll::close_func = sw.close
    connect_func = sw.connect
    listen_func = sw.listen
    poll::accept_func = sw.accept
    getsockopt_int_func = sw.getsockopt_int
    for fn in extra_test_hook_installers {
        fn()
    }
}

function uninstall_test_hooks() {
    socket_func = orig_socket
    poll::close_func = orig_close
    connect_func = orig_connect
    listen_func = orig_listen
    poll::accept_func = orig_accept
    getsockopt_int_func = orig_getsockopt_int
    for fn in extra_test_hook_uninstallers {
        fn()
    }
}

// force_close_sockets must be called only from TestMain.
function force_close_sockets() {
    for s in sw.sockets().keys() {
        poll::close_func(s)
    }
}

function add_cmd_inherited_handle(cmd: &exec::Cmd, fd: uintptr) {
}
