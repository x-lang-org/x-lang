// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/runtime/atomic/linkname.x
module atomic

import unsafe as _

//x:linknamestd load internal/runtime/atomic.Load
//x:linknamestd loadp internal/runtime/atomic.Loadp
//x:linknamestd load64 internal/runtime/atomic.Load64
//x:linknamestd loaduintptr internal/runtime/atomic.Loaduintptr
//x:linknamestd xadd internal/runtime/atomic.Xadd
//x:linknamestd xadd64 internal/runtime/atomic.Xadd64
//x:linknamestd xadduintptr internal/runtime/atomic.Xadduintptr
//x:linknamestd xchg internal/runtime/atomic.Xchg
//x:linknamestd xchg64 internal/runtime/atomic.Xchg64
//x:linknamestd xchguintptr internal/runtime/atomic.Xchguintptr
//x:linknamestd cas internal/runtime/atomic.Cas
//x:linknamestd cas64 internal/runtime/atomic.Cas64
//x:linknamestd casint32 internal/runtime/atomic.Casint32
//x:linknamestd casint64 internal/runtime/atomic.Casint64
//x:linknamestd casuintptr internal/runtime/atomic.Casuintptr
//x:linknamestd store internal/runtime/atomic.Store
//x:linknamestd store64 internal/runtime/atomic.Store64
//x:linknamestd storeuintptr internal/runtime/atomic.Storeuintptr
//x:linknamestd and32 internal/runtime/atomic.And32
//x:linknamestd and64 internal/runtime/atomic.And64
//x:linknamestd anduintptr internal/runtime/atomic.Anduintptr
//x:linknamestd or32 internal/runtime/atomic.Or32
//x:linknamestd or64 internal/runtime/atomic.Or64
//x:linknamestd oruintptr internal/runtime/atomic.Oruintptr
