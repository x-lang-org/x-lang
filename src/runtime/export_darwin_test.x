// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/export_darwin_test.go
module runtime

import unsafe as _

//go:linkname set_nonblock runtime.SetNonblock
export let set_nonblock = set_nonblock_inner
