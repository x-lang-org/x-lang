// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/testtls/tls.go
module cgotlstest

import "C" as c
import runtime
import testing

function test_tls(mutable t: &testing::T) {
    {
        let skip = c::check_tls()
        if skip != nil {
            t.common.skipf("%s", c::go_string(skip))
        }
    }
    runtime::lock_os_thread()
    defer runtime::unlock_os_thread()
    {
        let val = c::get_tls()
        if val != 0 {
            t.common.fatalf("at start, C.getTLS() = %#x, want 0", val)
        }
    }
    const KEY_VAL = 0x1234
    c::set_tls(KEY_VAL)
    {
        let val = c::get_tls()
        if val != KEY_VAL {
            t.common.fatalf("at end, C.getTLS() = %#x, want %#x", val, KEY_VAL)
        }
    }
}
