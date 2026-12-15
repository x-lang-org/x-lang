// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module nilfunc

export function f() {
}

export function comparison() {
    if f == nil {
        panic("can't happen")
    }
}
