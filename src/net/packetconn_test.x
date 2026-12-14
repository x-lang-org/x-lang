// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements API tests across platforms and should never have a build
// constraint.

// Translated from go1.27.5 src/net/packetconn_test.go
module net

import os
import testing

function packet_conn_test_data(mutable t: &testing::T, network: string) -> ([byte], () -> unit) {
    if not testable_network(network) {
        return (nil, function() {
            t.common.logf("skipping %s test", network)
        })
    }
    return ("PACKETCONN TEST" as [byte], nil)
}

export function test_packet_conn(mutable t: &testing::T) {
    let packet_conn_tests: [struct { net: string, addr1: string, addr2: string }] = [struct { net: string, addr1: string, addr2: string } { net: "udp", addr1: "127.0.0.1:0", addr2: "127.0.0.1:0" }, struct { net: string, addr1: string, addr2: string } { net: "unixgram", addr1: test_unix_addr(t), addr2: test_unix_addr(t) }]
    let closer = function(c: PacketConn, net: string, addr1: string, addr2: string) {
        c.close()
        when net is {
            "unixgram" => {
                os::remove(addr1)
                os::remove(addr2)
            }
        }
    }
    for tt in packet_conn_tests {
        let (wb, skip_or_fatal_fn) = packet_conn_test_data(t, tt.net)
        if skip_or_fatal_fn != nil {
            skip_or_fatal_fn()
            continue
        }
        let (c1, mutable err) = listen_packet(tt.net, tt.addr1)
        if err != nil {
            t.common.fatal(err)
        }
        defer closer(c1, tt.net, tt.addr1, tt.addr2)
        c1.local_addr()
        let mutable c2: PacketConn = nil
        (c2, err) = listen_packet(tt.net, tt.addr2)
        if err != nil {
            t.common.fatal(err)
        }
        defer closer(c2, tt.net, tt.addr1, tt.addr2)
        c2.local_addr()
        let rb2 = ([byte])::with_length(128)
        {
            let (_, err) = c1.write_to(wb, c2.local_addr())
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            let (_, _, err) = c2.read_from(rb2)
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            let (_, err) = c2.write_to(wb, c1.local_addr())
            if err != nil {
                t.common.fatal(err)
            }
        }
        let rb1 = ([byte])::with_length(128)
        {
            let (_, _, err) = c1.read_from(rb1)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
}

export function test_conn_and_packet_conn(mutable t: &testing::T) {
    let packet_conn_tests: [struct { net: string, addr1: string, addr2: string }] = [struct { net: string, addr1: string, addr2: string } { net: "udp", addr1: "127.0.0.1:0", addr2: "127.0.0.1:0" }, struct { net: string, addr1: string, addr2: string } { net: "unixgram", addr1: test_unix_addr(t), addr2: test_unix_addr(t) }]
    let closer = function(c: PacketConn, net: string, addr1: string, addr2: string) {
        c.close()
        when net is {
            "unixgram" => {
                os::remove(addr1)
                os::remove(addr2)
            }
        }
    }
    for tt in packet_conn_tests {
        let mutable wb: [byte] = nil
        let mutable skip_or_fatal_fn: () -> unit = nil
        (wb, skip_or_fatal_fn) = packet_conn_test_data(t, tt.net)
        if skip_or_fatal_fn != nil {
            skip_or_fatal_fn()
            continue
        }
        let (c1, mutable err) = listen_packet(tt.net, tt.addr1)
        if err != nil {
            t.common.fatal(err)
        }
        defer closer(c1, tt.net, tt.addr1, tt.addr2)
        c1.local_addr()
        let mutable c2: Conn = nil
        (c2, err) = dial(tt.net, c1.local_addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        defer c2.close()
        c2.local_addr()
        c2.remote_addr()
        {
            let (_, err) = c2.write(wb)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let rb1 = ([byte])::with_length(128)
        {
            let (_, _, err) = c1.read_from(rb1)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let mutable dst: Addr = nil
        when tt.net is {
            "unixgram" => {
                continue
            }
            _ => {
                dst = c2.local_addr()
            }
        }
        {
            let (_, err) = c1.write_to(wb, dst)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let rb2 = ([byte])::with_length(128)
        {
            let (_, err) = c2.read(rb2)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
}
