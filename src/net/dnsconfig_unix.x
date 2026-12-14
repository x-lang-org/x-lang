// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows
// Read system DNS config from /etc/resolv.conf

// Translated from go1.27.5 src/net/dnsconfig_unix.go
module net

import internal.bytealg
import internal.stringslite
import net.netip
import time

// See resolv.conf(5) on a Linux machine.
function dns_read_config(filename: string) -> &DnsConfig {
    let mutable conf = &DnsConfig { ndots: 1, timeout: 5 * time::SECOND, attempts: 2 }
    let (mutable file, err) = open(filename)
    if err != nil {
        conf.servers = default_ns
        conf.search = dns_default_search()
        conf.err = err
        return conf
    }
    defer file.close()
    {
        let (fi, err) = file.file.stat()
        if err == nil {
            conf.mtime = fi.mod_time()
        } else {
            conf.servers = default_ns
            conf.search = dns_default_search()
            conf.err = err
            return conf
        }
    }
    {
        let (mutable line, mutable ok) = file.read_line()
        while ok {
            if line.length() > 0 and (line[0] == ';' or line[0] == '#') {
                (line, ok) = file.read_line()
                continue
            }
            let f = get_fields(line)
            if f.length() < 1 {
                (line, ok) = file.read_line()
                continue
            }
            when f[0] is {
                "nameserver" => {
                    if f.length() > 1 and conf.servers.length() < 3 {
                        {
                            let (_, err) = netip::parse_addr(f[1])
                            if err == nil {
                                conf.servers = conf.servers.appending(join_host_port(f[1], "53"))
                            }
                        }
                    }
                }
                "domain" => {
                    if f.length() > 1 {
                        conf.search = [ensure_rooted(f[1])]
                    }
                }
                "search" => {
                    conf.search = ([string])::with_capacity(f.length() - 1)
                    {
                        let mutable i = 1
                        while i < f.length() {
                            let name = ensure_rooted(f[i])
                            if name == "." {
                                i += 1
                                continue
                            }
                            conf.search = conf.search.appending(name)
                            i += 1
                        }
                    }
                }
                "options" => {
                    for s in f[1..] {
                        when {
                            stringslite::has_prefix(s, "ndots:") => {
                                let (mutable n, _, _) = dtoi(s[6..])
                                if n < 0 {
                                    n = 0
                                } else if n > 15 {
                                    n = 15
                                }
                                conf.ndots = n
                            }
                            stringslite::has_prefix(s, "timeout:") => {
                                let (mutable n, _, _) = dtoi(s[8..])
                                if n < 1 {
                                    n = 1
                                }
                                conf.timeout = (n as time::Duration) * time::SECOND
                            }
                            stringslite::has_prefix(s, "attempts:") => {
                                let (mutable n, _, _) = dtoi(s[9..])
                                if n < 1 {
                                    n = 1
                                }
                                conf.attempts = n
                            }
                            s == "rotate" => {
                                conf.rotate = true
                            }
                            s == "single-request" or s == "single-request-reopen" => {
                                conf.single_request = true
                            }
                            s == "use-vc" or s == "usevc" or s == "tcp" => {
                                conf.use_tcp = true
                            }
                            s == "trust-ad" => {
                                conf.trust_ad = true
                            }
                            s == "edns0" => {
                            }
                            s == "no-reload" => {
                                conf.no_reload = true
                            }
                            _ => {
                                conf.unknown_opt = true
                            }
                        }
                    }
                }
                "lookup" => {
                    conf.lookup = f[1..]
                }
                _ => {
                    conf.unknown_opt = true
                }
            }
            (line, ok) = file.read_line()
        }
    }
    if conf.servers.length() == 0 {
        conf.servers = default_ns
    }
    if conf.search.length() == 0 {
        conf.search = dns_default_search()
    }
    return conf
}

function dns_default_search() -> [string] {
    let (hn, err) = get_hostname()
    if err != nil {
        return nil
    }
    {
        let i = bytealg::index_byte_string(hn, '.')
        if i >= 0 and i < hn.length() - 1 {
            return [ensure_rooted(hn[i + 1..])]
        }
    }
    return nil
}

function ensure_rooted(s: string) -> string {
    if s.length() > 0 and s[s.length() - 1] == '.' {
        return s
    }
    return s + "."
}
