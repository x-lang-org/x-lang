// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux

// Translated from go1.27.5 src/syscall/creds_test.go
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
            t.common.fatalf("Socketpair: %v", err)
        }
        err = syscall::setsockopt_int(fds[0], syscall::SOL_SOCKET, syscall::SO_PASSCRED, 1)
        if err != nil {
            syscall::close(fds[0])
            syscall::close(fds[1])
            t.common.fatalf("SetsockoptInt: %v", err)
        }
        let mutable srv_file = os::new_file(fds[0] as uintptr, "server")
        let mutable cli_file = os::new_file(fds[1] as uintptr, "client")
        defer srv_file.close()
        defer cli_file.close()
        let mutable srv: net::Conn = nil
        (srv, err) = net::file_conn(srv_file)
        if err != nil {
            t.common.errorf("FileConn: %v", err)
            return
        }
        defer srv.close()
        let mutable cli: net::Conn = nil
        (cli, err) = net::file_conn(cli_file)
        if err != nil {
            t.common.errorf("FileConn: %v", err)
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
                    t.common.fatalf("WriteMsgUnix failed with %v, want EPERM or EINVAL", err)
                }
            }
        }
        ucred.pid = os::getpid() as int32
        ucred.uid = os::getuid() as uint32
        ucred.gid = os::getgid() as uint32
        let oob = syscall::unix_credentials(&ucred)
        let mutable n: integer = 0
        let mutable oobn: integer = 0
        (n, oobn, err) = (assert_as<&net::UnixConn>(cli)).write_msg_unix(nil, oob, nil)
        if err != nil {
            t.common.fatalf("WriteMsgUnix: %v", err)
        }
        if n != 0 {
            t.common.fatalf("WriteMsgUnix n = %d, want 0", n)
        }
        if oobn != oob.length() {
            t.common.fatalf("WriteMsgUnix oobn = %d, want %d", oobn, oob.length())
        }
        let mutable oob2 = ([byte])::with_length(10 * oob.length())
        let mutable oobn2: integer = 0
        let mutable flags: integer = 0
        (n, oobn2, flags, _, err) = (assert_as<&net::UnixConn>(srv)).read_msg_unix(nil, oob2)
        if err != nil {
            t.common.fatalf("ReadMsgUnix: %v", err)
        }
        if flags != syscall::MSG_CMSG_CLOEXEC {
            t.common.fatalf("ReadMsgUnix flags = %#x, want %#x (MSG_CMSG_CLOEXEC)", flags, syscall::MSG_CMSG_CLOEXEC)
        }
        if n != tt.data_len {
            t.common.fatalf("ReadMsgUnix n = %d, want %d", n, tt.data_len)
        }
        if oobn2 != oobn {
            t.common.fatalf("ReadMsgUnix oobn = %d, want %d", oobn2, oobn)
        }
        oob2 = oob2[..<oobn2]
        if not bytes::equal(oob, oob2) {
            t.common.fatal("ReadMsgUnix oob bytes don't match")
        }
        let mutable scm: [syscall::SocketControlMessage] = nil
        (scm, err) = syscall::parse_socket_control_message(oob2)
        if err != nil {
            t.common.fatalf("ParseSocketControlMessage: %v", err)
        }
        let mutable new_ucred: &syscall::Ucred = nil
        (new_ucred, err) = syscall::parse_unix_credentials(&scm[0])
        if err != nil {
            t.common.fatalf("ParseUnixCredentials: %v", err)
        }
        if *new_ucred != ucred {
            t.common.fatalf("ParseUnixCredentials = %+v, want %+v", new_ucred, ucred)
        }
    }
}
