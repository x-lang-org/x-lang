// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51219b.dir/b.x
module b

import "./a"

// InteractionRequest is an incoming request Interaction
export struct InteractionRequest<T: a::InteractionDataConstraint> {
    export interaction: a::Interaction<T>,
}
