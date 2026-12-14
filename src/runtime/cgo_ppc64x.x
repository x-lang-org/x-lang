// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ppc64 || ppc64le

// Translated from go1.27.5 src/runtime/cgo_ppc64x.go
module runtime

import unsafe as _

//go:cgo_export_static _cgo_reginit
