// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/interface_freebsd.go
module net

import internal.routebsd
import syscall

function interface_messages(ifindex: integer) -> ([routebsd::Message], Error) {
    return routebsd::fetch_rib_messages(syscall::NET_RT_IFLIST, ifindex)
}

// interface_multicast_addr_table returns addresses for a specific
// interface.
function interface_multicast_addr_table(ifi: &Interface) -> ([Addr], Error) {
    let (msgs, err) = routebsd::fetch_rib_messages(syscall::NET_RT_IFMALIST, ifi.index)
    if err != nil {
        return (nil, err)
    }
    let mutable ifmat = ([Addr])::with_capacity(msgs.length())
    for m in msgs {
        when m is {
            &routebsd::InterfaceMulticastAddrMessage as m => {
                if ifi.index != m.index {
                    continue
                }
                let mutable ip: IP = nil
                when m.addrs[syscall::RTAX_IFA] is {
                    &routebsd::InetAddr as sa => {
                        if sa.ip.is4() {
                            let a = sa.ip.as4()
                            ip = i_pv4(a[0], a[1], a[2], a[3])
                        } else if sa.ip.is6() {
                            let a = sa.ip.as16()
                            ip = IP::with_length(I_PV6LEN)
                            ip.copy_from(a[..])
                        }
                    }
                }
                if ip != nil {
                    ifmat = ifmat.appending(&IPAddr { ip: ip })
                }
            }
        }
    }
    return (ifmat, nil)
}
