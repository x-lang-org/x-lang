// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modfetch/fetch.go
module modfetch

import archive.zip
import bytes
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.fsys
import cmd.go.internal.gover
import cmd.go.internal.lockedfile
import cmd.go.internal.str
import cmd.go.internal.trace
import cmd.internal.par
import cmd.internal.robustio
import context
import crypto.sha256
import encoding.base64
import errors
import fmt
import io
import io.fs
import os
import path.filepath
import sort
import strings
import sync
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/sumdb/dirhash"
import "golang.org/x/mod/zip" as modzip

export let err_toolchain = errors::new("internal error: invalid operation on toolchain module")

export let err_fips140 = errors::new("golang.org/fips140 is bundled with the Go distribution and cannot be downloaded")

// Fetcher.download downloads the specific module version to the
// local download cache and returns the name of the directory
// corresponding to the root of the module's file tree.
export function (mutable f: &Fetcher).download(ctx: context::Context, mod: module_val::Version) -> (string, Error) {
    if gover::is_toolchain(mod.path) {
        return ("", err_toolchain)
    }
    if mod.path == "golang.org/fips140" {
        return ("", err_fips140)
    }
    {
        let err = check_cache_dir(ctx)
        if err != nil {
            base::fatal(err)
        }
    }
    return f.download_cache.do(mod, function() -> (string, Error) {
        let (dir, err) = f.download_inner(ctx, mod)
        if err != nil {
            return ("", err)
        }
        f.check_mod(ctx, mod)
        {
            let (data, err) = os::read_file(filepath::join(dir, "go.mod"))
            if err == nil {
                let go_version = gover::go_mod_lookup(data, "go")
                if gover::compare(go_version, gover::local()) > 0 {
                    return ("", &gover::TooNewError { what: mod.string(), go_version: go_version })
                }
            } else if not errors::is(err, fs::err_not_exist) {
                return ("", err)
            }
        }
        return (dir, nil)
    })
}

// Fetcher.unzip is like Download but for GOFIPS140 zip files which ship with
// the Go distribution itself.
// Unzip performs a check like the go.sum check for downloaded modules:
// A cached copy of mod is used only if the module cache records ziphash
// as its module zip hash. As with go.sum, this rejects a cached copy
// that was populated from some other source; it does not detect
// modifications made to the module cache directory itself.
// Otherwise, any existing copy is discarded, zipfile is unpacked
// again, and ziphash is stamped upon success.
// If verify is non-nil, it is called before zipfile is unpacked.
// Unzip does not call verify when it returns a cached copy.
// If verify returns an error, the module cache is left untouched and
// Unzip returns that error.
// ziphash must be non-empty.
export function (mutable f: &Fetcher).unzip(ctx: context::Context, mod: module_val::Version, zipfile: string, ziphash: string, verify: () -> Error) -> (string, Error) {
    let mutable dir: string = ""
    let mutable err: Error = nil
    if ziphash == "" {
        return ("", module_val::version_error(mod, errors::new("internal error: Unzip called with empty module zip hash")))
    }
    {
        let err = check_cache_dir(ctx)
        if err != nil {
            base::fatal(err)
        }
    }
    return f.download_cache.do(mod, function() -> (string, Error) {
        let (ctx, mutable span) = trace::start_span(ctx, "modfetch.Unzip " + mod.string())
        defer span.done()
        (dir, err) = download_dir(ctx, mod)
        if err == nil {
            let (ok, err) = have_zip_hash(ctx, mod, ziphash)
            if err != nil {
                return ("", err)
            }
            if ok {
                return (dir, nil)
            }
        } else if dir == "" or not errors::is(err, fs::err_not_exist) {
            return ("", err)
        }
        return unzip(ctx, mod, zipfile, ziphash, verify)
    })
}

function have_zip_hash(ctx: context::Context, mod: module_val::Version, ziphash: string) -> (boolean, Error) {
    let (path, mutable err) = cache_path(ctx, mod, "ziphash")
    if err != nil {
        return (false, err)
    }
    let mutable data: [byte] = nil
    (data, err) = lockedfile::read(path)
    if errors::is(err, fs::err_not_exist) {
        return (false, nil)
    }
    if err != nil {
        return (false, err)
    }
    return (strings::trim_space(data as string) == ziphash, nil)
}

function write_zip_hash(ctx: context::Context, mod: module_val::Version, ziphash: string) -> Error {
    let (path, err) = cache_path(ctx, mod, "ziphash")
    if err != nil {
        return err
    }
    {
        let err = os::mkdir_all(filepath::dir(path), 0o777)
        if err != nil {
            return err
        }
    }
    return lockedfile::write(path, strings::new_reader(ziphash), 0o666)
}

function (mutable f: &Fetcher).download_inner(mutable ctx: context::Context, mod: module_val::Version) -> (string, Error) {
    let mutable dir: string = ""
    let mutable err: Error = nil
    let mutable span: &trace::Span = nil
    (ctx, span) = trace::start_span(ctx, "modfetch.download " + mod.string())
    defer span.done()
    (dir, err) = download_dir(ctx, mod)
    if err == nil {
        return (dir, nil)
    } else if dir == "" or not errors::is(err, fs::err_not_exist) {
        return ("", err)
    }
    let mutable zipfile: string = ""
    (zipfile, err) = f.download_zip(ctx, mod)
    if err != nil {
        return ("", err)
    }
    return unzip(ctx, mod, zipfile, "", nil)
}

// unzip extracts zipfile into the module cache directory for mod,
// unless a complete copy is already there (and, if ziphash is non-empty,
// the module cache records ziphash for it).
// If verify is non-nil, it is called once the decision to extract has
// been made, before any existing copy is discarded.
function unzip(mutable ctx: context::Context, mod: module_val::Version, zipfile: string, ziphash: string, verify: () -> Error) -> (string, Error) {
    let mutable dir: string = ""
    let mutable err: Error = nil
    let mutable unlock: () -> unit = nil
    (unlock, err) = lock_version(ctx, mod)
    if err != nil {
        return ("", err)
    }
    defer unlock()
    let mutable span: &trace::Span = nil
    (ctx, span) = trace::start_span(ctx, "unzip " + zipfile)
    defer span.done()
    let mutable dir_err: Error = nil
    (dir, dir_err) = download_dir(ctx, mod)
    if dir_err == nil {
        if ziphash == "" {
            return (dir, nil)
        }
        let (ok, err) = have_zip_hash(ctx, mod, ziphash)
        if err != nil {
            return ("", err)
        }
        if ok {
            return (dir, nil)
        }
        dir_err = &DownloadDirPartialError { dir: dir, err: errors::new("ziphash file does not match") }
    }
    let (_, dir_exists) = try_as<&DownloadDirPartialError>(dir_err)
    if verify != nil {
        {
            let err = verify()
            if err != nil {
                return ("", err)
            }
        }
    }
    let parent_dir = filepath::dir(dir)
    let tmp_prefix = filepath::base(dir) + ".tmp-"
    {
        let (old, err) = filepath::glob(filepath::join(str::quote_glob(parent_dir), str::quote_glob(tmp_prefix) + "*"))
        if err == nil {
            for path in old {
                remove_all(path)
            }
        }
    }
    if dir_exists {
        {
            let err = remove_all(dir)
            if err != nil {
                return ("", err)
            }
        }
    }
    if ziphash != "" {
        let (hash_path, err) = cache_path(ctx, mod, "ziphash")
        if err != nil {
            return ("", err)
        }
        {
            let err = robustio::remove_all(hash_path)
            if err != nil {
                return ("", err)
            }
        }
    }
    let mutable partial_path: string = ""
    (partial_path, err) = cache_path(ctx, mod, "partial")
    if err != nil {
        return ("", err)
    }
    {
        let err = os::mkdir_all(parent_dir, 0o777)
        if err != nil {
            return ("", err)
        }
    }
    {
        let err = os::write_file(partial_path, nil, 0o666)
        if err != nil {
            return ("", err)
        }
    }
    {
        let err = modzip::unzip(dir, mod, zipfile)
        if err != nil {
            fmt::fprintf(os::stderr, "-> %s\n", err)
            {
                let rm_err = remove_all(dir)
                if rm_err == nil {
                    os::remove(partial_path)
                }
            }
            return ("", err)
        }
    }
    {
        let err = os::remove(partial_path)
        if err != nil {
            return ("", err)
        }
    }
    if ziphash != "" {
        {
            let err = write_zip_hash(ctx, mod, ziphash)
            if err != nil {
                return ("", err)
            }
        }
    }
    if not cfg::mod_cache_rw {
        make_dirs_read_only(dir)
    }
    return (dir, nil)
}

let mutable download_zip_cache = par::ErrCache<module_val::Version, string> {}

// Fetcher.download_zip downloads the specific module version to the
// local zip cache and returns the name of the zip file.
export function (mutable f: &Fetcher).download_zip(ctx: context::Context, mod: module_val::Version) -> (string, Error) {
    if mod.path == "golang.org/fips140" {
        return ("", err_fips140)
    }
    return download_zip_cache.do(mod, function() -> (string, Error) {
        let (zipfile, mutable err) = cache_path(ctx, mod, "zip")
        if err != nil {
            return ("", err)
        }
        let ziphashfile = zipfile + "hash"
        {
            let (_, err) = os::stat(zipfile)
            if err == nil {
                {
                    let (_, err) = os::stat(ziphashfile)
                    if err == nil {
                        if not have_sum(f, mod) {
                            f.check_mod(ctx, mod)
                        }
                        return (zipfile, nil)
                    }
                }
            }
        }
        if cfg::cmd_name != "mod download" {
            let mutable vers = mod.version
            if mod.path == "golang.org/toolchain" {
                (_, vers, _) = strings::cut(vers, "-")
                {
                    let i = strings::last_index(vers, ".")
                    if i >= 0 {
                        let (goos, goarch, _) = strings::cut(vers[i + 1..], "-")
                        vers = vers[..<i] + " (" + goos + "/" + goarch + ")"
                    }
                }
                fmt::fprintf(os::stderr, "go: downloading %s\n", vers)
            } else {
                fmt::fprintf(os::stderr, "go: downloading %s %s\n", mod.path, vers)
            }
        }
        let mutable unlock: () -> unit = nil
        (unlock, err) = lock_version(ctx, mod)
        if err != nil {
            return ("", err)
        }
        defer unlock()
        {
            let err = f.download_zip_inner(ctx, mod, zipfile)
            if err != nil {
                return ("", err)
            }
        }
        return (zipfile, nil)
    })
}

function (mutable f: &Fetcher).download_zip_inner(mutable ctx: context::Context, mod: module_val::Version, zipfile: string) -> Error {
    let mutable err: Error = nil
    let mutable span: &trace::Span = nil
    (ctx, span) = trace::start_span(ctx, "modfetch.downloadZip " + zipfile)
    defer span.done()
    let ziphashfile = zipfile + "hash"
    let mutable zip_exists: boolean = false
    let mutable ziphash_exists: boolean = false
    {
        let (_, err) = os::stat(zipfile)
        if err == nil {
            zip_exists = true
        }
    }
    {
        let (_, err) = os::stat(ziphashfile)
        if err == nil {
            ziphash_exists = true
        }
    }
    if zip_exists and ziphash_exists {
        return nil
    }
    {
        let err = os::mkdir_all(filepath::dir(zipfile), 0o777)
        if err != nil {
            return err
        }
    }
    let tmp_pattern = filepath::base(zipfile) + "*.tmp"
    {
        let (old, err) = filepath::glob(filepath::join(str::quote_glob(filepath::dir(zipfile)), tmp_pattern))
        if err == nil {
            for path in old {
                os::remove(path)
            }
        }
    }
    if zip_exists {
        return hash_zip(f, mod, zipfile, ziphashfile)
    }
    let mutable file: &os::File = nil
    (file, err) = temp_file(ctx, filepath::dir(zipfile), filepath::base(zipfile), 0o666)
    if err != nil {
        return err
    }
    defer function() {
        if err != nil {
            file.close()
            os::remove(file.name())
        }
    }()
    let mutable unrecoverable_err: Error = nil
    err = try_proxies(function(proxy: string) -> Error {
        if unrecoverable_err != nil {
            return unrecoverable_err
        }
        let repo = f.lookup(ctx, proxy, mod.path)
        let err = repo.zip(ctx, file, mod.version)
        if err != nil {
            {
                let (_, err) = file.seek(0, io::SEEK_START)
                if err != nil {
                    unrecoverable_err = err
                    return err
                }
            }
            {
                let err = file.truncate(0)
                if err != nil {
                    unrecoverable_err = err
                    return err
                }
            }
        }
        return err
    })
    if err != nil {
        return err
    }
    let mutable fi: os::FileInfo = nil
    (fi, err) = file.stat()
    if err != nil {
        return err
    }
    let mutable z: &zip::Reader = nil
    (z, err) = zip::new_reader(file, fi.size())
    if err != nil {
        return err
    }
    let prefix = mod.path + "@" + mod.version + "/"
    for zf in z.file {
        if not strings::has_prefix(zf.file_header.name, prefix) {
            return fmt::errorf("zip for %s has unexpected file %s", prefix[..<prefix.length() - 1], zf.file_header.name)
        }
    }
    {
        let err = file.close()
        if err != nil {
            return err
        }
    }
    {
        let err = hash_zip(f, mod, file.name(), ziphashfile)
        if err != nil {
            return err
        }
    }
    {
        let err = os::rename(file.name(), zipfile)
        if err != nil {
            return err
        }
    }
    return nil
}

// hash_zip reads the zip file opened in f, then writes the hash to ziphashfile,
// overwriting that file if it exists.
// If the hash does not match go.sum (or the sumdb if enabled), hashZip returns
// an error and does not write ziphashfile.
function hash_zip(f: &Fetcher, mod: module_val::Version, zipfile: string, ziphashfile: string) -> Error {
    let mutable err: Error = nil
    let mutable hash: string = ""
    (hash, err) = dirhash::hash_zip(zipfile, dirhash::default_hash)
    if err != nil {
        return err
    }
    {
        let err = check_mod_sum(f, mod, hash)
        if err != nil {
            return err
        }
    }
    let mutable hf: &lockedfile::File = nil
    (hf, err) = lockedfile::create(ziphashfile)
    if err != nil {
        return err
    }
    defer function() {
        {
            let close_err = hf.close()
            if err == nil and close_err != nil {
                err = close_err
            }
        }
    }()
    {
        let err = hf.os_file.file.truncate(hash.length() as int64)
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = hf.os_file.file.write_at(hash as [byte], 0)
        if err != nil {
            return err
        }
    }
    return nil
}

// make_dirs_read_only makes a best-effort attempt to remove write permissions for dir
// and its transitive contents.
function make_dirs_read_only(dir: string) {
    struct PathMode {
        path: string,
        mode: fs::FileMode,
    }
    let mutable dirs: [PathMode] = nil
    filepath::walk_dir(dir, function(path: string, d: fs::DirEntry, err: Error) -> Error {
        if err == nil and d.is_dir() {
            let (info, err) = d.info()
            if err == nil and info.mode() & 0o222 != 0 {
                dirs = dirs.appending(PathMode { path: path, mode: info.mode() })
            }
        }
        return nil
    })
    {
        let mutable i = dirs.length() - 1
        while i >= 0 {
            os::chmod(dirs[i].path, dirs[i].mode & ~(0o222 as fs::FileMode))
            i -= 1
        }
    }
}

// remove_all removes a directory written by Download or Unzip, first applying
// any permission changes needed to do so.
export function remove_all(dir: string) -> Error {
    filepath::walk_dir(dir, function(path: string, info: fs::DirEntry, err: Error) -> Error {
        if err != nil {
            return nil
        }
        if info.is_dir() {
            os::chmod(path, 0o777)
        }
        return nil
    })
    return robustio::remove_all(dir)
}

struct ModSum {
    mod: module_val::Version,
    sum: string,
}

struct SumState {
    m: {module_val::Version: [string]},
    w: {string: {module_val::Version: [string]}},
    status: {ModSum: ModSumStatus},
    overwrite: boolean,
    enabled: boolean,
}

struct ModSumStatus {
    used: boolean,
    dirty: boolean,
}

// Fetcher holds a snapshot of the global state of the modfetch package.
export struct Fetcher {
    go_sum_file_field: string,
    workspace_go_sum_files: [string],
    lookup_cache: &par::Cache<LookupCacheKey, Repo>,
    download_cache: &par::ErrCache<module_val::Version, string>,
    mu: sync::Mutex,
    sum_state: SumState,
}

export function new_fetcher() -> &Fetcher {
    let mutable f = &Fetcher {}
    f.lookup_cache = &par::Cache<LookupCacheKey, Repo> {}
    f.download_cache = &par::ErrCache<module_val::Version, string> {}
    return f
}

export function (f: &Fetcher).go_sum_file() -> string {
    return f.go_sum_file_field
}

export function (mutable f: &Fetcher).set_go_sum_file(str: string) {
    f.go_sum_file_field = str
}

export function (mutable f: &Fetcher).add_workspace_go_sum_file(file: string) {
    f.workspace_go_sum_files = f.workspace_go_sum_files.appending(file)
}

// Fetcher.reset resets globals in the modfetch package, so previous loads don't affect
// contents of go.sum files.
export function (mutable f: &Fetcher).reset() {
    f.set_state(new_fetcher())
}

// Fetcher.set_state sets the global state of the modfetch package to the newState, and returns the previous
// global state. newState should have been returned by SetState, or be an empty State.
// There should be no concurrent calls to any of the exported functions of this package with
// a call to SetState because it will modify the global state in a non-thread-safe way.
export function (mutable f: &Fetcher).set_state(mutable new_state: &Fetcher) -> &Fetcher {
    let mutable old_state: &Fetcher = nil
    if new_state.lookup_cache == nil {
        new_state.lookup_cache = &par::Cache<LookupCacheKey, Repo> {}
    }
    if new_state.download_cache == nil {
        new_state.download_cache = &par::ErrCache<module_val::Version, string> {}
    }
    f.mu.lock()
    defer f.mu.unlock()
    old_state = &Fetcher {
        go_sum_file_field: f.go_sum_file_field,
        workspace_go_sum_files: f.workspace_go_sum_files,
        lookup_cache: f.lookup_cache,
        download_cache: f.download_cache,
        sum_state: f.sum_state,
    }
    f.set_go_sum_file(new_state.go_sum_file_field)
    f.workspace_go_sum_files = new_state.workspace_go_sum_files
    f.lookup_cache = new_state.lookup_cache
    f.download_cache = new_state.download_cache
    f.sum_state = new_state.sum_state
    return old_state
}

// Fetcher.init_go_sum initializes the go.sum data.
// The boolean it returns reports whether the
// use of go.sum is now enabled.
// The goSum lock must be held.
function (mutable f: &Fetcher).init_go_sum() -> (boolean, Error) {
    if f.go_sum_file_field == "" {
        return (false, nil)
    }
    if f.sum_state.m != nil {
        return (true, nil)
    }
    f.sum_state.m = ({module_val::Version: [string]})::new()
    f.sum_state.status = ({ModSum: ModSumStatus})::new()
    f.sum_state.w = ({string: {module_val::Version: [string]}})::new()
    for fn in f.workspace_go_sum_files {
        f.sum_state.w[fn] = ({module_val::Version: [string]})::new()
        let (_, err) = read_go_sum_file(f.sum_state.w[fn], fn)
        if err != nil {
            return (false, err)
        }
    }
    let (enabled, err) = read_go_sum_file(f.sum_state.m, f.go_sum_file_field)
    f.sum_state.enabled = enabled
    return (enabled, err)
}

function read_go_sum_file(dst: {module_val::Version: [string]}, file: string) -> (boolean, Error) {
    let mutable data: [byte] = nil
    let mutable err: Error = nil
    if fsys::replaced(file) {
        (data, err) = os::read_file(fsys::actual(file))
    } else {
        (data, err) = lockedfile::read(file)
    }
    if err != nil and not os::is_not_exist(err) {
        return (false, err)
    }
    read_go_sum(dst, file, data)
    return (true, nil)
}

// EMPTY_GO_MOD_HASH is the hash of a 1-file tree containing a 0-length go.mod.
// A bug caused us to write these into go.sum files for non-modules.
// We detect and remove them.
const EMPTY_GO_MOD_HASH = "h1:G7mAYYxgmS0lVkHyy2hEOLQCFB0DlQFTMLWggykrydY="

// read_go_sum parses data, which is the content of file,
// and adds it to goSum.m. The goSum lock must be held.
function read_go_sum(mutable dst: {module_val::Version: [string]}, file: string, mutable data: [byte]) {
    let mutable lineno = 0
    while data.length() > 0 {
        let mutable line: [byte] = nil
        lineno += 1
        let i = bytes::index_byte(data, '\n')
        if i < 0 {
            (line, data) = (data, nil)
        } else {
            (line, data) = (data[..<i], data[i + 1..])
        }
        let f = strings::fields(line as string)
        if f.length() == 0 {
            continue
        }
        if f.length() != 3 {
            if cfg::cmd_name == "mod tidy" {
                continue
            } else {
                base::fatalf("malformed go.sum:\n%s:%d: wrong number of fields %v\n", file, lineno, f.length())
            }
        }
        if f[2] == EMPTY_GO_MOD_HASH {
            continue
        }
        let mod = module_val::Version { path: f[0], version: f[1] }
        dst[mod] = dst[mod].appending(f[2])
    }
}

// have_sum returns true if the go.sum file contains an entry for mod.
// The entry's hash must be generated with a known hash algorithm.
// mod.Version may have a "/go.mod" suffix to distinguish sums for
// .mod and .zip files.
export function have_sum(mutable f: &Fetcher, mod: module_val::Version) -> boolean {
    f.mu.lock()
    defer f.mu.unlock()
    let (inited, err) = f.init_go_sum()
    if err != nil or not inited {
        return false
    }
    for go_sums in f.sum_state.w.values() {
        for h in go_sums[mod] {
            if not strings::has_prefix(h, "h1:") {
                continue
            }
            if not f.sum_state.status[ModSum { mod: mod, sum: h }].dirty {
                return true
            }
        }
    }
    for h in f.sum_state.m[mod] {
        if not strings::has_prefix(h, "h1:") {
            continue
        }
        if not f.sum_state.status[ModSum { mod: mod, sum: h }].dirty {
            return true
        }
    }
    return false
}

// Fetcher.recorded_sum returns the sum if the go.sum file contains an entry for mod.
// The boolean reports true if an entry was found or
// false if no entry found or two conflicting sums are found.
// The entry's hash must be generated with a known hash algorithm.
// mod.Version may have a "/go.mod" suffix to distinguish sums for
// .mod and .zip files.
export function (mutable f: &Fetcher).recorded_sum(mod: module_val::Version) -> (string, boolean) {
    f.mu.lock()
    defer f.mu.unlock()
    let (inited, err) = f.init_go_sum()
    let mutable found_sum = ""
    if err != nil or not inited {
        return ("", false)
    }
    for go_sums in f.sum_state.w.values() {
        for h in go_sums[mod] {
            if not strings::has_prefix(h, "h1:") {
                continue
            }
            if not f.sum_state.status[ModSum { mod: mod, sum: h }].dirty {
                if found_sum != "" and found_sum != h {
                    return ("", false)
                }
                found_sum = h
            }
        }
    }
    for h in f.sum_state.m[mod] {
        if not strings::has_prefix(h, "h1:") {
            continue
        }
        if not f.sum_state.status[ModSum { mod: mod, sum: h }].dirty {
            if found_sum != "" and found_sum != h {
                return ("", false)
            }
            found_sum = h
        }
    }
    return (found_sum, true)
}

// Fetcher.check_mod checks the given module's checksum and Go version.
function (f: &Fetcher).check_mod(ctx: context::Context, mod: module_val::Version) {
    let (ziphash, mutable err) = cache_path(ctx, mod, "ziphash")
    if err != nil {
        base::fatalf("verifying %v", module_val::version_error(mod, err))
    }
    let mutable data: [byte] = nil
    (data, err) = lockedfile::read(ziphash)
    if err != nil {
        base::fatalf("verifying %v", module_val::version_error(mod, err))
    }
    data = bytes::trim_space(data)
    if not is_valid_sum(data) {
        let (zip, mutable err) = cache_path(ctx, mod, "zip")
        if err != nil {
            base::fatalf("verifying %v", module_val::version_error(mod, err))
        }
        err = hash_zip(f, mod, zip, ziphash)
        if err != nil {
            base::fatalf("verifying %v", module_val::version_error(mod, err))
        }
        return
    }
    let h = data as string
    if not strings::has_prefix(h, "h1:") {
        base::fatalf("verifying %v", module_val::version_error(mod, fmt::errorf("unexpected ziphash: %q", h)))
    }
    {
        let err = check_mod_sum(f, mod, h)
        if err != nil {
            base::fatalf("%s", err)
        }
    }
}

// go_mod_sum returns the checksum for the go.mod contents.
function go_mod_sum(data: [byte]) -> (string, Error) {
    return dirhash::hash1(["go.mod"], function(_: string) -> (io::ReadCloser, Error) {
        return (io::nop_closer(bytes::new_reader(data)), nil)
    })
}

// check_go_mod checks the given module's go.mod checksum;
// data is the go.mod content.
function check_go_mod(f: &Fetcher, path: string, version: string, data: [byte]) -> Error {
    let (h, err) = go_mod_sum(data)
    if err != nil {
        return &module_val::ModuleError { path: path, version: version, err: fmt::errorf("verifying go.mod: %v", err) }
    }
    return check_mod_sum(f, module_val::Version { path: path, version: version + "/go.mod" }, h)
}

// check_mod_sum checks that the recorded checksum for mod is h.
// mod.Version may have the additional suffix "/go.mod" to request the checksum
// for the module's go.mod file only.
function check_mod_sum(mutable f: &Fetcher, mod: module_val::Version, h: string) -> Error {
    f.mu.lock()
    let (inited, err) = f.init_go_sum()
    if err != nil {
        f.mu.unlock()
        return err
    }
    let done = inited and have_mod_sum_locked(f, mod, h)
    if inited {
        let mutable st = f.sum_state.status[ModSum { mod: mod, sum: h }]
        st.used = true
        f.sum_state.status[ModSum { mod: mod, sum: h }] = st
    }
    f.mu.unlock()
    if done and mod.path != "golang.org/toolchain" {
        return nil
    }
    if use_sum_db(mod) {
        {
            let err = check_sum_db(mod, h)
            if err != nil {
                return err
            }
        }
    }
    if done {
        return nil
    }
    if inited {
        f.mu.lock()
        add_mod_sum_locked(f, mod, h)
        let mutable st = f.sum_state.status[ModSum { mod: mod, sum: h }]
        st.dirty = true
        f.sum_state.status[ModSum { mod: mod, sum: h }] = st
        f.mu.unlock()
    }
    return nil
}

// have_mod_sum_locked reports whether the pair mod,h is already listed in go.sum.
// If it finds a conflicting pair instead, it calls base.Fatalf.
// goSum.mu must be locked.
function have_mod_sum_locked(f: &Fetcher, mod: module_val::Version, h: string) -> boolean {
    let mutable sum_file_name = "go.sum"
    if strings::has_suffix(f.go_sum_file_field, "go.work.sum") {
        sum_file_name = "go.work.sum"
    }
    for vh in f.sum_state.m[mod] {
        if h == vh {
            return true
        }
        if strings::has_prefix(vh, "h1:") {
            base::fatalf("verifying %s@%s: checksum mismatch\n\tdownloaded: %v\n\t%s:     %v" + GO_SUM_MISMATCH, mod.path, mod.version, h, sum_file_name, vh)
        }
    }
    let mutable found_match = false
    for (go_sum_file, go_sums) in f.sum_state.w {
        for vh in go_sums[mod] {
            if h == vh {
                found_match = true
            } else if strings::has_prefix(vh, "h1:") {
                base::fatalf("verifying %s@%s: checksum mismatch\n\tdownloaded: %v\n\t%s:     %v" + GO_SUM_MISMATCH, mod.path, mod.version, h, go_sum_file, vh)
            }
        }
    }
    return found_match
}

// add_mod_sum_locked adds the pair mod,h to go.sum.
// goSum.mu must be locked.
function add_mod_sum_locked(mutable f: &Fetcher, mod: module_val::Version, h: string) {
    if have_mod_sum_locked(f, mod, h) {
        return
    }
    if f.sum_state.m[mod].length() > 0 {
        fmt::fprintf(os::stderr, "warning: verifying %s@%s: unknown hashes in go.sum: %v; adding %v" + HASH_VERSION_MISMATCH, mod.path, mod.version, strings::join(f.sum_state.m[mod], ", "), h)
    }
    f.sum_state.m[mod] = f.sum_state.m[mod].appending(h)
}

// check_sum_db checks the mod, h pair against the Go checksum database.
// It calls base.Fatalf if the hash is to be rejected.
function check_sum_db(mod: module_val::Version, h: string) -> Error {
    let mutable mod_without_suffix = mod
    let mutable noun = "module"
    {
        let (before, found) = strings::cut_suffix(mod.version, "/go.mod")
        if found {
            noun = "go.mod"
            mod_without_suffix.version = before
        }
    }
    let (db, lines, err) = lookup_sum_db(mod)
    if err != nil {
        return module_val::version_error(mod_without_suffix, fmt::errorf("verifying %s: %v", noun, err))
    }
    let have = mod.path + " " + mod.version + " " + h
    let prefix = mod.path + " " + mod.version + " h1:"
    for line in lines {
        if line == have {
            return nil
        }
        if strings::has_prefix(line, prefix) {
            return module_val::version_error(mod_without_suffix, fmt::errorf("verifying %s: checksum mismatch\n\tdownloaded: %v\n\t%s: %v" + SUMDB_MISMATCH, noun, h, db, line[prefix.length() - "h1:".length()..]))
        }
    }
    return module_val::version_error(mod_without_suffix, fmt::errorf("verifying %s: checksum missing from sumdb response" + SUMDB_ABSENT, noun))
}

// sum returns the checksum for the downloaded copy of the given module,
// if present in the download cache.
export function sum(ctx: context::Context, mod: module_val::Version) -> string {
    if cfg::gomodcache == "" {
        return ""
    }
    let (ziphash, mutable err) = cache_path(ctx, mod, "ziphash")
    if err != nil {
        return ""
    }
    let mutable data: [byte] = nil
    (data, err) = lockedfile::read(ziphash)
    if err != nil {
        return ""
    }
    data = bytes::trim_space(data)
    if not is_valid_sum(data) {
        return ""
    }
    return data as string
}

// is_valid_sum returns true if data is the valid contents of a zip hash file.
// Certain critical files are written to disk by first truncating
// then writing the actual bytes, so that if the write fails
// the corrupt file should contain at least one of the null
// bytes written by the truncate operation.
function is_valid_sum(data: [byte]) -> boolean {
    if bytes::index_byte(data, '\000') >= 0 {
        return false
    }
    if data.length() != "h1:".length() + base64::std_encoding.encoded_len(sha256::SIZE) {
        return false
    }
    return true
}

export let err_go_sum_dirty = errors::new("updates to go.sum needed, disabled by -mod=readonly")

// Fetcher.write_go_sum writes the go.sum file if it needs to be updated.
// keep is used to check whether a newly added sum should be saved in go.sum.
// It should have entries for both module content sums and go.mod sums
// (version ends with "/go.mod"). Existing sums will be preserved unless they
// have been marked for deletion with TrimGoSum.
export function (mutable f: &Fetcher).write_go_sum(ctx: context::Context, keep: {module_val::Version: boolean}, readonly: boolean) -> Error {
    f.mu.lock()
    defer f.mu.unlock()
    if not f.sum_state.enabled {
        return nil
    }
    let mutable dirty = false
    label 'outer:
    for (m, hs) in f.sum_state.m {
        for h in hs {
            let st = f.sum_state.status[ModSum { mod: m, sum: h }]
            if st.dirty and (not st.used or keep[m]) {
                dirty = true
                break 'outer
            }
        }
    }
    if not dirty {
        return nil
    }
    if readonly {
        return err_go_sum_dirty
    }
    if fsys::replaced(f.go_sum_file_field) {
        base::fatalf("go: updates to go.sum needed, but go.sum is part of the overlay specified with -overlay")
    }
    {
        let (unlock, err) = side_lock(ctx)
        if err == nil {
            defer unlock()
        }
    }
    let err = lockedfile::transform(f.go_sum_file_field, function(data: [byte]) -> ([byte], Error) {
        let tidy_go_sum = tidy_go_sum(f, data, keep)
        return (tidy_go_sum, nil)
    })
    if err != nil {
        return fmt::errorf("updating go.sum: %w", err)
    }
    f.sum_state.status = ({ModSum: ModSumStatus})::new()
    f.sum_state.overwrite = false
    return nil
}

// Fetcher.tidy_go_sum returns a tidy version of the go.sum file.
// A missing go.sum file is treated as if empty.
export function (mutable f: &Fetcher).tidy_go_sum(keep: {module_val::Version: boolean}) -> ([byte], [byte]) {
    let mutable before: [byte] = nil
    let mutable after: [byte] = nil
    f.mu.lock()
    defer f.mu.unlock()
    let mutable err: Error = nil
    (before, err) = lockedfile::read(f.go_sum_file_field)
    if err != nil and not errors::is(err, fs::err_not_exist) {
        base::fatalf("reading go.sum: %v", err)
    }
    after = tidy_go_sum(f, before, keep)
    return (before, after)
}

// tidy_go_sum returns a tidy version of the go.sum file.
// The goSum lock must be held.
function tidy_go_sum(mutable f: &Fetcher, data: [byte], keep: {module_val::Version: boolean}) -> [byte] {
    if not f.sum_state.overwrite {
        f.sum_state.m = ({module_val::Version: [string]})::with_capacity(f.sum_state.m.length())
        read_go_sum(f.sum_state.m, f.go_sum_file_field, data)
        for (ms, st) in f.sum_state.status {
            if st.used and not sum_in_workspace_modules_locked(f, ms.mod) {
                add_mod_sum_locked(f, ms.mod, ms.sum)
            }
        }
    }
    let mutable mods = ([module_val::Version])::with_capacity(f.sum_state.m.length())
    for m in f.sum_state.m.keys() {
        mods = mods.appending(m)
    }
    module_val::sort(mods)
    let mutable buf = bytes::Buffer {}
    for m in mods {
        let mutable list = f.sum_state.m[m]
        sort::strings(list)
        str::uniq(&list)
        for h in list {
            let st = f.sum_state.status[ModSum { mod: m, sum: h }]
            if (not st.dirty or (st.used and keep[m])) and not sum_in_workspace_modules_locked(f, m) {
                fmt::fprintf(&buf, "%s %s %s\n", m.path, m.version, h)
            }
        }
    }
    return buf.bytes()
}

function sum_in_workspace_modules_locked(f: &Fetcher, m: module_val::Version) -> boolean {
    for go_sums in f.sum_state.w.values() {
        {
            let (_, ok) = go_sums[m]
            if ok {
                return true
            }
        }
    }
    return false
}

// Fetcher.trim_go_sum trims go.sum to contain only the modules needed for reproducible
// builds.
// keep is used to check whether a sum should be retained in go.mod. It should
// have entries for both module content sums and go.mod sums (version ends
// with "/go.mod").
export function (mutable f: &Fetcher).trim_go_sum(keep: {module_val::Version: boolean}) {
    f.mu.lock()
    defer f.mu.unlock()
    let (inited, err) = f.init_go_sum()
    if err != nil {
        base::fatalf("%s", err)
    }
    if not inited {
        return
    }
    for (m, hs) in f.sum_state.m {
        if not keep[m] {
            for h in hs {
                f.sum_state.status[ModSum { mod: m, sum: h }] = ModSumStatus { used: false, dirty: true }
            }
            f.sum_state.overwrite = true
        }
    }
}

const GO_SUM_MISMATCH = "\n\nSECURITY ERROR\nThis download does NOT match an earlier download recorded in go.sum.\nThe bits may have been replaced on the origin server, or an attacker may\nhave intercepted the download attempt.\n\nFor more information, see 'go help module-auth'.\n"

const SUMDB_MISMATCH = "\n\nSECURITY ERROR\nThis download does NOT match the one reported by the checksum server.\nThe bits may have been replaced on the origin server, or an attacker may\nhave intercepted the download attempt.\n\nFor more information, see 'go help module-auth'.\n"

const SUMDB_ABSENT = "\n\nSECURITY ERROR\nThis download does NOT match one reported by the checksum server.\nThe checksum server has provided checksums, but the checksums do\nnot contain an entry for the download.\nThe checksum server may be malfunctioning, or an attacker may have\nintercepted the checksum request.\nThe download cannot be verified.\n\nFor more information, see 'go help module-auth'.\n"

const HASH_VERSION_MISMATCH = "\n\nSECURITY WARNING\nThis download is listed in go.sum, but using an unknown hash algorithm.\nThe download cannot be verified.\n\nFor more information, see 'go help module-auth'.\n\n"

export let help_module_auth = &base::Command { usage_line: "module-auth", short: "module authentication using go.sum", long: "\nWhen the go command downloads a module zip file or go.mod file into the\nmodule cache, it computes a cryptographic hash and compares it with a known\nvalue to verify the file hasn't changed since it was first downloaded. Known\nhashes are stored in a file in the module root directory named go.sum. Hashes\nmay also be downloaded from the checksum database depending on the values of\nGOSUMDB, GOPRIVATE, and GONOSUMDB.\n\nFor details, see https://go.dev/ref/mod#authenticating.\n" }

export let help_private = &base::Command { usage_line: "private", short: "configuration for downloading non-public code", long: "\nThe go command defaults to downloading modules from the public Go module\nmirror at proxy.golang.org. It also defaults to validating downloaded modules,\nregardless of source, against the public Go checksum database at sum.golang.org.\nThese defaults work well for publicly available source code.\n\nThe GOPRIVATE environment variable controls which modules the go command\nconsiders to be private (not available publicly) and should therefore not use\nthe proxy or checksum database. The variable is a comma-separated list of\nglob patterns (in the syntax of Go's path.Match) of module path prefixes.\nFor example,\n\n\tGOPRIVATE=*.corp.example.com,rsc.io/private\n\ncauses the go command to treat as private any module with a path prefix\nmatching either pattern, including git.corp.example.com/xyzzy, rsc.io/private,\nand rsc.io/private/quux.\n\nFor fine-grained control over module download and validation, the GONOPROXY\nand GONOSUMDB environment variables accept the same kind of glob list\nand override GOPRIVATE for the specific decision of whether to use the proxy\nand checksum database, respectively.\n\nFor example, if a company ran a module proxy serving private modules,\nusers would configure go using:\n\n\tGOPRIVATE=*.corp.example.com\n\tGOPROXY=proxy.example.com\n\tGONOPROXY=none\n\nThe GOPRIVATE variable is also used to define the \"public\" and \"private\"\npatterns for the GOVCS variable; see 'go help vcs'. For that usage,\nGOPRIVATE applies even in GOPATH mode. In that case, it matches import paths\ninstead of module paths.\n\nThe 'go env -w' command (see 'go help env') can be used to set these variables\nfor future go command invocations.\n\nFor more details, see https://go.dev/ref/mod#private-modules.\n" }
