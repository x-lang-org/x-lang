// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/internal/routebsd/message_test.go
module routebsd

import syscall
import testing

export function test_fetch_rib_messages(mutable t: &testing::T) {
    for typ in [syscall::NET_RT_DUMP, syscall::NET_RT_IFLIST] {
        let (ms, mutable err) = fetch_rib_messages(typ, 0)
        if err != nil {
            t.common.error(typ, err)
            continue
        }
        let mutable ss: [string] = nil
        (ss, err) = (ms as Msgs).validate()
        if err != nil {
            t.common.error(typ, err)
            continue
        }
        for s in ss {
            t.common.log(typ, s)
        }
    }
}

export function test_parse_rib_with_fuzz(t: &testing::T) {
    for fuzz in [
        "0\x00\x05\x050000000000000000" + "00000000000000000000" + "00000000000000000000" + "00000000000000000000" + "0000000000000\x02000000" + "00000000",
        "\x02\x00\x05\f0000000000000000" + "0\x0200000000000000",
        "\x02\x00\x05\x100000000000000\x1200" + "0\x00\xff\x00",
        "\x02\x00\x05\f0000000000000000" + "0\x12000\x00\x02\x0000", "\x00\x00\x00\x01\x00", "00000"
    ] {
        parse_rib(fuzz as [byte])
    }
}
