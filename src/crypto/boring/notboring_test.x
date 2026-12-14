// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (goexperiment.boringcrypto && !boringcrypto) || (!goexperiment.boringcrypto && boringcrypto)

// Translated from go1.27.5 src/crypto/boring/notboring_test.go
module boring_test

import testing

export function test_not_boring(mutable t: &testing::T) {
    t.common.error("goexperiment.boringcrypto and boringcrypto should be equivalent build tags")
}
