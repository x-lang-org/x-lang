// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/zoneinfo_android_test.go
module time_test

import testing
import time as .
import unsafe as _

//go:linkname test_android_tzdata time.TestAndroidTzdata
export function test_android_tzdata(mutable t: &testing::T) {
    let undo = force_android_tzdata_for_test()
    defer undo()
    {
        let (_, err) = load_location("America/Los_Angeles")
        if err != nil {
            t.error(err)
        }
    }
}
