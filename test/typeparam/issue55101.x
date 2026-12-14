// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue55101.x
module p

export function f() -> &Cache<Error> {
    return nil
}

export struct Cache<T> {
    l: &List<Entry<T>>,
}

struct Entry<T> {
    value: T,
}

export struct List<T> {
    len_field: integer,
}

export function (mutable c: &Cache<V>).len() -> integer {
    return c.l.len()
}

export function (l: &List<T>).len() -> integer {
    return l.len_field
}
