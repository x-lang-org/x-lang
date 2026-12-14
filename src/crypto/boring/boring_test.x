// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto

// Translated from go1.27.5 src/crypto/boring/boring_test.go
module boring_test

import crypto.boring
import runtime
import testing

export function test_enabled(mutable t: &testing::T) {
    let supported_platform = runtime::GOOS == "linux" and (runtime::GOARCH == "amd64" or runtime::GOARCH == "arm64")
    if supported_platform and not boring::enabled() {
        t.common.error("Enabled returned false on a supported platform")
    } else if not supported_platform and boring::enabled() {
        t.common.error("Enabled returned true on an unsupported platform")
    }
}
