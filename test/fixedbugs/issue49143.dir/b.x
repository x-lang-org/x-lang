// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49143.dir/b.x
module b

import "./a"

export struct Loaders {
    export loader: &a::Loader<integer, integer>,
}

export function new_loaders() -> &Loaders {
    return &Loaders {}
}
