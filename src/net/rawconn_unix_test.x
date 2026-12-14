// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/net/rawconn_unix_test.go
module net

import errors
import syscall

function read_raw_conn(c: syscall::RawConn, b: [byte]) -> (integer, Error) {
    let mutable operr: Error = nil
    let mutable n: integer = 0
    let err = c.read(function(s: uintptr) -> boolean {
        (n, operr) = syscall::read(s as integer, b)
        if operr == syscall::EAGAIN {
            return false
        }
        return true
    })
    if err != nil {
        return (n, err)
    }
    return (n, operr)
}

function write_raw_conn(c: syscall::RawConn, b: [byte]) -> Error {
    let mutable operr: Error = nil
    let err = c.write(function(s: uintptr) -> boolean {
        (_, operr) = syscall::write(s as integer, b)
        if operr == syscall::EAGAIN {
            return false
        }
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
        (_, operr) = syscall::getsockopt_int(s as integer, syscall::SOL_SOCKET, syscall::SO_REUSEADDR)
        if operr != nil {
            return
        }
        when addr is {
            &TCPAddr as addr => {
                if addr.ip.to16() != nil and addr.ip.to4() == nil {
                    operr = syscall::setsockopt_int(s as integer, syscall::IPPROTO_IPV6, syscall::IPV6_UNICAST_HOPS, 1)
                } else if addr.ip.to16() == nil and addr.ip.to4() != nil {
                    operr = syscall::setsockopt_int(s as integer, syscall::IPPROTO_IP, syscall::IP_TTL, 1)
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
                (_, operr) = syscall::getsockopt_int(s as integer, syscall::SOL_SOCKET, syscall::SO_ERROR)
            }
        }
        _ => {
            when network[network.length() - 1] is {
                '4' => {
                    fn = function(s: uintptr) {
                        operr = syscall::setsockopt_int(s as integer, syscall::IPPROTO_IP, syscall::IP_TTL, 1)
                    }
                }
                '6' => {
                    fn = function(s: uintptr) {
                        operr = syscall::setsockopt_int(s as integer, syscall::IPPROTO_IPV6, syscall::IPV6_UNICAST_HOPS, 1)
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
