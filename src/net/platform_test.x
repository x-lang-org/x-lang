// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/platform_test.go
module net

import internal.testenv
import os
import runtime
import strings
import testing

// testable_network reports whether network is testable on the current
// platform configuration.
function testable_network(network: string) -> boolean {
    let (net, _, _) = strings::cut(network, ":")
    when net is {
        "ip+nopriv" => {
        }
        "ip" | "ip4" | "ip6" => {
            when runtime::GOOS is {
                "plan9" => {
                    return false
                }
                _ => {
                    if os::getuid() != 0 {
                        return false
                    }
                }
            }
        }
        "unixgram" => {
            when runtime::GOOS is {
                "windows" => {
                    return false
                }
                _ => {
                    return supports_unix_socket()
                }
            }
        }
        "unix" => {
            return supports_unix_socket()
        }
        "unixpacket" => {
            when runtime::GOOS is {
                "aix" | "android" | "darwin" | "ios" | "plan9" | "windows" => {
                    return false
                }
            }
        }
    }
    when net is {
        "tcp4" | "udp4" | "ip4" => {
            if not supports_i_pv4() {
                return false
            }
        }
        "tcp6" | "udp6" | "ip6" => {
            if not supports_i_pv6() {
                return false
            }
        }
    }
    return true
}

// testable_address reports whether address of network is testable on
// the current platform configuration.
function testable_address(network: string, address: string) -> boolean {
    {
        let (net, _, _) = strings::cut(network, ":")
        when net is {
            "unix" | "unixgram" | "unixpacket" => {
                if address[0] == '@' and runtime::GOOS != "linux" {
                    return false
                }
            }
        }
    }
    return true
}

// testable_listen_args reports whether arguments are testable on the
// current platform configuration.
function testable_listen_args(network: string, address: string, client: string) -> boolean {
    if not testable_network(network) or not testable_address(network, address) {
        return false
    }
    let mutable err: Error = nil
    let mutable addr: Addr = nil
    {
        let (net, _, _) = strings::cut(network, ":")
        when net is {
            "tcp" | "tcp4" | "tcp6" => {
                (addr, err) = resolve_tcp_addr("tcp", address)
            }
            "udp" | "udp4" | "udp6" => {
                (addr, err) = resolve_udp_addr("udp", address)
            }
            "ip" | "ip4" | "ip6" => {
                (addr, err) = resolve_ip_addr("ip", address)
            }
            _ => {
                return true
            }
        }
    }
    if err != nil {
        return false
    }
    let mutable ip: IP = nil
    let mutable wildcard: boolean = false
    when addr is {
        &TCPAddr as addr => {
            ip = addr.ip
            wildcard = addr.is_wildcard()
        }
        &UDPAddr as addr => {
            ip = addr.ip
            wildcard = addr.is_wildcard()
        }
        &IPAddr as addr => {
            ip = addr.ip
            wildcard = addr.is_wildcard()
        }
    }
    if wildcard and not testenv::has_external_network() {
        return false
    }
    if not supports_i_pv4() and ip.to4() != nil {
        return false
    }
    if not supports_i_pv6() and ip.to16() != nil and ip.to4() == nil {
        return false
    }
    let cip = parse_ip(client)
    if cip != nil {
        if not supports_i_pv4() and cip.to4() != nil {
            return false
        }
        if not supports_i_pv6() and cip.to16() != nil and cip.to4() == nil {
            return false
        }
    }
    if not supports_i_pv4map() and supports_i_pv4() and (network == "tcp" or network == "udp" or network == "ip") and wildcard {
        if ip.to16() != nil and ip.to4() == nil and cip.to4() != nil {
            return false
        }
        if (ip.to4() != nil or ip == nil) and cip.to16() != nil and cip.to4() == nil {
            return false
        }
    }
    return true
}

function cond_fatalf(mutable t: &testing::T, network: string, format: string, args: [any]...) {
    t.common.helper()
    when runtime::GOOS is {
        "windows" | "js" | "wasip1" => {
            if network == "file+net" {
                t.common.logf(format, args...)
                return
            }
        }
        "plan9" => {
            t.common.logf(format, args...)
            return
        }
    }
    t.common.fatalf(format, args...)
}
