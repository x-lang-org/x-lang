// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/fips140/fips140_test.go
module fips140

import internal.godebug
import internal.testenv
import testing

export function test_immutable_godebug(mutable t: &testing::T) {
    let fips140_enabled = enabled()
    let mutable fips140_setting = godebug::new("fips140")
    let fips140_setting_value = fips140_setting.value()
    let tests = ["fips140=off", "fips140=on", "fips140=", ""]
    for godebug_value in tests {
        t.run(godebug_value, function(mutable t: &testing::T) {
            testenv::set_godebug(t, godebug_value)
            if enabled() != fips140_enabled {
                t.common.errorf("Enabled() changed after setting GODEBUG=%s", godebug_value)
            }
            if fips140_setting.value() != fips140_setting_value {
                t.common.errorf("fips140Setting.Value() changed after setting GODEBUG=%s", godebug_value)
            }
        })
    }
}
