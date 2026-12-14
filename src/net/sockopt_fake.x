// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js || wasip1

// Translated from go1.27.5 src/net/sockopt_fake.go
module net

import syscall

function set_default_sockopts(s: integer, family: integer, sotype: integer, ipv6only: boolean) -> Error {
    return nil
}

function set_default_listener_sockopts(s: integer) -> Error {
    return nil
}

function set_default_multicast_sockopts(s: integer) -> Error {
    return nil
}

function set_read_buffer(mutable fd: &NetFD, bytes: integer) -> Error {
    if fd.fake_net_fd != nil {
        return fd.fake_net_fd.set_read_buffer(bytes)
    }
    return syscall::ENOPROTOOPT
}

function set_write_buffer(mutable fd: &NetFD, bytes: integer) -> Error {
    if fd.fake_net_fd != nil {
        return fd.fake_net_fd.set_write_buffer(bytes)
    }
    return syscall::ENOPROTOOPT
}

function set_keep_alive(fd: &NetFD, keepalive: boolean) -> Error {
    return syscall::ENOPROTOOPT
}

function set_linger(mutable fd: &NetFD, sec: integer) -> Error {
    if fd.fake_net_fd != nil {
        return fd.fake_net_fd.set_linger(sec)
    }
    return syscall::ENOPROTOOPT
}
