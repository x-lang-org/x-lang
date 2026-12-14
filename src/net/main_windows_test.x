// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/main_windows_test.go
module net

import internal.poll
import os.exec
import syscall

// Placeholders for saving original socket system calls.
let orig_wsa_socket = wsa_socket_func

let orig_closesocket = poll::close_func

let orig_connect = connect_func

let orig_connect_ex = poll::connect_ex_func

let orig_listen = listen_func

let orig_accept = poll::accept_func

function install_test_hooks() {
    wsa_socket_func = sw.wsa_socket
    poll::close_func = sw.closesocket
    connect_func = sw.connect
    poll::connect_ex_func = sw.connect_ex
    listen_func = sw.listen
    poll::accept_func = sw.accept_ex
}

function uninstall_test_hooks() {
    wsa_socket_func = orig_wsa_socket
    poll::close_func = orig_closesocket
    connect_func = orig_connect
    poll::connect_ex_func = orig_connect_ex
    listen_func = orig_listen
    poll::accept_func = orig_accept
}

// force_close_sockets must be called only from TestMain.
function force_close_sockets() {
    for s in sw.sockets().keys() {
        poll::close_func(s)
    }
}

function add_cmd_inherited_handle(mutable cmd: &exec::Cmd, fd: uintptr) {
    if cmd.sys_proc_attr == nil {
        cmd.sys_proc_attr = &syscall::SysProcAttr {}
    }
    cmd.sys_proc_attr.additional_inherited_handles = cmd.sys_proc_attr.additional_inherited_handles.appending(fd as syscall::Handle)
}
