// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module iface_b

import testshared.iface_i

//x:noinline
export function f() -> any {
    return (nil as (&iface_i::T))
}

//x:noinline
export function g() -> iface_i::I {
    return (nil as (&iface_i::T))
}
