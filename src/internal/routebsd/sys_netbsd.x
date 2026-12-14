// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/routebsd/sys_netbsd.go
module routebsd

import syscall

// InterfaceMessage.mtu returns the interface MTU.
export function (m: &InterfaceMessage).mtu() -> integer {
    return native_endian.uint32(m.raw[m.ext_off + 8..<m.ext_off + 12]) as integer
}

function probe_routing_stack() -> (integer, {integer: &WireFormat}) {
    let mutable ifm = &WireFormat { ext_off: 16, body_off: syscall::SIZEOF_IF_MSGHDR }
    ifm.parse = ifm.parse_interface_message
    let mutable ifam = &WireFormat { ext_off: syscall::SIZEOF_IFA_MSGHDR, body_off: syscall::SIZEOF_IFA_MSGHDR }
    ifam.parse = ifam.parse_interface_addr_message
    return (8, { syscall::RTM_NEWADDR: ifam, syscall::RTM_DELADDR: ifam, syscall::RTM_IFINFO: ifm })
}
