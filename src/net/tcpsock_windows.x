// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/tcpsock_windows.go
module net

import internal.syscall.windows
import syscall

// TCPConn.set_keep_alive_config configures keep-alive messages sent by the operating system.
export function (mutable c: &TCPConn).set_keep_alive_config(config: KeepAliveConfig) -> Error {
    if not c.conn.ok() {
        return syscall::EINVAL
    }
    {
        let err = set_keep_alive(c.conn.fd, config.enable)
        if err != nil {
            return &OpError { op: "set", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
        }
    }
    if windows::support_tcp_keep_alive_idle() and windows::support_tcp_keep_alive_interval() {
        {
            let err = set_keep_alive_idle(c.conn.fd, config.idle)
            if err != nil {
                return &OpError { op: "set", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
            }
        }
        {
            let err = set_keep_alive_interval(c.conn.fd, config.interval)
            if err != nil {
                return &OpError { op: "set", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
            }
        }
    } else {
        {
            let err = set_keep_alive_idle_and_interval(c.conn.fd, config.idle, config.interval)
            if err != nil {
                return &OpError { op: "set", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
            }
        }
    }
    {
        let err = set_keep_alive_count(c.conn.fd, config.count)
        if err != nil {
            return &OpError { op: "set", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
        }
    }
    return nil
}
