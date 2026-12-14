// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/exec_linux.go
module os

import syscall

function (ph: &ProcessHandle).close_handle() {
    syscall::close(ph.handle as integer)
}
