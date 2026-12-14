// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/net/file_wasip1_test.go
module net

import syscall
import testing

export function test_wasip1_file_conn_net(mutable t: &testing::T) {
    let tests: [struct { filetype: syscall::Filetype, network: string, error: Error }] = [
        struct { filetype: syscall::Filetype, network: string, error: Error } { filetype: syscall::FILETYPE_SOCKET_STREAM, network: "tcp", error: nil },
        struct { filetype: syscall::Filetype, network: string, error: Error } { filetype: syscall::FILETYPE_SOCKET_DGRAM, network: "udp", error: nil },
        struct { filetype: syscall::Filetype, network: string, error: Error } { filetype: syscall::FILETYPE_BLOCK_DEVICE, network: "", error: syscall::ENOTSOCK },
        struct { filetype: syscall::Filetype, network: string, error: Error } { filetype: syscall::FILETYPE_CHARACTER_DEVICE, network: "", error: syscall::ENOTSOCK },
        struct { filetype: syscall::Filetype, network: string, error: Error } { filetype: syscall::FILETYPE_DIRECTORY, network: "", error: syscall::ENOTSOCK },
        struct { filetype: syscall::Filetype, network: string, error: Error } { filetype: syscall::FILETYPE_REGULAR_FILE, network: "", error: syscall::ENOTSOCK },
        struct { filetype: syscall::Filetype, network: string, error: Error } { filetype: syscall::FILETYPE_SYMBOLIC_LINK, network: "", error: syscall::ENOTSOCK },
        struct { filetype: syscall::Filetype, network: string, error: Error } { filetype: syscall::FILETYPE_UNKNOWN, network: "", error: syscall::ENOTSOCK }
    ]
    for test in tests {
        let (net, err) = file_conn_net(test.filetype)
        if net != test.network {
            t.common.errorf("fileConnNet: network mismatch: want=%q got=%q", test.network, net)
        }
        if err != test.error {
            t.common.errorf("fileConnNet: error mismatch: want=%v got=%v", test.error, err)
        }
    }
}

export function test_wasip1_file_listen_net(mutable t: &testing::T) {
    let tests: [struct { filetype: syscall::Filetype, network: string, error: Error }] = [
        struct { filetype: syscall::Filetype, network: string, error: Error } { filetype: syscall::FILETYPE_SOCKET_STREAM, network: "tcp", error: nil },
        struct { filetype: syscall::Filetype, network: string, error: Error } { filetype: syscall::FILETYPE_SOCKET_DGRAM, network: "", error: syscall::EOPNOTSUPP },
        struct { filetype: syscall::Filetype, network: string, error: Error } { filetype: syscall::FILETYPE_BLOCK_DEVICE, network: "", error: syscall::ENOTSOCK },
        struct { filetype: syscall::Filetype, network: string, error: Error } { filetype: syscall::FILETYPE_CHARACTER_DEVICE, network: "", error: syscall::ENOTSOCK },
        struct { filetype: syscall::Filetype, network: string, error: Error } { filetype: syscall::FILETYPE_DIRECTORY, network: "", error: syscall::ENOTSOCK },
        struct { filetype: syscall::Filetype, network: string, error: Error } { filetype: syscall::FILETYPE_REGULAR_FILE, network: "", error: syscall::ENOTSOCK },
        struct { filetype: syscall::Filetype, network: string, error: Error } { filetype: syscall::FILETYPE_SYMBOLIC_LINK, network: "", error: syscall::ENOTSOCK },
        struct { filetype: syscall::Filetype, network: string, error: Error } { filetype: syscall::FILETYPE_UNKNOWN, network: "", error: syscall::ENOTSOCK }
    ]
    for test in tests {
        let (net, err) = file_listen_net(test.filetype)
        if net != test.network {
            t.common.errorf("fileListenNet: network mismatch: want=%q got=%q", test.network, net)
        }
        if err != test.error {
            t.common.errorf("fileListenNet: error mismatch: want=%v got=%v", test.error, err)
        }
    }
}

export function test_wasip1_new_file_listener(mutable t: &testing::T) {
    {
        let (mutable l, ok) = try_as<&TCPListener>(new_file_listener(new_fd("tcp", -1)))
        if not ok {
            t.common.errorf("newFileListener: tcp listener type mismatch: %T", l)
        } else {
            test_is_tcp_addr(t, "Addr", l.addr())
        }
    }
}

export function test_wasip1_new_file_conn(mutable t: &testing::T) {
    {
        let (mutable c, ok) = try_as<&TCPConn>(new_file_conn(new_fd("tcp", -1)))
        if not ok {
            t.common.errorf("newFileConn: tcp conn type mismatch: %T", c)
        } else {
            test_is_tcp_addr(t, "LocalAddr", c.conn.local_addr())
            test_is_tcp_addr(t, "RemoteAddr", c.conn.remote_addr())
        }
    }
    {
        let (mutable c, ok) = try_as<&UDPConn>(new_file_conn(new_fd("udp", -1)))
        if not ok {
            t.common.errorf("newFileConn: udp conn type mismatch: %T", c)
        } else {
            test_is_udp_addr(t, "LocalAddr", c.conn.local_addr())
            test_is_udp_addr(t, "RemoteAddr", c.conn.remote_addr())
        }
    }
}

function test_is_tcp_addr(mutable t: &testing::T, method: string, addr: Addr) {
    {
        let (_, ok) = try_as<&TCPAddr>(addr)
        if not ok {
            t.common.errorf("%s: returned address is not a *TCPAddr: %T", method, addr)
        }
    }
}

function test_is_udp_addr(mutable t: &testing::T, method: string, addr: Addr) {
    {
        let (_, ok) = try_as<&UDPAddr>(addr)
        if not ok {
            t.common.errorf("%s: returned address is not a *UDPAddr: %T", method, addr)
        }
    }
}
