// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49893.dir/a.x
module a

export interface Option<T> {
    function to_seq() -> Seq<T>
}

export type Seq<T> = [T]

export function (r: Seq<T>).find(p: (T) -> boolean) -> Option<T> {
    panic("")
}
