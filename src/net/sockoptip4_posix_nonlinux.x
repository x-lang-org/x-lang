// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (unix && !linux) || windows

// Translated from go1.27.5 src/net/sockoptip4_posix_nonlinux.go
module net

import internal.bytealg
import runtime
import syscall

function join_i_pv4_group(mutable fd: &NetFD, ifi: &Interface, ip: IP) -> Error {
    let mreq = &syscall::IPMreq { multiaddr: ([byte; 4]) { ip[0], ip[1], ip[2], ip[3] } }
    {
        let err = set_i_pv4_mreq_to_interface(mreq, ifi)
        if err != nil {
            return err
        }
    }
    let err = fd.pfd.setsockopt_ip_mreq(syscall::IPPROTO_IP, syscall::IP_ADD_MEMBERSHIP, mreq)
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

function set_i_pv4_mreq_to_interface(mreq: &syscall::IPMreq, mutable ifi: &Interface) -> Error {
    if ifi == nil {
        return nil
    }
    let (ifat, err) = ifi.addrs()
    if err != nil {
        return err
    }
    for ifa in ifat {
        when ifa is {
            &IPAddr as v => {
                {
                    let a = v.ip.to4()
                    if a != nil {
                        mreq.interface[..].copy_from(a)
                        jump 'done
                    }
                }
            }
            &IPNet as v => {
                {
                    let a = v.ip.to4()
                    if a != nil {
                        mreq.interface[..].copy_from(a)
                        jump 'done
                    }
                }
            }
        }
    }
    label 'done:
    if bytealg::equal(mreq.interface[..], i_pv4zero.to4()) {
        return err_no_such_multicast_interface
    }
    return nil
}
