// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/routebsd/message_darwin_test.go
module routebsd

import syscall
import testing

export function test_fetch_rib_messages_on_darwin(mutable t: &testing::T) {
    for typ in [syscall::NET_RT_FLAGS, syscall::NET_RT_DUMP2, syscall::NET_RT_IFLIST2] {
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
            t.common.log(s)
        }
    }
}
