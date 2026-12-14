// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/dist/supported_test.go
module main

import internal.platform
import testing
import unsafe as _

//go:linkname test_supported cmd/dist.TestSupported
// test_supported tests that dist and the main tools agree on
// which build modes are supported for a given target. We do things
// this way because the dist tool needs to be buildable directly by
// the bootstrap compiler, and as such can't import internal packages.
export function test_supported(mutable t: &testing::T) {
    defer function(a: string, o: string) {
        goarch = a
        goos = o
    }(goarch, goos)
    let modes = ["pie", "c-archive", "c-shared", "shared", "plugin"]
    for a in okgoarch {
        goarch = a
        for o in okgoos {
            {
                let (_, ok) = cgo_enabled[o + "/" + a]
                if not ok {
                    continue
                }
            }
            goos = o
            for mode in modes {
                let mutable dt = Tester {}
                let dist = dt.supported_buildmode(mode)
                let std = platform::build_mode_supported("gc", mode, o, a)
                if dist != std {
                    t.errorf("discrepancy for %s-%s %s: dist says %t, standard library says %t", o, a, mode, dist, std)
                }
            }
        }
    }
}

//go:linkname test_fips140_supported cmd/dist.TestFIPS140Supported
// test_fips140_supported verifies that dist's copy of the FIPS 140-3 platform
// checks agrees with internal/platform.
export function test_fips140_supported(mutable t: &testing::T) {
    defer function(a: string, o: string) {
        goarch = a
        goos = o
    }(goarch, goos)
    for a in okgoarch {
        goarch = a
        for o in okgoos {
            goos = o
            let dist = fips140_supported(o, a)
            let std = platform::fips140_supported(o, a)
            if dist != std {
                t.errorf("discrepancy for %s-%s: dist says %t, internal/platform says %t", o, a, dist, std)
            }
        }
    }
}
