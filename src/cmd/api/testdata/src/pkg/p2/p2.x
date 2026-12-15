// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p2

export interface Twoer {
    function package_two_meth()
}

// Deprecated: No good.
export function f() -> string {
}

export function g() -> Twoer {
}

export function new_error(mutable s: string) -> Error {
}
