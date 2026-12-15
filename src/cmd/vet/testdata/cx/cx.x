// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file contains tests for the cx checker.

module testdata

import "C" as c
import unsafe

export function cx_tests() {
    let mutable c: Channel<boolean> = nil
    C::f(*(((&c) as unsafe::Pointer) as (&unsafe::Pointer)))
    C::f(((&c) as unsafe::Pointer))
}
