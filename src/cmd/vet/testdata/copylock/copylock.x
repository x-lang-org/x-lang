// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module copylock

import sync

export function bad_func() {
    let mutable x: &sync::Mutex = nil
    let mutable p = x
    let mutable y: sync::Mutex = sync::Mutex {}
    p = &y
    *p = *x
}
