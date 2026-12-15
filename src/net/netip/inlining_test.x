// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/net/netip/inlining_test.x
module netip

import internal.testenv
import os.exec
import regexp
import runtime
import strings
import testing

export function test_inlining(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let (out, err) = exec::command(testenv::go_tool_path(t), "build", "--gcflags=-m", "net/netip").combined_output()
    if err != nil {
        t.fatalf("go build: %v, %s", err, out)
    }
    let mutable got = ({string: boolean})::new()
    regexp::must_compile(" can inline (\\S+)").replace_all_func(out, function(match: [byte]) -> [byte] {
        got[strings::trim_prefix(match as string, " can inline ")] = true
        return nil
    })
    let mutable want_inlinable = [
        "(*Uint128_inner).halves", "Addr.bit_len", "Addr.has_zone", "Addr.is4", "Addr.is4_in6", "Addr.is6",
        "Addr.is_interface_local_multicast", "Addr.is_valid", "Addr.is_unspecified", "Addr.less",
        "Addr.unmap", "Addr.zone", "Addr.v4", "Addr.v6", "Addr.v6u16", "Addr.without_zone",
        "addr_port_from", "AddrPort.addr", "AddrPort.port", "AddrPort.is_valid", "Prefix.is_single_ip",
        "Prefix.masked", "Prefix.is_valid", "prefix_from", "Prefix.addr", "Prefix.bits", "addr_from4",
        "i_pv6_link_local_all_nodes", "i_pv6_unspecified", "must_parse_addr", "must_parse_addr_port",
        "must_parse_prefix", "append_decimal", "append_hex", "Uint128_inner.add_one", "Uint128_inner.and",
        "Uint128_inner.bits_cleared_from", "Uint128_inner.bits_set_from", "Uint128_inner.is_zero", "Uint128_inner.not",
        "Uint128_inner.or", "Uint128_inner.sub_one", "Uint128_inner.xor"
    ]
    when runtime::GOARCH is {
        "amd64" | "arm64" => {
            want_inlinable = want_inlinable.appending_all(["Addr.as_slice", "Addr.next", "Addr.prev"])
        }
    }
    for want in want_inlinable {
        if not got[want] {
            t.errorf("%q is no longer inlinable", want)
            continue
        }
        got.remove(want)
    }
    for sym in got.keys() {
        if strings::contains(sym, ".func") {
            continue
        }
        t.logf("not in expected set, but also inlinable: %q", sym)
    }
}
