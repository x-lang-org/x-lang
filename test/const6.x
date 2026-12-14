// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Ideal vs non-ideal bool. See issue 3915, 3923.

// X 0.0.1 — test/const6.x
module p

type Mybool = boolean

type Mybool1 = boolean

let x: integer = 1

let y: integer = 2

let c1: boolean = x < y

let c2: Mybool = x < y

let c3: Mybool = c2 == (x < y)

let c4: Mybool = c2 == (1 < 2)

let c5: Mybool = 1 < 2

let c6: Mybool1 = x < y

let c7 = c1 == c2

let c8 = c2 == c6

let c9 = c1 == c6
