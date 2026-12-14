// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug472.dir/p2.x
module p2

import runtime

export function e() -> () -> integer {
    return runtime::num_cpu
}

export function f() -> () -> unit {
    return runtime::gc
}

export function g() -> () -> string {
    return runtime::goroot
}

export function h() -> () -> unit {
    return runtime::gosched
}

export function i() -> () -> string {
    return runtime::version
}
