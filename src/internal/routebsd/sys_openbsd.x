// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/routebsd/sys_openbsd.go
module routebsd

import syscall
import unsafe

// InterfaceMessage.mtu returns the interface MTU.
export function (m: &InterfaceMessage).mtu() -> integer {
    return native_endian.uint32(m.raw[28..<32]) as integer
}

function probe_routing_stack() -> (integer, {integer: &WireFormat}) {
    let p: uintptr = 0
    let mutable ifm = &WireFormat { ext_off: -1, body_off: -1 }
    ifm.parse = ifm.parse_interface_message
    let mutable ifam = &WireFormat { ext_off: -1, body_off: -1 }
    ifam.parse = ifam.parse_interface_addr_message
    return (unsafe::sizeof(p) as integer, { syscall::RTM_NEWADDR: ifam, syscall::RTM_DELADDR: ifam, syscall::RTM_IFINFO: ifm })
}
