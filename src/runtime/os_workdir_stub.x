// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin && !(ios && arm64)

// X 0.0.3 — src/runtime/os_workdir_stub.x
module runtime

import unsafe as _

//x:linkname init_working_dir runtime.initWorkingDir
function init_working_dir() {
}
