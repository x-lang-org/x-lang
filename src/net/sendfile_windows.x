// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/sendfile_windows.go
module net

import internal.syscall.windows

// Workstation and client versions of Windows limit the number
// of concurrent TransmitFile operations allowed on the system
// to a maximum of two. Please see:
// https://learn.microsoft.com/en-us/windows/win32/api/mswsock/nf-mswsock-transmitfile
// https://golang.org/issue/73746
function supports_sendfile() -> boolean {
    if test_hook_supports_sendfile != nil {
        return test_hook_supports_sendfile()
    }
    return windows::support_unlimited_transmit_file()
}
