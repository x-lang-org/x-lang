// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p

import "C" as c

export type T = T

//export F
export function f(mutable p: &T) {
}
