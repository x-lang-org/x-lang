// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module b

import testshared.issue44031.a

export type T = integer

export function (mutable self_recv: T).m() {
}

let i = a::a_type_witha_loooooong_name((0 as T))

export function f() {
    i.m()
}
