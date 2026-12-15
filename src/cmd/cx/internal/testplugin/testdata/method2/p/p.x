// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p

export type T = integer

export function (mutable self_recv: T).m() {
    println("M")
}
