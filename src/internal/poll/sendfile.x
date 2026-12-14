// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/sendfile.go
module poll

import unsafe as _

//go:linkname test_hook_did_send_file internal/poll.TestHookDidSendFile
export let test_hook_did_send_file = function(dst_fd: &FD, src: uintptr, written: int64, err: Error, handled: boolean) {
}
