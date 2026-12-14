// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/rawconn_windows_test.go
module net

import errors
import syscall
import unsafe

function read_raw_conn(c: syscall::RawConn, mutable b: [byte]) -> (integer, Error) {
    let mutable operr: Error = nil
    let mutable n: integer = 0
    let err = c.read(function(s: uintptr) -> boolean {
        let mutable read: uint32 = 0
        let mutable flags: uint32 = 0
        let mutable buf = syscall::WSABuf {}
        buf.buf = &b[0]
        buf.len = b.length() as uint32
        operr = syscall::wsa_recv(s as syscall::Handle, &buf, 1, &read, &flags, nil, nil)
        n = read as integer
        return true
    })
    if err != nil {
        return (n, err)
    }
    return (n, operr)
}

function write_raw_conn(c: syscall::RawConn, mutable b: [byte]) -> Error {
    let mutable operr: Error = nil
    let err = c.write(function(s: uintptr) -> boolean {
        let mutable written: uint32 = 0
        let mutable buf = syscall::WSABuf {}
        buf.buf = &b[0]
        buf.len = b.length() as uint32
        operr = syscall::wsa_send(s as syscall::Handle, &buf, 1, &written, 0, nil, nil)
        return true
    })
    if err != nil {
        return err
    }
    return operr
}

function control_raw_conn(c: syscall::RawConn, addr: Addr) -> Error {
    let mutable operr: Error = nil
    let fn = function(s: uintptr) {
        let mutable v: int32 = 0
        let mutable l: int32 = 0
        l = unsafe::sizeof(v) as int32
        operr = syscall::getsockopt(s as syscall::Handle, syscall::SOL_SOCKET, syscall::SO_REUSEADDR, (&v) as unsafe::Pointer as &byte, &l)
        if operr != nil {
            return
        }
        when addr is {
            &TCPAddr as addr => {
                if addr.ip.to16() != nil and addr.ip.to4() == nil {
                    operr = syscall::setsockopt_int(s as syscall::Handle, syscall::IPPROTO_IPV6, syscall::IPV6_UNICAST_HOPS, 1)
                } else if addr.ip.to16() == nil and addr.ip.to4() != nil {
                    operr = syscall::setsockopt_int(s as syscall::Handle, syscall::IPPROTO_IP, syscall::IP_TTL, 1)
                }
            }
        }
    }
    {
        let err = c.control(fn)
        if err != nil {
            return err
        }
    }
    return operr
}

function control_on_conn_setup(network: string, address: string, c: syscall::RawConn) -> Error {
    let mutable operr: Error = nil
    let mutable fn: (uintptr) -> unit = nil
    when network is {
        "tcp" | "udp" | "ip" => {
            return errors::new("ambiguous network: " + network)
        }
        "unix" | "unixpacket" | "unixgram" => {
            fn = function(s: uintptr) {
                const SO_ERROR = 0x1007
                (_, operr) = syscall::getsockopt_int(s as syscall::Handle, syscall::SOL_SOCKET, SO_ERROR)
            }
        }
        _ => {
            when network[network.length() - 1] is {
                '4' => {
                    fn = function(s: uintptr) {
                        operr = syscall::setsockopt_int(s as syscall::Handle, syscall::IPPROTO_IP, syscall::IP_TTL, 1)
                    }
                }
                '6' => {
                    fn = function(s: uintptr) {
                        operr = syscall::setsockopt_int(s as syscall::Handle, syscall::IPPROTO_IPV6, syscall::IPV6_UNICAST_HOPS, 1)
                    }
                }
                _ => {
                    return errors::new("unknown network: " + network)
                }
            }
        }
    }
    {
        let err = c.control(fn)
        if err != nil {
            return err
        }
    }
    return operr
}
