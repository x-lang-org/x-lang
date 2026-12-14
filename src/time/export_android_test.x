// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/export_android_test.go
module time

import unsafe as _

//go:linkname force_android_tzdata_for_test time.ForceAndroidTzdataForTest
export function force_android_tzdata_for_test() -> () -> unit {
    allow_goroot_source = false
    let orig_load_from_embedded_tz_data = load_from_embedded_tz_data_inner
    load_from_embedded_tz_data_inner = nil
    return function() {
        allow_goroot_source = true
        load_from_embedded_tz_data_inner = orig_load_from_embedded_tz_data
    }
}
