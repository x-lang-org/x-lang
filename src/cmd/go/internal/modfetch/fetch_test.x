// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !js && !wasip1

// Translated from go1.27.5 src/cmd/go/internal/modfetch/fetch_test.go
module modfetch

import bytes
import context
import crypto.fips140
import crypto.mldsa
import crypto.rand
import crypto.sha256
import encoding.base64
import encoding.binary
import errors
import fmt
import internal.testenv
import io.fs
import net.http
import net.http.httptest
import os
import path.filepath
import strings
import sync
import sync.atomic
import testing
import cmd.go.internal.cfg
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/sumdb"
import "golang.org/x/mod/sumdb/dirhash"
import "golang.org/x/mod/sumdb/note"
import "golang.org/x/mod/sumdb/tlog"
import "golang.org/x/mod/zip" as modzip

export function test_unzip_verify(mutable t: &testing::T) {
    let ctx = t.common.context()
    let src = t.common.temp_dir()
    let mod = module_val::Version { path: "example.com/unzip", version: "v1.0.0" }
    {
        let err = os::write_file(filepath::join(src, "go.mod"), "module example.com/unzip\n" as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let zipfile = filepath::join(t.common.temp_dir(), "v1.0.0.zip")
    let (mutable zf, mutable err) = os::create(zipfile)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = modzip::create_from_dir(zf, mod, src)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = zf.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable ziphash: string = ""
    (ziphash, err) = dirhash::hash_zip(zipfile, dirhash::default_hash)
    if err != nil {
        t.common.fatal(err)
    }
    let unzip = function(verify: () -> Error) -> (string, Error) {
        let (dir, err) = new_fetcher().unzip(ctx, mod, zipfile, ziphash, verify)
        if dir != "" {
            t.common.cleanup(function() {
                remove_all(dir)
            })
        }
        return (dir, err)
    }
    let err_verify = errors::new("verify failed")
    let verify_fn_fails = function() -> Error {
        return err_verify
    }
    let verify_fn_passes = function() -> Error {
        return nil
    }
    {
        let (_, err) = unzip(verify_fn_fails)
        if not errors::is(err, err_verify) {
            t.common.fatalf("unzip with empty cache: got %v, want %v", err, err_verify)
        }
    }
    {
        let (_, err) = download_dir(ctx, mod)
        if not errors::is(err, fs::err_not_exist) {
            t.common.fatalf("DownloadDir after failed verify: got %v, want %v", err, fs::err_not_exist)
        }
    }
    {
        let (_, err) = unzip(verify_fn_passes)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, err) = download_dir(ctx, mod)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (ok, err) = have_zip_hash(ctx, mod, ziphash)
        if err != nil or not ok {
            t.common.fatalf("haveZipHash = (%v, %v), want (true, nil)", ok, err)
        }
    }
    {
        let (_, err) = unzip(verify_fn_fails)
        if err != nil {
            t.common.fatalf("unzip with cached copy: got %v, want nil", err)
        }
    }
    {
        let err = write_zip_hash(ctx, mod, "h1:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=")
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, err) = unzip(verify_fn_fails)
        if not errors::is(err, err_verify) {
            t.common.fatalf("unzip with mismatched ziphash: got %v, want %v", err, err_verify)
        }
    }
    {
        let (_, err) = download_dir(ctx, mod)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, err) = unzip(verify_fn_passes)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, err) = download_dir(ctx, mod)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (ok, err) = have_zip_hash(ctx, mod, ziphash)
        if err != nil or not ok {
            t.common.errorf("haveZipHash after re-unpack: got (%v, %v), want (true, nil)", ok, err)
        }
    }
}

export function test_known_gosumdb(mutable t: &testing::T) {
    for (host, keys) in known_gosumdb {
        if keys.length() == 0 {
            t.common.errorf("knownGOSUMDB[%q] has no keys", host)
        }
        for (i, vkey) in keys {
            let (v, err) = note::new_verifier(vkey)
            if err != nil {
                t.common.errorf("knownGOSUMDB[%q][%d]: note.NewVerifier failed: %v", host, i, err)
                continue
            }
            if v.name() != host {
                t.common.errorf("knownGOSUMDB[%q][%d] name = %q, want %q", host, i, v.name(), host)
            }
        }
    }
}

// MultiSignServer wraps sumdb.TestServer to sign tree heads with a
// configurable list of note signers. Changing sumdb.TestServer requires a
// proposal, so we do this for now.
// TODO: support multiple signers in sumdb.TestServer.
struct MultiSignServer {
    export test_server: &sumdb::TestServer,
    url: string,
    requests: atomic::Int64,
    mu: sync::Mutex,
    signers: [note::Signer],
}

export function (self_recv: MultiSignServer).lookup(ctx: context::Context, m: module_val::Version) -> (int64, Error) {
    return self_recv.test_server.lookup(ctx, m)
}

export function (self_recv: MultiSignServer).read_records(ctx: context::Context, id: int64, n: int64) -> ([[byte]], Error) {
    return self_recv.test_server.read_records(ctx, id, n)
}

export function (self_recv: MultiSignServer).read_tile_data(ctx: context::Context, t: tlog::Tile) -> ([byte], Error) {
    return self_recv.test_server.read_tile_data(ctx, t)
}

export function (mutable s: &MultiSignServer).signed(ctx: context::Context) -> ([byte], Error) {
    let (msg, err) = s.test_server.signed(ctx)
    if err != nil {
        return (nil, err)
    }
    let (text, _, _) = bytes::cut(msg, "\n\n" as [byte])
    s.mu.lock()
    defer s.mu.unlock()
    return note::sign(&note::Note { text: (text as string) + "\n" }, s.signers...)
}

function (mutable s: &MultiSignServer).set_signers(signers: [note::Signer]...) {
    s.mu.lock()
    defer s.mu.unlock()
    s.signers = signers
}

// must_mldsa44_test_key generates an ML-DSA-44 note signer/verifier key pair
// (note.GenerateKey only supports Ed25519).
function must_mldsa44_test_key(mutable t: &testing::T, name: string) -> (string, string) {
    let mutable skey: string = ""
    let mutable vkey: string = ""
    t.common.helper()
    const ALG_MLDSA44 = 6
    let (mutable priv, err) = mldsa::generate_key(mldsa::mldsa44())
    if err != nil {
        t.common.fatal(err)
    }
    let pub = [ALG_MLDSA44].extend(priv.public_key().bytes())
    let seed = [ALG_MLDSA44].extend(priv.bytes())
    let h = sha256::new()
    fmt::fprintf(h, "%s\n", name)
    h.write(pub)
    let hash = binary::big_endian.uint32(h.sum(nil))
    skey = fmt::sprintf("PRIVATE+KEY+%s+%08x+%s", name, hash, base64::std_encoding.encode_to_string(seed))
    vkey = fmt::sprintf("%s+%08x+%s", name, hash, base64::std_encoding.encode_to_string(pub))
    return (skey, vkey)
}

export function test_sum_db_key_transition(mutable t: &testing::T) {
    if strings::has_prefix(fips140::version(), "v1.0.") {
        t.common.skipf("ML-DSA-44 is unavailable for GOFIPS140=%s", fips140::version())
    }
    const NAME = "sum.example.com"
    let must_key_pair = function(skey: string, vkey: string) -> (note::Signer, note::Verifier) {
        t.common.helper()
        let (s, mutable err) = note::new_signer(skey)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable v: note::Verifier = nil
        (v, err) = note::new_verifier(vkey)
        if err != nil {
            t.common.fatal(err)
        }
        return (s, v)
    }
    let (ed_s_key, ed_v_key, err) = note::generate_key(rand::reader, NAME)
    if err != nil {
        t.common.fatal(err)
    }
    let (ed_signer, ed_verifier) = must_key_pair(ed_s_key, ed_v_key)
    let (ml_s_key, ml_v_key) = must_mldsa44_test_key(t, NAME)
    let (ml_signer, ml_verifier) = must_key_pair(ml_s_key, ml_v_key)
    let ed_keys = [ed_v_key]
    let hybrid_keys = [ml_v_key, ed_v_key]
    let both_verifiers = note::verifier_list(ed_verifier, ml_verifier)
    let mod_a = module_val::Version { path: "example.com/a", version: "v1.0.0" }
    let mod_b = module_val::Version { path: "example.com/b", version: "v1.0.0" }
    let records = { mod_a: "example.com/a v1.0.0 h1:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa=\nexample.com/a v1.0.0/go.mod h1:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb=\n", mod_b: "example.com/b v1.0.0 h1:ccccccccccccccccccccccccccccccccccccccccccc=\nexample.com/b v1.0.0/go.mod h1:ddddddddddddddddddddddddddddddddddddddddddd=\n" }
    let prev_gosumdb = cfg::gosumdb
    t.common.cleanup(function() {
        known_gosumdb.remove(NAME)
        cfg::gosumdb = prev_gosumdb
        db_once = sync::Once {}
    })
    let latest_path = filepath::join(cfg::sumdb_dir, NAME, "latest")
    let cache_dir = filepath::join(cfg::gomodcache, "cache/download/sumdb", NAME)
    let clear_cache = function(mutable t: &testing::T) {
        t.common.helper()
        for dir in [filepath::dir(latest_path), cache_dir] {
            {
                let err = os::remove_all(dir)
                if err != nil {
                    t.common.fatal(err)
                }
            }
        }
    }
    let new_server = function(mutable t: &testing::T, recs: {module_val::Version: string}, signers: [note::Signer]...) -> &MultiSignServer {
        t.common.helper()
        let mutable ops = &MultiSignServer { test_server: sumdb::new_test_server(ed_s_key, function(path: string, vers: string) -> ([byte], Error) {
            let (rec, ok) = recs[module_val::Version { path: path, version: vers }]
            if not ok {
                return (nil, fs::err_not_exist)
            }
            return (rec as [byte], nil)
        }), signers: signers }
        let mutable h = sumdb::new_server(ops)
        let srv = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
            ops.requests.add(1)
            h.serve_http(w, r)
        } as http::HandlerFunc)
        t.common.cleanup(srv.close)
        ops.url = srv.url
        return ops
    }
    let lookup = function(srv: &MultiSignServer, keys: [string], mod: module_val::Version) -> (string, [string], Error) {
        known_gosumdb[NAME] = keys
        cfg::gosumdb = NAME + " " + srv.url
        db_once = sync::Once {}
        return lookup_sum_db(mod)
    }
    let must_lookup = function(mutable t: &testing::T, srv: &MultiSignServer, keys: [string], mod: module_val::Version) {
        t.common.helper()
        {
            let (_, _, err) = lookup(srv, keys, mod)
            if err != nil {
                t.common.fatalf("lookupSumDB(%v) = %v, want nil", mod, err)
            }
        }
    }
    let verify_dual_signed = function(mutable t: &testing::T, msg: [byte]) {
        t.common.helper()
        let (n, err) = note::open(msg, both_verifiers)
        if err != nil {
            t.common.fatalf("note.Open: %v", err)
        }
        if n.sigs.length() != 2 {
            t.common.errorf("verified %d signatures, want 2", n.sigs.length())
        }
    }
    t.run("fresh_lookup", function(mutable t: &testing::T) {
        clear_cache(t)
        let mutable srv = new_server(t, records, ed_signer, ml_signer)
        let (dbname, lines, mutable err) = lookup(srv, hybrid_keys, mod_a)
        if err != nil {
            t.common.fatalf("lookupSumDB(%v) = %v, want nil", mod_a, err)
        }
        if dbname != NAME {
            t.common.fatalf("dbname = %q, want %q", dbname, NAME)
        }
        if lines.length() != 1 or not strings::has_prefix(lines[0], "example.com/a v1.0.0 h1:") {
            t.common.fatalf("lines = %v, want example.com/a hash", lines)
        }
        {
            let got = srv.requests.swap(0)
            if got != 2 {
                t.common.errorf("remote requests = %d, want 2", got)
            }
        }
        let mutable latest_data: [byte] = nil
        (latest_data, err) = os::read_file(latest_path)
        if err != nil {
            t.common.fatal(err)
        }
        verify_dual_signed(t, latest_data)
        must_lookup(t, srv, hybrid_keys, mod_a)
        {
            let got = srv.requests.swap(0)
            if got != 0 {
                t.common.errorf("remote requests on cache hit = %d, want 0", got)
            }
        }
    })
    t.run("reject_incomplete_remote", function(mutable t: &testing::T) {
        for tc in [struct { name: string, signers: [note::Signer], failed_key: note::Verifier } { name: "ed25519_only", signers: [ed_signer], failed_key: ml_verifier }, struct { name: string, signers: [note::Signer], failed_key: note::Verifier } { name: "mldsa_only", signers: [ml_signer], failed_key: ed_verifier }] {
            t.run(tc.name, function(mutable t: &testing::T) {
                clear_cache(t)
                let mutable srv = new_server(t, records, tc.signers...)
                let want_key = fmt::sprintf("using key %s+%08x", tc.failed_key.name(), tc.failed_key.key_hash())
                {
                    let (_, _, err) = lookup(srv, hybrid_keys, mod_a)
                    if err == nil or not strings::contains(err.error(), want_key) or not strings::contains(err.error(), "reading tree note") {
                        t.common.fatalf("lookupSumDB(%v) = %v, want error mentioning %q and reading tree note", mod_a, err, want_key)
                    }
                }
                {
                    let (_, err) = os::stat(cache_dir)
                    if not errors::is(err, fs::err_not_exist) {
                        t.common.errorf("modcache dir exists after failure (err=%v), want not exist", err)
                    }
                }
                {
                    let (_, err) = os::stat(latest_path)
                    if not errors::is(err, fs::err_not_exist) {
                        t.common.errorf("/latest exists after failure (err=%v), want not exist", err)
                    }
                }
                srv.set_signers(ed_signer, ml_signer)
                must_lookup(t, srv, hybrid_keys, mod_a)
            })
        }
    })
    t.run("upgrade_legacy_latest", function(mutable t: &testing::T) {
        clear_cache(t)
        let mutable srv = new_server(t, records, ed_signer)
        must_lookup(t, srv, ed_keys, mod_a)
        srv.set_signers(ed_signer, ml_signer)
        srv.requests.store(0)
        must_lookup(t, srv, hybrid_keys, mod_b)
        {
            let got = srv.requests.swap(0)
            if got != 2 {
                t.common.errorf("remote requests on upgrade = %d, want 2", got)
            }
        }
        let (latest_data, err) = os::read_file(latest_path)
        if err != nil {
            t.common.fatal(err)
        }
        verify_dual_signed(t, latest_data)
        must_lookup(t, srv, ed_keys, mod_b)
        {
            let got = srv.requests.swap(0)
            if got != 0 {
                t.common.errorf("remote requests from older toolchain = %d, want 0", got)
            }
        }
    })
    t.run("refresh_legacy_cached_lookup", function(mutable t: &testing::T) {
        clear_cache(t)
        let mutable srv = new_server(t, records, ed_signer)
        must_lookup(t, srv, ed_keys, mod_a)
        srv.set_signers(ed_signer, ml_signer)
        srv.requests.store(0)
        must_lookup(t, srv, hybrid_keys, mod_a)
        {
            let got = srv.requests.swap(0)
            if got != 1 {
                t.common.errorf("remote requests on stale cache refresh = %d, want 1", got)
            }
        }
        let (updated, mutable err) = os::read_file(filepath::join(cache_dir, "lookup/example.com/a@v1.0.0"))
        if err != nil {
            t.common.fatal(err)
        }
        let mutable tree_msg: [byte] = nil
        (_, _, tree_msg, err) = tlog::parse_record(updated)
        if err != nil {
            t.common.fatal(err)
        }
        verify_dual_signed(t, tree_msg)
        must_lookup(t, srv, hybrid_keys, mod_a)
        {
            let got = srv.requests.swap(0)
            if got != 0 {
                t.common.errorf("remote requests on cache hit = %d, want 0", got)
            }
        }
    })
    t.run("detect_forked_latest", function(mutable t: &testing::T) {
        let forked_records = { mod_a: "example.com/a v1.0.0 h1:zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz=\n" }
        for tc in [struct { name: string, seed_signers: [note::Signer], seed_keys: [string] } { name: "legacy_ed25519", seed_signers: [ed_signer], seed_keys: ed_keys }, struct { name: string, seed_signers: [note::Signer], seed_keys: [string] } { name: "dual_signed", seed_signers: [ed_signer, ml_signer], seed_keys: hybrid_keys }] {
            t.run(tc.name, function(mutable t: &testing::T) {
                if os::getenv("GO_TEST_SUMDB_FORK") == "" {
                    let tmp = t.common.temp_dir()
                    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^" + t.common.name() + "$")
                    cmd.env = cmd.environ().appending_all(["GO_TEST_SUMDB_FORK=1", "TMPDIR=" + tmp, "TMP=" + tmp])
                    {
                        let (out, err) = cmd.combined_output()
                        if err == nil or not bytes::contains(out, "SECURITY ERROR" as [byte]) {
                            t.common.fatalf("lookup after fork: err = %v, want exit with SECURITY ERROR\n%s", err, out)
                        }
                    }
                    return
                }
                clear_cache(t)
                let forked = new_server(t, forked_records, tc.seed_signers...)
                must_lookup(t, forked, tc.seed_keys, mod_a)
                let mutable honest = new_server(t, records, ed_signer, ml_signer)
                {
                    let (_, err) = honest.test_server.lookup(t.common.context(), mod_a)
                    if err != nil {
                        t.common.fatal(err)
                    }
                }
                lookup(honest, hybrid_keys, mod_b)
            })
        }
    })
    t.run("corrupted_latest", function(mutable t: &testing::T) {
        clear_cache(t)
        let mutable srv = new_server(t, records, ed_signer, ml_signer)
        {
            let err = os::mkdir_all(filepath::dir(latest_path), 0o777)
            if err != nil {
                t.common.fatal(err)
            }
        }
        const CORRUPT = "not a valid signed tree head\n"
        {
            let err = os::write_file(latest_path, CORRUPT as [byte], 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            let (_, _, err) = lookup(srv, hybrid_keys, mod_a)
            if err == nil or not strings::contains(err.error(), "reading tree note") {
                t.common.fatalf("lookupSumDB(%v) = %v, want note verification error", mod_a, err)
            }
        }
        {
            let got = srv.requests.load()
            if got != 0 {
                t.common.errorf("remote requests = %d, want 0", got)
            }
        }
        let (got, err) = os::read_file(latest_path)
        if err != nil {
            t.common.fatal(err)
        }
        if got as string != CORRUPT {
            t.common.errorf("corrupted /latest was overwritten: got %q, want %q", got, CORRUPT)
        }
    })
}
