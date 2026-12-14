// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin || freebsd || solaris

// Translated from go1.27.5 src/net/unixsock_readmsg_cloexec.go
module net

import syscall

const READ_MSG_FLAGS = 0

function set_read_msg_close_on_exec(oob: [byte]) {
    let (scms, err) = syscall::parse_socket_control_message(oob)
    if err != nil {
        return
    }
    for scm in scms {
        if scm.header.level == syscall::SOL_SOCKET and scm.header.type == syscall::SCM_RIGHTS {
            let (fds, err) = syscall::parse_unix_rights(&scm)
            if err != nil {
                continue
            }
            for fd in fds {
                syscall::close_on_exec(fd)
            }
        }
    }
}
