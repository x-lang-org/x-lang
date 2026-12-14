// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/nss.go
module net

import errors
import internal.bytealg
import os
import sync
import time

const NSS_CONFIG_PATH = "/etc/nsswitch.conf"

let mutable nss_config = NsswitchConfig {}

struct NsswitchConfig {
    init_once: sync::Once,
    ch: Channel<struct {}>,
    last_checked: time::Time,
    mu: sync::Mutex,
    nss_conf: &NssConf,
}

function get_system_nss() -> &NssConf {
    nss_config.try_update()
    nss_config.mu.lock()
    let conf = nss_config.nss_conf
    nss_config.mu.unlock()
    return conf
}

// NsswitchConfig.init initializes conf and is only called via conf.initOnce.
function (mutable conf: &NsswitchConfig).init() {
    conf.nss_conf = parse_nss_conf_file("/etc/nsswitch.conf")
    conf.last_checked = time::now()
    conf.ch = Channel<struct {}>::new(1)
}

// NsswitchConfig.try_update tries to update conf.
function (mutable conf: &NsswitchConfig).try_update() {
    conf.init_once.do(conf.init)
    if not conf.try_acquire_sema() {
        return
    }
    defer conf.release_sema()
    let now = time::now()
    if conf.last_checked.after(now.add(-5 * time::SECOND)) {
        return
    }
    conf.last_checked = now
    let mutable mtime = time::Time {}
    {
        let (fi, err) = os::stat(NSS_CONFIG_PATH)
        if err == nil {
            mtime = fi.mod_time()
        }
    }
    if mtime.equal(conf.nss_conf.mtime) {
        return
    }
    let nss_conf = parse_nss_conf_file(NSS_CONFIG_PATH)
    conf.mu.lock()
    conf.nss_conf = nss_conf
    conf.mu.unlock()
}

function (conf: &NsswitchConfig).acquire_sema() {
    conf.ch.send(struct {})
}

function (conf: &NsswitchConfig).try_acquire_sema() -> boolean {
    wait race {
        conf.ch.send(struct {}) => {
            return true
        }
        _ => {
            return false
        }
    }
}

function (conf: &NsswitchConfig).release_sema() {
    conf.ch.receive()
}

// NssConf represents the state of the machine's /etc/nsswitch.conf file.
struct NssConf {
    mtime: time::Time,
    err: Error,
    sources: {string: [NssSource]},
}

struct NssSource {
    source: string,
    criteria: [NssCriterion],
}

// NssSource.standard_criteria reports all specified criteria have the default
// status actions.
function (s: NssSource).standard_criteria() -> boolean {
    for (i, crit) in s.criteria {
        if not crit.standard_status_action(i == s.criteria.length() - 1) {
            return false
        }
    }
    return true
}

// NssCriterion is the parsed structure of one of the criteria in brackets
// after an NSS source name.
struct NssCriterion {
    negate: boolean,
    status: string,
    action: string,
}

// NssCriterion.standard_status_action reports whether c is equivalent to not
// specifying the criterion at all. last is whether this criteria is the
// last in the list.
function (c: NssCriterion).standard_status_action(last: boolean) -> boolean {
    if c.negate {
        return false
    }
    let mutable def: string = ""
    when c.status is {
        "success" => {
            def = "return"
        }
        "notfound" | "unavail" | "tryagain" => {
            def = "continue"
        }
        _ => {
            return false
        }
    }
    if last and c.action == "return" {
        return true
    }
    return c.action == def
}

function parse_nss_conf_file(file: string) -> &NssConf {
    let (mutable f, mutable err) = open(file)
    if err != nil {
        return &NssConf { err: err }
    }
    defer f.close()
    let mutable mtime = time::Time {}
    (mtime, _, err) = f.stat()
    if err != nil {
        return &NssConf { err: err }
    }
    let mutable conf = parse_nss_conf(f)
    conf.mtime = mtime
    return conf
}

function parse_nss_conf(mutable f: &File) -> &NssConf {
    let mutable conf = &NssConf {}
    {
        let (mutable line, mutable ok) = f.read_line()
        while ok {
            line = trim_space(remove_comment(line))
            if line.length() == 0 {
                (line, ok) = f.read_line()
                continue
            }
            let colon = bytealg::index_byte_string(line, ':')
            if colon == -1 {
                conf.err = errors::new("no colon on line")
                return conf
            }
            let db = trim_space(line[..<colon])
            let mutable srcs = line[colon + 1..]
            loop {
                srcs = trim_space(srcs)
                if srcs.length() == 0 {
                    break
                }
                let sp = bytealg::index_byte_string(srcs, ' ')
                let mutable src: string = ""
                if sp == -1 {
                    src = srcs
                    srcs = ""
                } else {
                    src = srcs[..<sp]
                    srcs = trim_space(srcs[sp + 1..])
                }
                let mutable criteria: [NssCriterion] = nil
                if srcs.length() > 0 and srcs[0] == '[' {
                    let bclose = bytealg::index_byte_string(srcs, ']')
                    if bclose == -1 {
                        conf.err = errors::new("unclosed criterion bracket")
                        return conf
                    }
                    let mutable err: Error = nil
                    (criteria, err) = parse_criteria(srcs[1..<bclose])
                    if err != nil {
                        conf.err = errors::new("invalid criteria: " + srcs[1..<bclose])
                        return conf
                    }
                    srcs = srcs[bclose + 1..]
                }
                if conf.sources == nil {
                    conf.sources = ({string: [NssSource]})::new()
                }
                conf.sources[db] = conf.sources[db].appending(NssSource { source: src, criteria: criteria })
            }
            (line, ok) = f.read_line()
        }
    }
    return conf
}

// parses "foo=bar !foo=bar"
function parse_criteria(x: string) -> ([NssCriterion], Error) {
    let mutable c: [NssCriterion] = nil
    let mutable err: Error = nil
    err = foreach_field(x, function(mutable f: string) -> Error {
        let mutable negate = false
        if f.length() > 0 and f[0] == '!' {
            negate = true
            f = f[1..]
        }
        if f.length() < 3 {
            return errors::new("criterion too short")
        }
        let eq = bytealg::index_byte_string(f, '=')
        if eq == -1 {
            return errors::new("criterion lacks equal sign")
        }
        if has_upper_case(f) {
            let lower = f as [byte]
            lower_ascii_bytes(lower)
            f = lower as string
        }
        c = c.appending(NssCriterion { negate: negate, status: f[..<eq], action: f[eq + 1..] })
        return nil
    })
    return (c, err)
}
