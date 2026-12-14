// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/sys_windows.go
module os

import internal.syscall.windows
import syscall
import unsafe as _

//go:linkname hostname_inner os.hostname
function hostname_inner() -> (string, Error) {
    // Use PhysicalDnsHostname to uniquely identify host in a cluster
    const FORMAT = windows::COMPUTER_NAME_PHYSICAL_DNS_HOSTNAME
    let mutable n = 64 as uint32
    loop {
        let mutable b = ([uint16])::with_length(n)
        let err = windows::get_computer_name_ex(FORMAT, &b[0], &n)
        if err == nil {
            return (syscall::utf16_to_string(b[..<n]), nil)
        }
        if err != syscall::ERROR_MORE_DATA {
            return ("", new_syscall_error("ComputerNameEx", err))
        }
        if n <= b.length() as uint32 {
            return ("", new_syscall_error("ComputerNameEx", err))
        }
    }
}
