// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/routebsd/sys_darwin.go
module routebsd

import syscall

// InterfaceMessage.mtu returns the interface MTU.
export function (m: &InterfaceMessage).mtu() -> integer {
    return native_endian.uint32(m.raw[m.ext_off + 8..<m.ext_off + 12]) as integer
}

// SIZEOF_IF_MSGHDR2 is copied from x/sys/unix.
const SIZEOF_IF_MSGHDR2 = 0xa0

function probe_routing_stack() -> (integer, {integer: &WireFormat}) {
    let mutable ifm = &WireFormat { ext_off: 16, body_off: syscall::SIZEOF_IF_MSGHDR }
    ifm.parse = ifm.parse_interface_message
    let mutable ifm2 = &WireFormat { ext_off: 32, body_off: SIZEOF_IF_MSGHDR2 }
    ifm2.parse = ifm2.parse_interface_message
    let mutable ifam = &WireFormat { ext_off: syscall::SIZEOF_IFA_MSGHDR, body_off: syscall::SIZEOF_IFA_MSGHDR }
    ifam.parse = ifam.parse_interface_addr_message
    let mutable ifmam = &WireFormat { ext_off: syscall::SIZEOF_IFMA_MSGHDR, body_off: syscall::SIZEOF_IFMA_MSGHDR }
    ifmam.parse = ifmam.parse_interface_multicast_addr_message
    let mutable ifmam2 = &WireFormat { ext_off: syscall::SIZEOF_IFMA_MSGHDR2, body_off: syscall::SIZEOF_IFMA_MSGHDR2 }
    ifmam2.parse = ifmam2.parse_interface_multicast_addr_message
    return (4, {
        syscall::RTM_NEWADDR: ifam,
        syscall::RTM_DELADDR: ifam,
        syscall::RTM_IFINFO: ifm,
        syscall::RTM_NEWMADDR: ifmam,
        syscall::RTM_DELMADDR: ifmam,
        syscall::RTM_IFINFO2: ifm2,
        syscall::RTM_NEWMADDR2: ifmam2,
    })
}
