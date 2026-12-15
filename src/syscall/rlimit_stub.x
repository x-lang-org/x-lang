// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix && !darwin

// X 0.0.3 — src/syscall/rlimit_stub.x
module syscall

import unsafe as _

//x:linkname adjust_file_limit syscall.adjustFileLimit
// adjust_file_limit adds per-OS limitations on the Rlimit used for RLIMIT_NOFILE. See rlimit.go.
function adjust_file_limit(lim: &Rlimit) {
}
