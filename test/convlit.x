// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that illegal assignments with both explicit and implicit conversions of literals are detected.
// Does not compile.

// X 0.0.1 — test/convlit.x
module main

// explicit conversion of constants
let x1 = 1 as string

let x2: string = 1 as string

let x3 = 1.5 as integer

let x4: integer = 1.5 as integer

let x5 = "a" + (1 as string)

let x6 = 1e100 as integer

let x7 = 1e1000 as float32

// implicit conversions merit scrutiny
let mutable s: string

let bad1: string = 1

let bad2 = s + 1

let bad3 = s + 'a'

let bad4 = "a" + 1

let bad5 = "a" + 'a'

let bad6: integer = 1.5

let bad7: integer = 1e100

let bad8: float32 = 1e200

// but these implicit conversions are okay
let good1: string = "a"

let good2: integer = 1.0

let good3: integer = 1e9

let good4: float = 1e20

// named string is okay
export type Tstring = string

let ss: Tstring = "abc"

// named slice is now ok
export type Trune = [character]

export type Tbyte = [byte]
