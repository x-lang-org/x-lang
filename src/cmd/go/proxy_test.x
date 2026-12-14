// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/proxy_test.go
module main_test

import archive.zip
import bytes
import encoding.json
import errors
import flag
import fmt
import internal.txtar
import io
import io.fs
import log
import net
import net.http
import os
import path.filepath
import strconv
import strings
import sync
import testing
import cmd.go.internal.modfetch.codehost
import cmd.internal.par
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/semver"
import "golang.org/x/mod/sumdb"
import "golang.org/x/mod/sumdb/dirhash"

let mutable proxy_addr = flag::string("proxy", "", "run proxy on this network address instead of running any tests")

let mutable proxy_url: string = ""

let mutable proxy_once = sync::Once {}

// start_proxy starts the Go module proxy running on *proxyAddr (like "localhost:1234")
// and sets proxyURL to the GOPROXY setting to use to access the proxy.
// Subsequent calls are no-ops.
// The proxy serves from testdata/mod. See testdata/mod/README.
export function start_proxy() {
    proxy_once.do(function() {
        read_mod_list()
        let mutable addr = *proxy_addr
        if addr == "" {
            addr = "localhost:0"
        }
        let (l, err) = net::listen("tcp", addr)
        if err != nil {
            log::fatal(err)
        }
        *proxy_addr = l.addr().string()
        proxy_url = "http://" + *proxy_addr + "/mod"
        fmt::fprintf(os::stderr, "go test proxy running at GOPROXY=%s\n", proxy_url)
        concurrently { function() {
            log::fatalf("go proxy: http.Serve: %v", http::serve(l, proxy_handler as http::HandlerFunc))
        }() }
        for mod in mod_list {
            sumdb_ops.lookup(nil, mod)
        }
    })
}

let mutable mod_list: [module_val::Version] = nil

function read_mod_list() {
    let (files, err) = os::read_dir("testdata/mod")
    if err != nil {
        log::fatal(err)
    }
    for f in files {
        let mutable name = f.name()
        if not strings::has_suffix(name, ".txt") {
            continue
        }
        name = strings::trim_suffix(name, ".txt")
        let i = strings::last_index(name, "_v")
        if i < 0 {
            continue
        }
        let enc_path = strings::replace_all(name[..<i], "_", "/")
        let (path, mutable err) = module_val::unescape_path(enc_path)
        if err != nil {
            if testing::verbose() and enc_path != "example.com/invalidpath/v1" {
                fmt::fprintf(os::stderr, "go proxy_test: %v\n", err)
            }
            continue
        }
        let enc_vers = name[i + 1..]
        let mutable vers: string = ""
        (vers, err) = module_val::unescape_version(enc_vers)
        if err != nil {
            fmt::fprintf(os::stderr, "go proxy_test: %v\n", err)
            continue
        }
        mod_list = mod_list.appending(module_val::Version { path: path, version: vers })
    }
}

let mutable zip_cache = par::ErrCache<&txtar::Archive, [byte]> {}

const TEST_SUM_DB_NAME = "localhost.localdev/sumdb"

const TEST_SUM_DB_VERIFIER_KEY = "localhost.localdev/sumdb+00000c67+AcTrnkbUA+TU4heY3hkjiSES/DSQniBqIeQ/YppAUtK6"

const TEST_SUM_DB_SIGNER_KEY = "PRIVATE+KEY+localhost.localdev/sumdb+00000c67+AXu6+oaVaOYuQOFrf1V59JK1owcFlJcHwwXHDfDGxSPk"

let mutable sumdb_ops = sumdb::new_test_server(TEST_SUM_DB_SIGNER_KEY, proxy_go_sum)

let mutable sumdb_server = sumdb::new_server(sumdb_ops)

let sumdb_wrong_ops = sumdb::new_test_server(TEST_SUM_DB_SIGNER_KEY, proxy_go_sum_wrong)

let mutable sumdb_wrong_server = sumdb::new_server(sumdb_wrong_ops)

// proxy_handler serves the Go module proxy protocol.
// See the proxy section of https://research.swtch.com/vgo-module.
function proxy_handler(w: http::ResponseWriter, mutable r: &http::Request) {
    if not strings::has_prefix(r.url.path, "/mod/") {
        http::not_found(w, r)
        return
    }
    let mutable path = r.url.path["/mod/".length()..]
    if strings::has_prefix(path, "invalid/") {
        w.write("invalid" as [byte])
        return
    }
    {
        let j = strings::index(path, "/")
        if j >= 0 {
            let (n, err) = strconv::atoi(path[..<j])
            if err == nil and n >= 200 {
                w.write_header(n)
                return
            }
            if strings::has_prefix(path, "sumdb-") {
                let (n, err) = strconv::atoi(path["sumdb-".length()..<j])
                if err == nil and n >= 200 {
                    if strings::has_prefix(path[j..], "/sumdb/") {
                        w.write_header(n)
                        return
                    }
                    path = path[j + 1..]
                }
            }
        }
    }
    if strings::has_prefix(path, "sumdb-direct/") {
        r.url.path = path["sumdb-direct".length()..]
        sumdb_server.serve_http(w, r)
        return
    }
    if strings::has_prefix(path, "sumdb-wrong/") {
        r.url.path = path["sumdb-wrong".length()..]
        sumdb_wrong_server.serve_http(w, r)
        return
    }
    if strings::has_prefix(path, "sumdb-redirect/") {
        let (redirect, rest, ok) = strings::cut(path["sumdb-redirect".length()..], ":")
        if not ok {
            w.write_header(500)
            return
        }
        if strings::has_prefix(rest, "/lookup/") {
            r.url.path = "/lookup" + redirect
        } else {
            r.url.path = rest
        }
        sumdb_server.serve_http(w, r)
        return
    }
    if strings::has_prefix(path, "redirect/") {
        path = path["redirect/".length()..]
        {
            let j = strings::index(path, "/")
            if j >= 0 {
                let (count, err) = strconv::atoi(path[..<j])
                if err != nil {
                    return
                }
                if count <= 1 {
                    http::redirect(w, r, fmt::sprintf("/mod/%s", path[j + 1..]), 302)
                    return
                }
                http::redirect(w, r, fmt::sprintf("/mod/redirect/%d/%s", count - 1, path[j + 1..]), 302)
                return
            }
        }
    }
    if path == "sumdb/" + TEST_SUM_DB_NAME + "/supported" {
        w.write_header(200)
        return
    }
    {
        let sumdb_prefix = "sumdb/" + TEST_SUM_DB_NAME + "/"
        if strings::has_prefix(path, sumdb_prefix) {
            r.url.path = path[sumdb_prefix.length() - 1..]
            sumdb_server.serve_http(w, r)
            return
        }
    }
    {
        let i = strings::last_index(path, "/@latest")
        if i >= 0 {
            let enc = path[..<i]
            let (mod_path, mutable err) = module_val::unescape_path(enc)
            if err != nil {
                if testing::verbose() {
                    fmt::fprintf(os::stderr, "go proxy_test: %v\n", err)
                }
                http::not_found(w, r)
                return
            }
            let mutable latest_release: string = ""
            let mutable latest_prerelease: string = ""
            let mutable latest_pseudo: string = ""
            for m in mod_list {
                if m.path != mod_path {
                    continue
                }
                if module_val::is_pseudo_version(m.version) and (latest_pseudo == "" or semver::compare(latest_pseudo, m.version) > 0) {
                    latest_pseudo = m.version
                } else if semver::prerelease(m.version) != "" and (latest_prerelease == "" or semver::compare(latest_prerelease, m.version) > 0) {
                    latest_prerelease = m.version
                } else if latest_release == "" or semver::compare(latest_release, m.version) > 0 {
                    latest_release = m.version
                }
            }
            let mutable latest: string = ""
            if latest_release != "" {
                latest = latest_release
            } else if latest_prerelease != "" {
                latest = latest_prerelease
            } else if latest_pseudo != "" {
                latest = latest_pseudo
            } else {
                http::not_found(w, r)
                return
            }
            let mutable enc_vers: string = ""
            (enc_vers, err) = module_val::escape_version(latest)
            if err != nil {
                http::error(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
            path = fmt::sprintf("%s/@v/%s.info", enc, enc_vers)
        }
    }
    let mutable i = strings::index(path, "/@v/")
    if i < 0 {
        http::not_found(w, r)
        return
    }
    let enc = path[..<i]
    let file = path[i + "/@v/".length()..]
    let mutable err: Error = nil
    (path, err) = module_val::unescape_path(enc)
    if err != nil {
        if testing::verbose() {
            fmt::fprintf(os::stderr, "go proxy_test: %v\n", err)
        }
        http::not_found(w, r)
        return
    }
    if file == "list" {
        let mutable found = false
        for m in mod_list {
            if m.path != path {
                continue
            }
            found = true
            if not module_val::is_pseudo_version(m.version) {
                {
                    let err = module_val::check(m.path, m.version)
                    if err == nil {
                        fmt::fprintf(w, "%s\n", m.version)
                    }
                }
            }
        }
        if not found {
            http::not_found(w, r)
        }
        return
    }
    i = strings::last_index(file, ".")
    if i < 0 {
        http::not_found(w, r)
        return
    }
    let enc_vers = file[..<i]
    let ext = file[i + 1..]
    let mutable vers: string = ""
    (vers, err) = module_val::unescape_version(enc_vers)
    if err != nil {
        fmt::fprintf(os::stderr, "go proxy_test: %v\n", err)
        http::not_found(w, r)
        return
    }
    if codehost::all_hex(vers) {
        let mutable best: string = ""
        for m in mod_list {
            if m.path == path and semver::compare(best, m.version) < 0 {
                let mutable hash: string = ""
                if module_val::is_pseudo_version(m.version) {
                    hash = m.version[strings::last_index(m.version, "-") + 1..]
                } else {
                    hash = find_hash(m)
                }
                if strings::has_prefix(hash, vers) or strings::has_prefix(vers, hash) {
                    best = m.version
                }
            }
        }
        if best != "" {
            vers = best
        }
    }
    let mutable a: &txtar::Archive = nil
    (a, err) = read_archive(path, vers)
    if err != nil {
        if testing::verbose() {
            fmt::fprintf(os::stderr, "go proxy: no archive %s %s: %v\n", path, vers, err)
        }
        if errors::is(err, fs::err_not_exist) {
            http::not_found(w, r)
        } else {
            http::error(w, "cannot load archive", 500)
        }
        return
    }
    when ext is {
        "info" | "mod" => {
            let want = "." + ext
            for f in a.files {
                if f.name == want {
                    w.write(f.data)
                    return
                }
            }
        }
        "zip" => {
            let (zip_bytes, err) = zip_cache.do(a, function() -> ([byte], Error) {
                let mutable buf = bytes::Buffer {}
                let mutable z = zip::new_writer(&buf)
                for f in a.files {
                    if f.name == ".info" or f.name == ".mod" or f.name == ".zip" {
                        continue
                    }
                    let mutable zip_name: string = ""
                    if strings::has_prefix(f.name, "/") {
                        zip_name = f.name[1..]
                    } else {
                        zip_name = path + "@" + vers + "/" + f.name
                    }
                    let (zf, err) = z.create(zip_name)
                    if err != nil {
                        return (nil, err)
                    }
                    {
                        let (_, err) = zf.write(f.data)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                }
                {
                    let err = z.close()
                    if err != nil {
                        return (nil, err)
                    }
                }
                return (buf.bytes(), nil)
            })
            if err != nil {
                if testing::verbose() {
                    fmt::fprintf(os::stderr, "go proxy: %v\n", err)
                }
                http::error(w, err.error(), 500)
                return
            }
            w.write(zip_bytes)
            return
        }
    }
    http::not_found(w, r)
}

function find_hash(m: module_val::Version) -> string {
    let (a, err) = read_archive(m.path, m.version)
    if err != nil {
        return ""
    }
    let mutable data: [byte] = nil
    for f in a.files {
        if f.name == ".info" {
            data = f.data
            break
        }
    }
    let mutable info = struct { export short: string } {}
    json::unmarshal(data, &info)
    return info.short
}

let mutable archive_cache = par::Cache<string, &txtar::Archive> {}

let mutable cmd_go_dir

function read_archive(path: string, vers: string) -> (&txtar::Archive, Error) {
    let (enc, mutable err) = module_val::escape_path(path)
    if err != nil {
        return (nil, err)
    }
    let mutable enc_vers: string = ""
    (enc_vers, err) = module_val::escape_version(vers)
    if err != nil {
        return (nil, err)
    }
    let prefix = strings::replace_all(enc, "/", "_")
    let name = filepath::join(cmd_go_dir, "testdata/mod", prefix + "_" + enc_vers + ".txt")
    let a = archive_cache.do(name, function() -> &txtar::Archive {
        let (mutable a, err) = txtar::parse_file(name)
        if err != nil {
            if testing::verbose() or not os::is_not_exist(err) {
                fmt::fprintf(os::stderr, "go proxy: %v\n", err)
            }
            a = nil
        }
        return a
    })
    if a == nil {
        return (nil, fs::err_not_exist)
    }
    return (a, nil)
}

// proxy_go_sum returns the two go.sum lines for path@vers.
function proxy_go_sum(path: string, vers: string) -> ([byte], Error) {
    let (a, mutable err) = read_archive(path, vers)
    if err != nil {
        return (nil, err)
    }
    let mutable names: [string] = nil
    let mutable files = ({string: [byte]})::new()
    let mutable gomod: [byte] = nil
    for f in a.files {
        if strings::has_prefix(f.name, ".") {
            if f.name == ".mod" {
                gomod = f.data
            }
            continue
        }
        let name = path + "@" + vers + "/" + f.name
        names = names.appending(name)
        files[name] = f.data
    }
    let mutable h1: string = ""
    (h1, err) = dirhash::hash1(names, function(name: string) -> (io::ReadCloser, Error) {
        let data = files[name]
        return (io::nop_closer(bytes::new_reader(data)), nil)
    })
    if err != nil {
        return (nil, err)
    }
    let mutable h1mod: string = ""
    (h1mod, err) = dirhash::hash1(["go.mod"], function(_: string) -> (io::ReadCloser, Error) {
        return (io::nop_closer(bytes::new_reader(gomod)), nil)
    })
    if err != nil {
        return (nil, err)
    }
    let data = fmt::sprintf("%s %s %s\n%s %s/go.mod %s\n", path, vers, h1, path, vers, h1mod) as [byte]
    return (data, nil)
}

// proxy_go_sum_wrong returns the wrong lines.
function proxy_go_sum_wrong(path: string, vers: string) -> ([byte], Error) {
    let data = fmt::sprintf("%s %s %s\n%s %s/go.mod %s\n", path, vers, "h1:wrong", path, vers, "h1:wrong") as [byte]
    return (data, nil)
}
