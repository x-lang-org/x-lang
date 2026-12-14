// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51219b.dir/p.x
module p

import "./b"

// ResponseWriterMock mocks corde's ResponseWriter interface
export struct ResponseWriterMock {
    x: b::InteractionRequest<[byte]>,
}
