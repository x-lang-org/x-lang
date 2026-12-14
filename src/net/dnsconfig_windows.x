// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/dnsconfig_windows.go
module net

import internal.syscall.windows
import syscall
import time

function dns_read_config(ignored_filename: string) -> &DnsConfig {
    let mutable conf: &DnsConfig = nil
    conf = &DnsConfig { ndots: 1, timeout: 5 * time::SECOND, attempts: 2 }
    defer function() {
        if conf.servers.length() == 0 {
            conf.servers = default_ns
        }
    }()
    let (aas, err) = adapter_addresses()
    if err != nil {
        return conf
    }
    for aa in aas {
        if aa.oper_status != windows::IF_OPER_STATUS_UP {
            continue
        }
        if aa.first_gateway_address == nil {
            continue
        }
        {
            let mutable dns = aa.first_dns_server_address
            while dns != nil {
                let (sa, err) = dns.address.sockaddr.sockaddr()
                if err != nil {
                    dns = dns.next
                    continue
                }
                let mutable ip: IP = nil
                when sa is {
                    &syscall::SockaddrInet4 as sa => {
                        ip = i_pv4(sa.addr[0], sa.addr[1], sa.addr[2], sa.addr[3])
                    }
                    &syscall::SockaddrInet6 as sa => {
                        ip = IP::with_length(I_PV6LEN)
                        ip.copy_from(sa.addr[..])
                        if ip[0] == 0xfe and ip[1] == 0xc0 {
                            dns = dns.next
                            continue
                        }
                    }
                    _ => {
                        dns = dns.next
                        continue
                    }
                }
                conf.servers = conf.servers.appending(join_host_port(ip.string(), "53"))
                dns = dns.next
            }
        }
    }
    return conf
}
