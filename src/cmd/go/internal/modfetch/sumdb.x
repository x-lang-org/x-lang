// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Go checksum database lookup
//go:build !cmd_go_bootstrap

// Translated from go1.27.5 src/cmd/go/internal/modfetch/sumdb.go
module modfetch

import bytes
import errors
import fmt
import io
import io.fs
import net.url
import os
import path.filepath
import slices
import strings
import sync
import time
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.lockedfile
import cmd.go.internal.web
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/sumdb"
import "golang.org/x/mod/sumdb/note"
import "golang.org/x/mod/sumdb/tlog"

// use_sum_db reports whether to use the Go checksum database for the given module.
function use_sum_db(mod: module_val::Version) -> boolean {
    if mod.path == "golang.org/toolchain" {
        let mutable must = true
        if strings::has_prefix(cfg::goproxy, "file://") and not strings::contains_any(cfg::goproxy, ",|") {
            must = false
        }
        if strings::contains(os::getenv("GIT_HTTP_USER_AGENT"), "proxy.golang.org") {
            must = false
        }
        if must {
            return true
        }
    }
    return cfg::gosumdb != "off" and not module_val::match_prefix_patterns(cfg::gonosumdb, mod.path)
}

// lookup_sum_db returns the Go checksum database's go.sum lines for the given module,
// along with the name of the database.
function lookup_sum_db(mod: module_val::Version) -> (string, [string], Error) {
    let mutable lines: [string] = nil
    db_once.do(function() {
        (db_name, dbs, db_err) = db_dial()
    })
    if db_err != nil {
        return ("", nil, db_err)
    }
    if dbs.length() == 0 {
        return (db_name, nil, fmt::errorf("no checksum database verifiers for %s", db_name))
    }
    for (i, db) in dbs {
        let (l, err) = db.client.lookup(mod.path, mod.version)
        if err != nil {
            if dbs.length() > 1 {
                return (db_name, nil, fmt::errorf("using key %s: %w", db.key_id, err))
            }
            return (db_name, nil, err)
        }
        if i == 0 {
            lines = l
            continue
        }
        if not slices::equal(lines, l) {
            return (db_name, nil, fmt::errorf("inconsistent checksum database responses for %s@%s", mod.path, mod.version))
        }
    }
    return (db_name, lines, nil)
}

let mutable db_once = sync::Once {}

let mutable db_name: string = ""

let mutable dbs: [&DbClient] = nil

let mutable db_err: Error = nil

function db_dial() -> (string, [&DbClient], Error) {
    let mutable dbs: [&DbClient] = nil
    let mutable err: Error = nil
    let mutable gosumdb = cfg::gosumdb
    if gosumdb == "sum.golang.google.cn" {
        gosumdb = "sum.golang.org https://sum.golang.google.cn"
    }
    if gosumdb == "off" {
        return ("", nil, fmt::errorf("checksum database disabled by GOSUMDB=off"))
    }
    let fields = strings::fields(gosumdb)
    if fields.length() == 0 {
        return ("", nil, fmt::errorf("missing GOSUMDB"))
    }
    if fields.length() > 2 {
        return ("", nil, fmt::errorf("invalid GOSUMDB: too many fields"))
    }
    let (mutable keys, ok) = known_gosumdb[fields[0]]
    if not ok {
        keys = [fields[0]]
    }
    let mutable vkey: note::Verifier = nil
    (vkey, err) = note::new_verifier(keys[keys.length() - 1])
    if err != nil {
        return ("", nil, fmt::errorf("invalid GOSUMDB: %v", err))
    }
    let name = vkey.name()
    let mutable direct: &url::URL = nil
    (direct, err) = url::parse("https://" + name)
    if err != nil or strings::has_suffix(name, "/") or *direct != url::URL { scheme: "https", host: direct.host, path: direct.path, raw_path: direct.raw_path } or direct.raw_path != "" or direct.host == "" {
        return ("", nil, fmt::errorf("invalid sumdb name (must be host[/path]): %s %+v", name, *direct))
    }
    let mutable base: &url::URL = nil
    if fields.length() >= 2 {
        let (u, err) = url::parse(fields[1])
        if err != nil {
            return ("", nil, fmt::errorf("invalid GOSUMDB URL: %v", err))
        }
        base = u
    }
    (dbs, err) = new_db_clients(&DbBase { name: name, direct: direct, base: base }, keys)
    if err != nil {
        return ("", nil, err)
    }
    return (name, dbs, nil)
}

// new_db_clients returns one dbClient per key in keys, in sequential
// verification order (newest to oldest). Clients for newer keys must run first
// so they can potentially refresh stale cached /lookup/ responses that do not
// include all the signatures. This avoids duplicative HTTP calls to SumDB.
// TODO: GOSUMDB env variable currently does not support specifying multiple
// keys. Adding support for this seems reasonable.
function new_db_clients(shared: &DbBase, keys: [string]) -> ([&DbClient], Error) {
    let mutable clients = ([&DbClient])::with_length(keys.length())
    for (i, k) in keys {
        let (v, err) = note::new_verifier(k)
        if err != nil {
            return (nil, fmt::errorf("invalid GOSUMDB: %v", err))
        }
        let mutable c = &DbClient {
            db_base: shared,
            key: k,
            key_id: fmt::sprintf("%s+%08x", v.name(), v.key_hash()),
            verifiers: note::verifier_list(v),
            is_oldest_key: i == keys.length() - 1,
        }
        c.client = sumdb::new_client(c)
        clients[i] = c
    }
    return (clients, nil)
}

// DbBase holds state shared across dbClients for the same database, such as
// proxy probing (/supported) and in-memory caching of freshly fetched
// responses between clients.
struct DbBase {
    name: string,
    direct: &url::URL,
    once: sync::Once,
    base: &url::URL,
    base_err: Error,
    remote_cache: sync::Map,
}

struct DbClient {
    export client: &sumdb::Client,
    db_base: &DbBase,
    key: string,
    key_id: string,
    verifiers: note::Verifiers,
    is_oldest_key: boolean,
}

export function (self_recv: DbClient).lookup(path: string, vers: string) -> ([string], Error) {
    return self_recv.client.lookup(path, vers)
}

export function (self_recv: DbClient).set_gonosumdb(list: string) {
    self_recv.client.set_gonosumdb(list)
}

export function (self_recv: DbClient).set_tile_height(height: integer) {
    self_recv.client.set_tile_height(height)
}

function (self_recv: DbClient).init_base() {
    self_recv.db_base.init_base()
}

export function (mutable c: &DbClient).read_remote(path: string) -> ([byte], Error) {
    {
        let (v, ok) = c.db_base.remote_cache.load(c.db_base.name + path)
        if ok {
            return (assert_as<[byte]>(v), nil)
        }
    }
    c.db_base.once.do(c.db_base.init_base)
    if c.db_base.base_err != nil {
        return (nil, c.db_base.base_err)
    }
    let mutable data: [byte] = nil
    let start = time::now()
    let mutable targ = web::join(c.db_base.base, path)
    let mutable err: Error = nil
    (data, err) = web::get_bytes(targ)
    if false {
        fmt::fprintf(os::stderr, "%.3fs %s\n", time::since(start).seconds(), targ.redacted())
    }
    return (data, err)
}

// DbBase.init_base determines the base URL for connecting to the database.
// Determining the URL requires sending network traffic to proxies,
// so this work is delayed until we need to download something from
// the database. If everything we need is in the local cache and
// c.ReadRemote is never called, we will never do this work.
function (mutable c: &DbBase).init_base() {
    if c.base != nil {
        return
    }
    let err = try_proxies(function(proxy: string) -> Error {
        when proxy is {
            "noproxy" => {
                return err_use_proxy
            }
            "direct" | "off" => {
                return err_proxy_off
            }
            _ => {
                let (proxy_url, err) = url::parse(proxy)
                if err != nil {
                    return err
                }
                {
                    let (_, err) = web::get_bytes(web::join(proxy_url, "sumdb/" + c.name + "/supported"))
                    if err != nil {
                        return err
                    }
                }
                c.base = web::join(proxy_url, "sumdb/" + c.name)
                return nil
            }
        }
    })
    if errors::is(err, fs::err_not_exist) {
        c.base = c.direct
    } else if err != nil {
        c.base_err = err
    }
}

// DbClient.read_config reads the key from c.key
// and otherwise reads the config (a latest tree head) from GOPATH/pkg/sumdb/<file>.
export function (mutable c: &DbClient).read_config(file: string) -> ([byte], Error) {
    let mutable data: [byte] = nil
    let mutable err: Error = nil
    if file == "key" {
        return (c.key as [byte], nil)
    }
    if cfg::sumdb_dir == "" {
        return (nil, fmt::errorf("could not locate sumdb file: missing $GOPATH: %s", cfg::go_path_error))
    }
    let targ = filepath::join(cfg::sumdb_dir, file)
    (data, err) = lockedfile::read(targ)
    if errors::is(err, fs::err_not_exist) {
        return ([], nil)
    }
    if err == nil and not c.is_oldest_key and c.missing_tree_note_sig(data) {
        return ([], nil)
    }
    return (data, err)
}

// DbClient.write_config rewrites the latest tree head.
export function (c: &DbClient).write_config(file: string, old: [byte], new: [byte]) -> Error {
    if file == "key" {
        return fmt::errorf("cannot write key")
    }
    if not c.is_oldest_key {
        return nil
    }
    if cfg::sumdb_dir == "" {
        return fmt::errorf("could not locate sumdb file: missing $GOPATH: %s", cfg::go_path_error)
    }
    let targ = filepath::join(cfg::sumdb_dir, file)
    os::mkdir_all(filepath::dir(targ), 0o777)
    let (mutable f, mutable err) = lockedfile::edit(targ)
    if err != nil {
        return err
    }
    defer f.close()
    let mutable data: [byte] = nil
    (data, err) = io::read_all(f)
    if err != nil {
        return err
    }
    if data.length() > 0 and not bytes::equal(data, old) {
        return sumdb::err_write_conflict
    }
    {
        let (_, err) = f.os_file.file.seek(0, 0)
        if err != nil {
            return err
        }
    }
    {
        let err = f.os_file.file.truncate(0)
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = f.os_file.file.write(new)
        if err != nil {
            return err
        }
    }
    return f.close()
}

// DbClient.read_cache reads cached lookups or tiles from
// GOPATH/pkg/mod/cache/download/sumdb,
// which will be deleted by "go clean -modcache".
export function (mutable c: &DbClient).read_cache(file: string) -> ([byte], Error) {
    let targ = filepath::join(cfg::gomodcache, "cache/download/sumdb", file)
    {
        let (_, ok) = c.db_base.remote_cache.load(file)
        if ok {
            return (nil, &fs::PathError { op: "read", path: targ, err: fs::err_not_exist })
        }
    }
    let (data, mutable err) = lockedfile::read(targ)
    if err == nil and data.length() == 0 {
        err = &fs::PathError { op: "read", path: targ, err: fs::err_not_exist }
    }
    if err == nil and not c.is_oldest_key and strings::has_prefix(file, c.db_base.name + "/lookup/") {
        {
            let (_, _, tree_msg, err) = tlog::parse_record(data)
            if err == nil and c.missing_tree_note_sig(tree_msg) {
                return (nil, &fs::PathError { op: "read", path: targ, err: fs::err_not_exist })
            }
        }
    }
    return (data, err)
}

// DbClient.missing_tree_note_sig reports whether msg is a syntactically valid note
// that has no signature from c.key.
function (c: &DbClient).missing_tree_note_sig(msg: [byte]) -> boolean {
    let (_, err) = note::open(msg, c.verifiers)
    let (_, ok) = errors::as_type<&note::UnverifiedNoteError>(err)
    return ok
}

// DbClient.write_cache updates cached lookups or tiles.
export function (mutable c: &DbClient).write_cache(file: string, data: [byte]) {
    if not c.is_oldest_key {
        c.db_base.remote_cache.store(file, data)
        return
    }
    let targ = filepath::join(cfg::gomodcache, "cache/download/sumdb", file)
    os::mkdir_all(filepath::dir(targ), 0o777)
    lockedfile::write(targ, bytes::new_reader(data), 0o666)
    c.db_base.remote_cache.delete(file)
}

export function (&DbClient).log(msg: string) {
}

export function (&DbClient).security_error(msg: string) {
    base::fatalf("%s", msg)
}
