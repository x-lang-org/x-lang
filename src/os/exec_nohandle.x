// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !linux && !windows

// Translated from go1.27.5 src/os/exec_nohandle.go
module os

function (ph: &ProcessHandle).close_handle() {
    panic("internal error: unexpected call to closeHandle")
}
