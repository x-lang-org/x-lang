// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.1 — src/net/unixsock_readmsg_test.x
module net

import internal.syscall.unix
import os
import syscall
import testing
import time

export function test_unix_conn_read_msg_unix_scm_rights_close_on_exec(mutable t: &testing::T) {
    if not testable_network("unix") {
        t.skip("not unix system")
    }
    let (mutable scm_file, mutable err) = os::open(os::DEV_NULL)
    if err != nil {
        t.fatalf("file open: %v", err)
    }
    defer scm_file.close()
    let rights = syscall::unix_rights(scm_file.fd() as integer)
    let (fds, _re_0_1) = syscall::socketpair(syscall::AF_LOCAL, syscall::SOCK_STREAM, 0)
    err = _re_0_1
    if err != nil {
        t.fatalf("Socketpair: %v", err)
    }
    let mutable write_file = os::new_file(fds[0] as uintptr, "write-socket")
    defer write_file.close()
    let mutable read_file = os::new_file(fds[1] as uintptr, "read-socket")
    defer read_file.close()
    let (cw, _re_1_1) = file_conn(write_file)
    err = _re_1_1
    if err != nil {
        t.fatalf("FileConn: %v", err)
    }
    defer cw.close()
    let (cr, _re_2_1) = file_conn(read_file)
    err = _re_2_1
    if err != nil {
        t.fatalf("FileConn: %v", err)
    }
    defer cr.close()
    let (mutable ucw, mutable ok) = try_as<&UnixConn>(cw)
    if not ok {
        t.fatalf("got %T; want UnixConn", cw)
    }
    let (mutable ucr, _re_3_1) = try_as<&UnixConn>(cr)
    ok = _re_3_1
    if not ok {
        t.fatalf("got %T; want UnixConn", cr)
    }
    let oob = ([byte])::with_length(syscall::cmsg_space(4))
    err = ucw.conn.set_write_deadline(time::now().add(5 * time::SECOND))
    if err != nil {
        t.fatalf("Can't set unix connection timeout: %v", err)
    }
    (_, _, err) = ucw.write_msg_unix(nil, rights, nil)
    if err != nil {
        t.fatalf("UnixConn readMsg: %v", err)
    }
    err = ucr.conn.set_read_deadline(time::now().add(5 * time::SECOND))
    if err != nil {
        t.fatalf("Can't set unix connection timeout: %v", err)
    }
    let (_, oobn, _, _, _re_4_4) = ucr.read_msg_unix(nil, oob)
    err = _re_4_4
    if err != nil {
        t.fatalf("UnixConn readMsg: %v", err)
    }
    let (scms, _re_5_1) = syscall::parse_socket_control_message(oob[..<oobn])
    err = _re_5_1
    if err != nil {
        t.fatalf("ParseSocketControlMessage: %v", err)
    }
    if scms.length() != 1 {
        t.fatalf("got scms = %#v; expected 1 SocketControlMessage", scms)
    }
    let mutable scm = scms[0]
    let (got_f_ds, _re_6_1) = syscall::parse_unix_rights(&scm)
    err = _re_6_1
    if err != nil {
        t.fatalf("syscall.ParseUnixRights: %v", err)
    }
    if got_f_ds.length() != 1 {
        t.fatalf("got FDs %#v: wanted only 1 fd", got_f_ds)
    }
    defer function() {
        {
            let err = syscall::close(got_f_ds[0])
            if err != nil {
                t.fatalf("fail to close gotFDs: %v", err)
            }
        }
    }()
    let (flags, _re_7_1) = unix::fcntl(got_f_ds[0], syscall::F_GETFD, 0)
    err = _re_7_1
    if err != nil {
        t.fatalf("Can't get flags of fd:%#v, with err:%v", got_f_ds[0], err)
    }
    if flags & syscall::FD_CLOEXEC == 0 {
        t.fatalf("got flags %#x, want %#x (FD_CLOEXEC) set", flags, syscall::FD_CLOEXEC)
    }
}
