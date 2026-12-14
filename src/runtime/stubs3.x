// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !aix && !darwin && !freebsd && !openbsd && !plan9 && !solaris && !wasip1

// Translated from go1.27.5 src/runtime/stubs3.go
module runtime

//go:wasmimport gojs runtime.nanotime1
extern function nanotime1() -> int64
