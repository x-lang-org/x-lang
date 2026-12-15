// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file contains tests for the bool checker.

module bool

function _() {
    let mutable f: () -> integer = nil
    let mutable g: () -> integer = nil
    {
        let (mutable v, mutable w) = (f(), g())
        if (v == w) or (v == w) {
        }
    }
}
