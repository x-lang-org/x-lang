// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (goexperiment.boringcrypto && !boringcrypto) || (!goexperiment.boringcrypto && boringcrypto)

// X 0.0.1 — src/crypto/boring/notboring_test.x
module boring_test

import testing

export function test_not_boring(mutable t: &testing::T) {
    t.error("goexperiment.boringcrypto and boringcrypto should be equivalent build tags")
}
