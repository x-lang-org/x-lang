// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows && !plan9

// Translated from go1.27.5 src/log/syslog/syslog_unix.go
module syslog

import errors
import net

function unix_syslog() -> (ServerConn, Error) {
    let log_types = ["unixgram", "unix"]
    let log_paths = ["/dev/log", "/var/run/syslog", "/var/run/log"]
    for network in log_types {
        for path in log_paths {
            let (conn, err) = net::dial(network, path)
            if err == nil {
                return (&NetConn { conn: conn, local: true }, nil)
            }
        }
    }
    return (nil, errors::new("Unix syslog delivery error"))
}
