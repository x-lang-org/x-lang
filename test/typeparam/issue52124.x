// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue52124.x
module p

export type AnyType = any

export interface IntOrBool = integer | boolean

export interface I = AnyType | IntOrBool

export let x: I = 42

export let y: I = "xxx"

export let z: I = true

export interface A = &B | integer

export interface B = A | any
