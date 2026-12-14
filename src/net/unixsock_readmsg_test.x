// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/net/unixsock_readmsg_test.go
module net

import internal.syscall.unix
import os
import syscall
import testing
import time

export function test_unix_conn_read_msg_unix_scm_rights_close_on_exec(mutable t: &testing::T) {
    if not testable_network("unix") {
        t.common.skip("not unix system")
    }
    let (mutable scm_file, mutable err) = os::open(os::DEV_NULL)
    if err != nil {
        t.common.fatalf("file open: %v", err)
    }
    defer scm_file.close()
    let rights = syscall::unix_rights(scm_file.fd() as integer)
    let mutable fds: [integer; 2] = ([integer; 2])::zero()
    (fds, err) = syscall::socketpair(syscall::AF_LOCAL, syscall::SOCK_STREAM, 0)
    if err != nil {
        t.common.fatalf("Socketpair: %v", err)
    }
    let mutable write_file = os::new_file(fds[0] as uintptr, "write-socket")
    defer write_file.close()
    let mutable read_file = os::new_file(fds[1] as uintptr, "read-socket")
    defer read_file.close()
    let mutable cw: Conn = nil
    (cw, err) = file_conn(write_file)
    if err != nil {
        t.common.fatalf("FileConn: %v", err)
    }
    defer cw.close()
    let mutable cr: Conn = nil
    (cr, err) = file_conn(read_file)
    if err != nil {
        t.common.fatalf("FileConn: %v", err)
    }
    defer cr.close()
    let (mutable ucw, mutable ok) = try_as<&UnixConn>(cw)
    if not ok {
        t.common.fatalf("got %T; want UnixConn", cw)
    }
    let mutable ucr: &UnixConn = nil
    (ucr, ok) = try_as<&UnixConn>(cr)
    if not ok {
        t.common.fatalf("got %T; want UnixConn", cr)
    }
    let oob = ([byte])::with_length(syscall::cmsg_space(4))
    err = ucw.conn.set_write_deadline(time::now().add(5 * time::SECOND))
    if err != nil {
        t.common.fatalf("Can't set unix connection timeout: %v", err)
    }
    (_, _, err) = ucw.write_msg_unix(nil, rights, nil)
    if err != nil {
        t.common.fatalf("UnixConn readMsg: %v", err)
    }
    err = ucr.conn.set_read_deadline(time::now().add(5 * time::SECOND))
    if err != nil {
        t.common.fatalf("Can't set unix connection timeout: %v", err)
    }
    let mutable oobn: integer = 0
    (_, oobn, _, _, err) = ucr.read_msg_unix(nil, oob)
    if err != nil {
        t.common.fatalf("UnixConn readMsg: %v", err)
    }
    let mutable scms: [syscall::SocketControlMessage] = nil
    (scms, err) = syscall::parse_socket_control_message(oob[..<oobn])
    if err != nil {
        t.common.fatalf("ParseSocketControlMessage: %v", err)
    }
    if scms.length() != 1 {
        t.common.fatalf("got scms = %#v; expected 1 SocketControlMessage", scms)
    }
    let mutable scm = scms[0]
    let mutable got_f_ds: [integer] = nil
    (got_f_ds, err) = syscall::parse_unix_rights(&scm)
    if err != nil {
        t.common.fatalf("syscall.ParseUnixRights: %v", err)
    }
    if got_f_ds.length() != 1 {
        t.common.fatalf("got FDs %#v: wanted only 1 fd", got_f_ds)
    }
    defer function() {
        {
            let err = syscall::close(got_f_ds[0])
            if err != nil {
                t.common.fatalf("fail to close gotFDs: %v", err)
            }
        }
    }()
    let mutable flags: integer = 0
    (flags, err) = unix::fcntl(got_f_ds[0], syscall::F_GETFD, 0)
    if err != nil {
        t.common.fatalf("Can't get flags of fd:%#v, with err:%v", got_f_ds[0], err)
    }
    if flags & syscall::FD_CLOEXEC == 0 {
        t.common.fatalf("got flags %#x, want %#x (FD_CLOEXEC) set", flags, syscall::FD_CLOEXEC)
    }
}
