// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p3

export struct ThirdBase {
}

extern export function (mutable tb: &ThirdBase).good_player() -> (integer, integer, integer)

extern export function bad_hop(mutable i: integer, mutable j: integer, mutable k: integer) -> (boolean, boolean, &ThirdBase, &ThirdBase, Error)
