// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/routebsd/sys_freebsd.go
module routebsd

import syscall
import unsafe

// InterfaceMessage.mtu returns the interface MTU.
export function (m: &InterfaceMessage).mtu() -> integer {
    return native_endian.uint32(m.raw[m.ext_off + 8..<m.ext_off + 12]) as integer
}

// SIZEOF_IF_MSGHDR is the size used on FreeBSD 11 for all platforms.
const SIZEOF_IF_MSGHDR = 0xa8

function probe_routing_stack() -> (integer, {integer: &WireFormat}) {
    let p: uintptr = 0
    let word_size = unsafe::sizeof(p) as integer
    let mutable align = word_size
    let (conf, _) = syscall::sysctl("kern.conftxt")
    {
        let mutable i = 0
        let mutable j = 0
        while j < conf.length() {
            if conf[j] != '\n' {
                j += 1
                continue
            }
            let mutable s = conf[i..<j]
            i = j + 1
            if s.length() > "machine".length() and s[..<"machine".length()] == "machine" {
                s = s["machine".length()..]
                {
                    let mutable k = 0
                    while k < s.length() {
                        if s[k] == ' ' or s[k] == '\t' {
                            s = s[1..]
                        }
                        break
                        k += 1
                    }
                }
                if s == "amd64" {
                    align = 8
                }
                break
            }
            j += 1
        }
    }
    let mutable ifm = &WireFormat { ext_off: 16, body_off: SIZEOF_IF_MSGHDR }
    ifm.parse = ifm.parse_interface_message
    let mutable ifam = &WireFormat { ext_off: syscall::SIZEOF_IFA_MSGHDR, body_off: syscall::SIZEOF_IFA_MSGHDR }
    ifam.parse = ifam.parse_interface_addr_message
    let mutable ifmam = &WireFormat { ext_off: syscall::SIZEOF_IFMA_MSGHDR, body_off: syscall::SIZEOF_IFMA_MSGHDR }
    ifmam.parse = ifmam.parse_interface_multicast_addr_message
    return (align, {
        syscall::RTM_NEWADDR: ifam,
        syscall::RTM_DELADDR: ifam,
        syscall::RTM_IFINFO: ifm,
        syscall::RTM_NEWMADDR: ifmam,
        syscall::RTM_DELMADDR: ifmam,
    })
}
