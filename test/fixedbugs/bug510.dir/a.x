// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug510.dir/a.x
module a

import reflect

export alias A = {integer: boolean}

export function f() -> any {
    return reflect::new(reflect::type_of(nil as &A)).elem().interface()
}
