// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

function issue13264() {
    while true {
        ([{integer: integer}])::with_length(0)[0][0] = 0
    }
}
