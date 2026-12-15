// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !aix && !darwin && !freebsd && !openbsd && !solaris && !wasip1 && !windows && !(linux && amd64) && !plan9

// X 0.0.2 — src/runtime/timestub2.x
module runtime

//x:wasmimport gojs runtime.walltime
extern function walltime() -> (int64, int32)
