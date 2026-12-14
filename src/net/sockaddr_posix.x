// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || js || wasip1 || windows

// Translated from go1.27.5 src/net/sockaddr_posix.go
module net

import syscall

// A sockaddr represents a TCP, UDP, IP or Unix network endpoint
// address that can be converted into a syscall.Sockaddr.
interface Sockaddr extends Addr {
    private function family() -> integer
    private function is_wildcard() -> boolean
    private function sockaddr(family: integer) -> (syscall::Sockaddr, Error)
    private function to_local(net: string) -> Sockaddr
}

function (fd: &NetFD).addr_func() -> (syscall::Sockaddr) -> Addr {
    when fd.family is {
        syscall::AF_INET | syscall::AF_INET6 => {
            when fd.sotype is {
                syscall::SOCK_STREAM => {
                    return sockaddr_to_tcp
                }
                syscall::SOCK_DGRAM => {
                    return sockaddr_to_udp
                }
                syscall::SOCK_RAW => {
                    return sockaddr_to_ip
                }
            }
        }
        syscall::AF_UNIX => {
            when fd.sotype is {
                syscall::SOCK_STREAM => {
                    return sockaddr_to_unix
                }
                syscall::SOCK_DGRAM => {
                    return sockaddr_to_unixgram
                }
                syscall::SOCK_SEQPACKET => {
                    return sockaddr_to_unixpacket
                }
            }
        }
    }
    return function(_: syscall::Sockaddr) -> Addr {
        return nil
    }
}
