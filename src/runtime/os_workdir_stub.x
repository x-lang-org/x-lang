// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin && !(ios && arm64)

// Translated from go1.27.5 src/runtime/os_workdir_stub.go
module runtime

import unsafe as _

//go:linkname init_working_dir runtime.initWorkingDir
function init_working_dir() {
}
