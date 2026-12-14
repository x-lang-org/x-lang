// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package auth provides access to user-provided authentication credentials.

// Translated from go1.27.5 src/cmd/go/internal/auth/auth.go
module auth

import cmd.go.internal.base
import cmd.go.internal.cfg
import fmt
import log
import net.http
import os
import path.filepath
import slices
import strings
import sync

let mutable credential_cache = sync::Map {}

let mutable auth_once = sync::Once {}

// add_credentials populates the request header with the user's credentials
// as specified by the GOAUTH environment variable.
// It returns whether any matching credentials were found.
// req must use HTTPS or this function will panic.
// res is used for the custom GOAUTH command's stdin.
export function add_credentials(client: &http::Client, mutable req: &http::Request, res: &http::Response, url: string) -> boolean {
    if req.url.scheme != "https" {
        panic("GOAUTH called without https")
    }
    if cfg::goauth == "off" {
        return false
    }
    auth_once.do(function() {
        run_go_auth(client, res, "")
    })
    if url != "" {
        run_go_auth(client, res, url)
    }
    return load_credential(req, req.url.string())
}

// run_go_auth executes authentication commands specified by the GOAUTH
// environment variable handling 'off', 'netrc', and 'git' methods specially,
// and storing retrieved credentials for future access.
function run_go_auth(client: &http::Client, res: &http::Response, url: string) {
    let mutable cmd_errs: [Error] = nil
    let go_auth_cmds = strings::split(cfg::goauth, ";")
    slices::reverse(go_auth_cmds)
    for command in go_auth_cmds {
        command = strings::trim_space(command)
        let words = strings::fields(command)
        if words.length() == 0 {
            base::fatalf("go: GOAUTH encountered an empty command (GOAUTH=%s)", cfg::goauth)
        }
        when words[0] is {
            "off" => {
                if go_auth_cmds.length() != 1 {
                    base::fatalf("go: GOAUTH=off cannot be combined with other authentication commands (GOAUTH=%s)", cfg::goauth)
                }
                return
            }
            "netrc" => {
                let (lines, err) = read_netrc()
                if err != nil {
                    cmd_errs = cmd_errs.appending(fmt::errorf("GOAUTH=%s: %v", command, err))
                    continue
                }
                {
                    let mutable i = lines.length() - 1
                    while i >= 0 {
                        let l = lines[i]
                        let mutable r = http::Request { header: http::Header::new() }
                        r.set_basic_auth(l.login, l.password)
                        store_credential(l.machine, r.header)
                        i -= 1
                    }
                }
            }
            "git" => {
                if words.length() != 2 {
                    base::fatalf("go: GOAUTH=git dir method requires an absolute path to the git working directory")
                }
                let dir = words[1]
                if not filepath::is_abs(dir) {
                    base::fatalf("go: GOAUTH=git dir method requires an absolute path to the git working directory, dir is not absolute")
                }
                let (fs, mutable err) = os::stat(dir)
                if err != nil {
                    base::fatalf("go: GOAUTH=git encountered an error; cannot stat %s: %v", dir, err)
                }
                if not fs.is_dir() {
                    base::fatalf("go: GOAUTH=git dir method requires an absolute path to the git working directory, dir is not a directory")
                }
                if url == "" {
                    continue
                }
                let mutable prefix: string = ""
                let mutable header: http::Header = nil
                (prefix, header, err) = run_git_auth(client, dir, url)
                if err != nil {
                    cmd_errs = cmd_errs.appending(fmt::errorf("GOAUTH=%s: %v", command, err))
                } else {
                    store_credential(prefix, header)
                }
            }
            _ => {
                let (credentials, err) = run_auth_command(command, url, res)
                if err != nil {
                    cmd_errs = cmd_errs.appending(fmt::errorf("GOAUTH=%s: %v", command, err))
                    continue
                }
                for prefix in credentials.keys() {
                    store_credential(prefix, credentials[prefix])
                }
            }
        }
    }
    if cfg::build_x and url != "" {
        let req = &http::Request { header: http::Header::new() }
        {
            let ok = load_credential(req, url)
            if not ok and cmd_errs.length() > 0 {
                log::printf("GOAUTH encountered errors for %s:", url)
                for err in cmd_errs {
                    log::printf("  %v", err)
                }
            }
        }
    }
}

// load_credential retrieves cached credentials for the given url and adds
// them to the request headers.
function load_credential(req: &http::Request, url: string) -> boolean {
    let mutable current_prefix = strings::trim_prefix(url, "https://")
    current_prefix = strings::trim_suffix(current_prefix, "/")
    loop {
        let (headers, ok) = credential_cache.load(current_prefix)
        if not ok {
            let last_slash = strings::last_index_byte(current_prefix, '/')
            if last_slash == -1 {
                return false
            }
            current_prefix = current_prefix[..<last_slash]
            continue
        }
        for (key, values) in assert_as<http::Header>(headers) {
            for value in values {
                req.header.add(key, value)
            }
        }
        return true
    }
}

// store_credential caches or removes credentials (represented by HTTP headers)
// associated with given URL prefixes.
function store_credential(mutable prefix: string, header: http::Header) {
    prefix = strings::trim_prefix(prefix, "https://")
    prefix = strings::trim_suffix(prefix, "/")
    if header.length() == 0 {
        credential_cache.delete(prefix)
    } else {
        credential_cache.store(prefix, header)
    }
}
