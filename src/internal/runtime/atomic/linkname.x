// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/atomic/linkname.go
module atomic

import unsafe as _

//go:linknamestd load internal/runtime/atomic.Load
//go:linknamestd loadp internal/runtime/atomic.Loadp
//go:linknamestd load64 internal/runtime/atomic.Load64
//go:linknamestd loaduintptr internal/runtime/atomic.Loaduintptr
//go:linknamestd xadd internal/runtime/atomic.Xadd
//go:linknamestd xadd64 internal/runtime/atomic.Xadd64
//go:linknamestd xadduintptr internal/runtime/atomic.Xadduintptr
//go:linknamestd xchg internal/runtime/atomic.Xchg
//go:linknamestd xchg64 internal/runtime/atomic.Xchg64
//go:linknamestd xchguintptr internal/runtime/atomic.Xchguintptr
//go:linknamestd cas internal/runtime/atomic.Cas
//go:linknamestd cas64 internal/runtime/atomic.Cas64
//go:linknamestd casint32 internal/runtime/atomic.Casint32
//go:linknamestd casint64 internal/runtime/atomic.Casint64
//go:linknamestd casuintptr internal/runtime/atomic.Casuintptr
//go:linknamestd store internal/runtime/atomic.Store
//go:linknamestd store64 internal/runtime/atomic.Store64
//go:linknamestd storeuintptr internal/runtime/atomic.Storeuintptr
//go:linknamestd and32 internal/runtime/atomic.And32
//go:linknamestd and64 internal/runtime/atomic.And64
//go:linknamestd anduintptr internal/runtime/atomic.Anduintptr
//go:linknamestd or32 internal/runtime/atomic.Or32
//go:linknamestd or64 internal/runtime/atomic.Or64
//go:linknamestd oruintptr internal/runtime/atomic.Oruintptr
