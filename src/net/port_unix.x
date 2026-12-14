// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || js || wasip1
// Read system port mappings from /etc/services

// Translated from go1.27.5 src/net/port_unix.go
module net

import internal.bytealg
import sync

let mutable once_read_services = sync::Once {}

function read_services() {
    let (mutable file, err) = open("/etc/services")
    if err != nil {
        return
    }
    defer file.close()
    {
        let (mutable line, mutable ok) = file.read_line()
        while ok {
            {
                let i = bytealg::index_byte_string(line, '#')
                if i >= 0 {
                    line = line[..<i]
                }
            }
            let f = get_fields(line)
            if f.length() < 2 {
                (line, ok) = file.read_line()
                continue
            }
            let portnet = f[1]
            let (port, j, ok) = dtoi(portnet)
            if not ok or port <= 0 or j >= portnet.length() or portnet[j] != '/' {
                (line, ok) = file.read_line()
                continue
            }
            let netw = portnet[j + 1..]
            let (mutable m, ok1) = services[netw]
            if not ok1 {
                m = ({string: integer})::new()
                services[netw] = m
            }
            {
                let mutable i = 0
                while i < f.length() {
                    if i != 1 {
                        m[f[i]] = port
                    }
                    i += 1
                }
            }
            (line, ok) = file.read_line()
        }
    }
}

// go_lookup_port is the native Go implementation of LookupPort.
function go_lookup_port(network: string, service: string) -> (integer, Error) {
    once_read_services.do(read_services)
    return lookup_port_map(network, service)
}
