// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/hosts.go
module net

import errors
import internal.bytealg
import io.fs
import net.netip
import sync
import time

const CACHE_MAX_AGE = 5 * time::SECOND

function parse_literal_ip(addr: string) -> string {
    let (ip, err) = netip::parse_addr(addr)
    if err != nil {
        return ""
    }
    return ip.string()
}

struct ByName {
    addrs: [string],
    canonical_name: string,
}

// hosts contains known host entries.
let mutable hosts: struct { export mutex: sync::Mutex, by_name: {string: ByName}, by_addr: {string: [string]}, expire: time::Time, path: string, mtime: time::Time, size: int64 }

function read_hosts() {
    let now = time::now()
    let hp = hosts_file_path
    if now.before(hosts.expire) and hosts.path == hp and hosts.by_name.length() > 0 {
        return
    }
    let (mtime, size, mutable err) = stat(hp)
    if err == nil and hosts.path == hp and hosts.mtime.equal(mtime) and hosts.size == size {
        hosts.expire = now.add(CACHE_MAX_AGE)
        return
    }
    let mutable hs = ({string: ByName})::new()
    let mutable is = ({string: [string]})::new()
    let mutable file: &File = nil
    (file, err) = open(hp)
    if err != nil {
        if not errors::is(err, fs::err_not_exist) and not errors::is(err, fs::err_permission) {
            return
        }
    }
    if file != nil {
        defer file.close()
        {
            let (mutable line, mutable ok) = file.read_line()
            while ok {
                {
                    let i = bytealg::index_byte_string(line, '#')
                    if i >= 0 {
                        line = line[0..<i]
                    }
                }
                let f = get_fields(line)
                if f.length() < 2 {
                    (line, ok) = file.read_line()
                    continue
                }
                let addr = parse_literal_ip(f[0])
                if addr == "" {
                    (line, ok) = file.read_line()
                    continue
                }
                let mutable canonical: string = ""
                {
                    let mutable i = 1
                    while i < f.length() {
                        let name = abs_domain_name(f[i])
                        let h = f[i] as [byte]
                        lower_ascii_bytes(h)
                        let key = abs_domain_name(h as string)
                        if i == 1 {
                            canonical = key
                        }
                        is[addr] = is[addr].appending(name)
                        {
                            let (v, ok) = hs[key]
                            if ok {
                                hs[key] = ByName { addrs: v.addrs.appending(addr), canonical_name: v.canonical_name }
                                i += 1
                                continue
                            }
                        }
                        hs[key] = ByName { addrs: [addr], canonical_name: canonical }
                        i += 1
                    }
                }
                (line, ok) = file.read_line()
            }
        }
    }
    hosts.expire = now.add(CACHE_MAX_AGE)
    hosts.path = hp
    hosts.by_name = hs
    hosts.by_addr = is
    hosts.mtime = mtime
    hosts.size = size
}

// lookup_static_host looks up the addresses and the canonical name for the given host from /etc/hosts.
function lookup_static_host(mutable host: string) -> ([string], string) {
    hosts.mutex.lock()
    defer hosts.mutex.unlock()
    read_hosts()
    if hosts.by_name.length() != 0 {
        if has_upper_case(host) {
            let lower_host = host as [byte]
            lower_ascii_bytes(lower_host)
            host = lower_host as string
        }
        {
            let (by_name, ok) = hosts.by_name[abs_domain_name(host)]
            if ok {
                let ips_cp = ([string])::with_length(by_name.addrs.length())
                ips_cp.copy_from(by_name.addrs)
                return (ips_cp, by_name.canonical_name)
            }
        }
    }
    return (nil, "")
}

// lookup_static_addr looks up the hosts for the given address from /etc/hosts.
function lookup_static_addr(mutable addr: string) -> [string] {
    hosts.mutex.lock()
    defer hosts.mutex.unlock()
    read_hosts()
    addr = parse_literal_ip(addr)
    if addr == "" {
        return nil
    }
    if hosts.by_addr.length() != 0 {
        {
            let (hosts_1, ok) = hosts.by_addr[addr]
            if ok {
                let hosts_cp = ([string])::with_length(hosts_1.length())
                hosts_cp.copy_from(hosts_1)
                return hosts_cp
            }
        }
    }
    return nil
}
