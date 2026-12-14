// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/types_windows_arm64.go
module syscall

export struct WSAData {
    export version: uint16,
    export high_version: uint16,
    export max_sockets: uint16,
    export max_udp_dg: uint16,
    export vendor_info: &byte,
    export description: [byte; WSADESCRIPTION_LEN + 1],
    export system_status: [byte; WSASYS_STATUS_LEN + 1],
}

export struct Servent {
    export name: &byte,
    export aliases: &&byte,
    export proto: &byte,
    export port: uint16,
}
