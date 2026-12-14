// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || netbsd || openbsd

// Translated from go1.27.5 src/net/interface_bsdvar.go
module net

import internal.routebsd
import syscall

function interface_messages(ifindex: integer) -> ([routebsd::Message], Error) {
    return routebsd::fetch_rib_messages(syscall::NET_RT_IFLIST, ifindex)
}

// interface_multicast_addr_table returns addresses for a specific
// interface.
function interface_multicast_addr_table(ifi: &Interface) -> ([Addr], Error) {
    return (nil, nil)
}
