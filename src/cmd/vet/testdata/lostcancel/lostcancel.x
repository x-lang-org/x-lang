// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module lostcancel

import context

function _() {
    let (_, mutable cancel) = context::with_cancel(context::background())
    if false {
        _ = cancel
    }
}
