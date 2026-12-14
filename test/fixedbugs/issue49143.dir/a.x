// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49143.dir/a.x
module a

import sync

export struct Loader<K: Comparable, R> {
    batch: &LoaderBatch<K, R>,
}

export function (mutable l: &Loader<K, R>).load() -> Error {
    l.batch.f()
    return nil
}

export struct LoaderBatch<K: Comparable, R> {
    once: &sync::Once,
}

function (mutable b: &LoaderBatch<K, R>).f() {
    b.once.do(function() {
    })
}
