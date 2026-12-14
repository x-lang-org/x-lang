// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !plan9

// Translated from go1.27.5 src/net/internal/socktest/switch_posix.go
module socktest

import fmt
import syscall

function family_string(family: integer) -> string {
    when family is {
        syscall::AF_INET => {
            return "inet4"
        }
        syscall::AF_INET6 => {
            return "inet6"
        }
        syscall::AF_UNIX => {
            return "local"
        }
        _ => {
            return fmt::sprintf("%d", family)
        }
    }
}

function type_string(sotype: integer) -> string {
    let mutable s: string = ""
    when sotype & 0xff is {
        syscall::SOCK_STREAM => {
            s = "stream"
        }
        syscall::SOCK_DGRAM => {
            s = "datagram"
        }
        syscall::SOCK_RAW => {
            s = "raw"
        }
        syscall::SOCK_SEQPACKET => {
            s = "seqpacket"
        }
        _ => {
            s = fmt::sprintf("%d", sotype & 0xff)
        }
    }
    {
        let flags = (sotype as uint) & ~(0xff as uint)
        if flags != 0 {
            s += fmt::sprintf("|%#x", flags)
        }
    }
    return s
}

function protocol_string(proto: integer) -> string {
    when proto is {
        0 => {
            return "default"
        }
        syscall::IPPROTO_TCP => {
            return "tcp"
        }
        syscall::IPPROTO_UDP => {
            return "udp"
        }
        _ => {
            return fmt::sprintf("%d", proto)
        }
    }
}
