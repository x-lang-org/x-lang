// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/mlkem/cast_test.go
module mlkem

import testing

export function test_cast_rejection_paths(mutable t: &testing::T) {
    let mutable rejected: boolean = false
    let mutable not_rejected: boolean = false
    testing_only_rejection_outcome = function(compare: integer) {
        if compare == 1 {
            t.common.log("non-rejection path hit")
            not_rejected = true
        } else {
            t.common.log("rejection path hit")
            rejected = true
        }
    }
    t.common.cleanup(function() {
        testing_only_rejection_outcome = nil
    })
    {
        let err = fips140_cast()
        if err != nil {
            t.common.fatal(err)
        }
    }
    if not rejected {
        t.common.error("rejection path not hit")
    }
    if not not_rejected {
        t.common.error("non-rejection path not hit")
    }
}
