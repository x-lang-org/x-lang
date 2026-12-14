// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/routebsd/sys_dragonfly.go
module routebsd

import syscall
import unsafe

// InterfaceMessage.mtu returns the interface MTU.
export function (m: &InterfaceMessage).mtu() -> integer {
    return native_endian.uint32(m.raw[m.ext_off + 8..<m.ext_off + 12]) as integer
}

function probe_routing_stack() -> (integer, {integer: &WireFormat}) {
    let p: uintptr = 0
    let mutable ifm = &WireFormat { ext_off: 16, body_off: syscall::SIZEOF_IF_MSGHDR }
    ifm.parse = ifm.parse_interface_message
    let mutable ifam = &WireFormat { ext_off: syscall::SIZEOF_IFA_MSGHDR, body_off: syscall::SIZEOF_IFA_MSGHDR }
    ifam.parse = ifam.parse_interface_addr_message
    let mutable ifmam = &WireFormat { ext_off: syscall::SIZEOF_IFMA_MSGHDR, body_off: syscall::SIZEOF_IFMA_MSGHDR }
    ifmam.parse = ifmam.parse_interface_multicast_addr_message
    let (rel, _) = syscall::sysctl_uint32("kern.osreldate")
    if rel >= 500705 {
        rtm_version = 7
        ifam.body_off = 0x18
    }
    return (unsafe::sizeof(p) as integer, {
        syscall::RTM_NEWADDR: ifam,
        syscall::RTM_DELADDR: ifam,
        syscall::RTM_IFINFO: ifm,
        syscall::RTM_NEWMADDR: ifmam,
        syscall::RTM_DELMADDR: ifmam,
    })
}
