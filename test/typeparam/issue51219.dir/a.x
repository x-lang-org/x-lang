// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51219.dir/a.x
module a

// Type I is the first basic test for the issue, which relates to a type that is recursive
// via a type constraint.  (In this test, I -> IConstraint -> MyStruct -> I.)
export type JsonRaw = [byte]

export struct MyStruct {
    x: &I<JsonRaw>,
}

export interface IConstraint = JsonRaw | MyStruct

export struct I<T: IConstraint> {}
