// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/dist/build_test.x
module main

import internal.platform
import testing
import unsafe as _

//x:linkname test_must_link_external cmd/dist.TestMustLinkExternal
// test_must_link_external verifies that the mustLinkExternal helper
// function matches internal/platform.MustLinkExternal.
export function test_must_link_external(mutable t: &testing::T) {
    for goos in okgoos {
        for goarch in okgoarch {
            for cgo_enabled in (([boolean]) { true, false }) {
                let got = must_link_external(goos, goarch, cgo_enabled)
                let want = platform::must_link_external(goos, goarch, cgo_enabled)
                if got != want {
                    t.errorf("mustLinkExternal(%q, %q, %v) = %v; want %v", goos, goarch, cgo_enabled, got, want)
                }
            }
        }
    }
}

//x:linkname test_required_bootstrap_version cmd/dist.TestRequiredBootstrapVersion
export function test_required_bootstrap_version(mutable t: &testing::T) {
    let test_cases: {string: string} = { "1.22": "1.20", "1.23": "1.20", "1.24": "1.22", "1.25": "1.22", "1.26": "1.24", "1.27": "1.24" }
    for (v, want) in test_cases {
        {
            let got = required_bootstrap_version(v)
            if got != want {
                t.errorf("requiredBootstrapVersion(%v): got %v, want %v", v, got, want)
            }
        }
    }
}
