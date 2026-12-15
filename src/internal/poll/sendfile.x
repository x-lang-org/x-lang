// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/poll/sendfile.x
module poll

import unsafe as _

//x:linkname test_hook_did_send_file internal/poll.TestHookDidSendFile
export let test_hook_did_send_file = function(dst_fd: &FD, src: uintptr, written: int64, err: Error, handled: boolean) {
}
