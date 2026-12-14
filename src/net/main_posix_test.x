// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !plan9

// Translated from go1.27.5 src/net/main_posix_test.go
module net

import net.internal.socktest
import strings
import syscall

function enable_socket_connect() {
    sw.set(socktest::FILTER_CONNECT, nil)
}

function disable_socket_connect(network: string) {
    let (net, _, _) = strings::cut(network, ":")
    sw.set(socktest::FILTER_CONNECT, function(so: &socktest::Status) -> (socktest::AfterFilter, Error) {
        when net is {
            "tcp4" => {
                if so.cookie.family() == syscall::AF_INET and so.cookie.type() == syscall::SOCK_STREAM {
                    return (nil, syscall::EHOSTUNREACH)
                }
            }
            "udp4" => {
                if so.cookie.family() == syscall::AF_INET and so.cookie.type() == syscall::SOCK_DGRAM {
                    return (nil, syscall::EHOSTUNREACH)
                }
            }
            "ip4" => {
                if so.cookie.family() == syscall::AF_INET and so.cookie.type() == syscall::SOCK_RAW {
                    return (nil, syscall::EHOSTUNREACH)
                }
            }
            "tcp6" => {
                if so.cookie.family() == syscall::AF_INET6 and so.cookie.type() == syscall::SOCK_STREAM {
                    return (nil, syscall::EHOSTUNREACH)
                }
            }
            "udp6" => {
                if so.cookie.family() == syscall::AF_INET6 and so.cookie.type() == syscall::SOCK_DGRAM {
                    return (nil, syscall::EHOSTUNREACH)
                }
            }
            "ip6" => {
                if so.cookie.family() == syscall::AF_INET6 and so.cookie.type() == syscall::SOCK_RAW {
                    return (nil, syscall::EHOSTUNREACH)
                }
            }
        }
        return (nil, nil)
    })
}
