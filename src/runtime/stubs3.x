// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !aix && !darwin && !freebsd && !openbsd && !plan9 && !solaris && !wasip1

// X 0.0.3 — src/runtime/stubs3.x
module runtime

//x:wasmimport gojs runtime.nanotime1
extern function nanotime1() -> int64
