// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux

// X 0.0.1 — src/syscall/creds_test.x
module syscall_test

import bytes
import net
import os
import syscall
import testing

// test_scm_credentials tests the sending and receiving of credentials
// (PID, UID, GID) in an ancillary message between two UNIX
// sockets. The SO_PASSCRED socket option is enabled on the sending
// socket for this to work.
export function test_scm_credentials(mutable t: &testing::T) {
    let socket_type_tests: [struct { socket_type: integer, data_len: integer }] = [struct { socket_type: integer, data_len: integer } { socket_type: syscall::SOCK_STREAM, data_len: 1 }, struct { socket_type: integer, data_len: integer } { socket_type: syscall::SOCK_DGRAM, data_len: 0 }]
    for tt in socket_type_tests {
        let (fds, mutable err) = syscall::socketpair(syscall::AF_LOCAL, tt.socket_type, 0)
        if err != nil {
            t.fatalf("Socketpair: %v", err)
        }
        err = syscall::setsockopt_int(fds[0], syscall::SOL_SOCKET, syscall::SO_PASSCRED, 1)
        if err != nil {
            syscall::close(fds[0])
            syscall::close(fds[1])
            t.fatalf("SetsockoptInt: %v", err)
        }
        let mutable srv_file = os::new_file(fds[0] as uintptr, "server")
        let mutable cli_file = os::new_file(fds[1] as uintptr, "client")
        defer srv_file.close()
        defer cli_file.close()
        let (srv, _re_0_1) = net::file_conn(srv_file)
        err = _re_0_1
        if err != nil {
            t.errorf("FileConn: %v", err)
            return
        }
        defer srv.close()
        let (cli, _re_1_1) = net::file_conn(cli_file)
        err = _re_1_1
        if err != nil {
            t.errorf("FileConn: %v", err)
            return
        }
        defer cli.close()
        let mutable ucred = syscall::Ucred {}
        if os::getuid() != 0 {
            ucred.pid = os::getpid() as int32
            ucred.uid = 0
            ucred.gid = 0
            let oob = syscall::unix_credentials(&ucred)
            let (_, _, mutable err) = (assert_as<&net::UnixConn>(cli)).write_msg_unix(nil, oob, nil)
            {
                let (op, ok) = try_as<&net::OpError>(err)
                if ok {
                    err = op.err
                }
            }
            {
                let (sys, ok) = try_as<&os::SyscallError>(err)
                if ok {
                    err = sys.err
                }
            }
            when err is {
                syscall::EPERM | syscall::EINVAL => {
                }
                _ => {
                    t.fatalf("WriteMsgUnix failed with %v, want EPERM or EINVAL", err)
                }
            }
        }
        ucred.pid = os::getpid() as int32
        ucred.uid = os::getuid() as uint32
        ucred.gid = os::getgid() as uint32
        let oob = syscall::unix_credentials(&ucred)
        let (mutable n, oobn, _re_2_2) = (assert_as<&net::UnixConn>(cli)).write_msg_unix(nil, oob, nil)
        err = _re_2_2
        if err != nil {
            t.fatalf("WriteMsgUnix: %v", err)
        }
        if n != 0 {
            t.fatalf("WriteMsgUnix n = %d, want 0", n)
        }
        if oobn != oob.length() {
            t.fatalf("WriteMsgUnix oobn = %d, want %d", oobn, oob.length())
        }
        let mutable oob2 = ([byte])::with_length(10 * oob.length())
        let (_re_3_0, oobn2, flags, _, _re_4_4) = (assert_as<&net::UnixConn>(srv)).read_msg_unix(nil, oob2)
        n = _re_3_0
        err = _re_4_4
        if err != nil {
            t.fatalf("ReadMsgUnix: %v", err)
        }
        if flags != syscall::MSG_CMSG_CLOEXEC {
            t.fatalf("ReadMsgUnix flags = %#x, want %#x (MSG_CMSG_CLOEXEC)", flags, syscall::MSG_CMSG_CLOEXEC)
        }
        if n != tt.data_len {
            t.fatalf("ReadMsgUnix n = %d, want %d", n, tt.data_len)
        }
        if oobn2 != oobn {
            t.fatalf("ReadMsgUnix oobn = %d, want %d", oobn2, oobn)
        }
        oob2 = oob2[..<oobn2]
        if not bytes::equal(oob, oob2) {
            t.fatal("ReadMsgUnix oob bytes don't match")
        }
        let (mutable scm, _re_5_1) = syscall::parse_socket_control_message(oob2)
        err = _re_5_1
        if err != nil {
            t.fatalf("ParseSocketControlMessage: %v", err)
        }
        let (new_ucred, _re_6_1) = syscall::parse_unix_credentials(&scm[0])
        err = _re_6_1
        if err != nil {
            t.fatalf("ParseUnixCredentials: %v", err)
        }
        if *new_ucred != ucred {
            t.fatalf("ParseUnixCredentials = %+v, want %+v", new_ucred, ucred)
        }
    }
}
