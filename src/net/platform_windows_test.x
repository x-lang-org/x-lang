// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/net/platform_windows_test.x
module net

import internal.syscall.windows

function supports_unix_socket() -> boolean {
    return windows::support_unix_socket()
}
