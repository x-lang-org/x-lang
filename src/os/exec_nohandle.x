// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !linux && !windows

// X 0.0.2 — src/os/exec_nohandle.x
module os

function (ph: &ProcessHandle).close_handle() {
    panic("internal error: unexpected call to closeHandle")
}
