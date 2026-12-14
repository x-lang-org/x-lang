// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/netip/inlining_test.go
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
        t.common.fatalf("go build: %v, %s", err, out)
    }
    let mutable got = ({string: boolean})::new()
    regexp::must_compile(" can inline (\\S+)").replace_all_func(out, function(match: [byte]) -> [byte] {
        got[strings::trim_prefix(match as string, " can inline ")] = true
        return nil
    })
    let mutable want_inlinable = [
        "(*uint128).halves", "Addr.BitLen", "Addr.hasZone", "Addr.Is4", "Addr.Is4In6", "Addr.Is6",
        "Addr.IsInterfaceLocalMulticast", "Addr.IsValid", "Addr.IsUnspecified", "Addr.Less",
        "Addr.Unmap", "Addr.Zone", "Addr.v4", "Addr.v6", "Addr.v6u16", "Addr.withoutZone",
        "AddrPortFrom", "AddrPort.Addr", "AddrPort.Port", "AddrPort.IsValid", "Prefix.IsSingleIP",
        "Prefix.Masked", "Prefix.IsValid", "PrefixFrom", "Prefix.Addr", "Prefix.Bits", "AddrFrom4",
        "IPv6LinkLocalAllNodes", "IPv6Unspecified", "MustParseAddr", "MustParseAddrPort",
        "MustParsePrefix", "appendDecimal", "appendHex", "uint128.addOne", "uint128.and",
        "uint128.bitsClearedFrom", "uint128.bitsSetFrom", "uint128.isZero", "uint128.not",
        "uint128.or", "uint128.subOne", "uint128.xor"
    ]
    when runtime::GOARCH is {
        "amd64" | "arm64" => {
            want_inlinable = want_inlinable.appending_all(["Addr.AsSlice", "Addr.Next", "Addr.Prev"])
        }
    }
    for want in want_inlinable {
        if not got[want] {
            t.common.errorf("%q is no longer inlinable", want)
            continue
        }
        got.remove(want)
    }
    for sym in got.keys() {
        if strings::contains(sym, ".func") {
            continue
        }
        t.common.logf("not in expected set, but also inlinable: %q", sym)
    }
}
