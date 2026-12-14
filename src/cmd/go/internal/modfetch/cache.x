// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modfetch/cache.go
module modfetch

import bytes
import context
import encoding.json
import errors
import fmt
import io
import io.fs
import math.rand
import os
import path.filepath
import runtime
import strconv
import strings
import sync
import syscall
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.gover
import cmd.go.internal.lockedfile
import cmd.go.internal.modfetch.codehost
import cmd.internal.par
import cmd.internal.robustio
import cmd.internal.telemetry.counter
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/semver"

function cache_dir(ctx: context::Context, path: string) -> (string, Error) {
    {
        let err = check_cache_dir(ctx)
        if err != nil {
            return ("", err)
        }
    }
    let (enc, err) = module_val::escape_path(path)
    if err != nil {
        return ("", err)
    }
    return (filepath::join(cfg::gomodcache, "cache/download", enc, "/@v"), nil)
}

export function cache_path(ctx: context::Context, m: module_val::Version, suffix: string) -> (string, Error) {
    if gover::is_toolchain(m.path) {
        return ("", err_toolchain)
    }
    let (dir, mutable err) = cache_dir(ctx, m.path)
    if err != nil {
        return ("", err)
    }
    if not gover::mod_is_valid(m.path, m.version) {
        return ("", fmt::errorf("non-semver module version %q", m.version))
    }
    if module_val::canonical_version(m.version) != m.version {
        return ("", fmt::errorf("non-canonical module version %q", m.version))
    }
    let mutable enc_ver: string = ""
    (enc_ver, err) = module_val::escape_version(m.version)
    if err != nil {
        return ("", err)
    }
    return (filepath::join(dir, enc_ver + "." + suffix), nil)
}

// download_dir returns the directory to which m should have been downloaded.
// An error will be returned if the module path or version cannot be escaped.
// An error satisfying errors.Is(err, fs.ErrNotExist) will be returned
// along with the directory if the directory does not exist or if the directory
// is not completely populated.
export function download_dir(ctx: context::Context, m: module_val::Version) -> (string, Error) {
    if gover::is_toolchain(m.path) {
        return ("", err_toolchain)
    }
    {
        let err = check_cache_dir(ctx)
        if err != nil {
            return ("", err)
        }
    }
    let (enc, mutable err) = module_val::escape_path(m.path)
    if err != nil {
        return ("", err)
    }
    if not gover::mod_is_valid(m.path, m.version) {
        return ("", fmt::errorf("non-semver module version %q", m.version))
    }
    if module_val::canonical_version(m.version) != m.version {
        return ("", fmt::errorf("non-canonical module version %q", m.version))
    }
    let mutable enc_ver: string = ""
    (enc_ver, err) = module_val::escape_version(m.version)
    if err != nil {
        return ("", err)
    }
    let dir = filepath::join(cfg::gomodcache, enc + "@" + enc_ver)
    {
        let (fi, err) = os::stat(dir)
        if os::is_not_exist(err) {
            return (dir, err)
        } else if err != nil {
            return (dir, &DownloadDirPartialError { dir: dir, err: err })
        } else if not fi.is_dir() {
            return (dir, &DownloadDirPartialError { dir: dir, err: errors::new("not a directory") })
        }
    }
    let mutable partial_path: string = ""
    (partial_path, err) = cache_path(ctx, m, "partial")
    if err != nil {
        return (dir, err)
    }
    {
        let (_, err) = os::stat(partial_path)
        if err == nil {
            return (dir, &DownloadDirPartialError { dir: dir, err: errors::new("not completely extracted") })
        } else if not os::is_not_exist(err) {
            return (dir, err)
        }
    }
    let mutable ziphash_path: string = ""
    (ziphash_path, err) = cache_path(ctx, m, "ziphash")
    if err != nil {
        return (dir, err)
    }
    {
        let (_, err) = os::stat(ziphash_path)
        if os::is_not_exist(err) {
            return (dir, &DownloadDirPartialError { dir: dir, err: errors::new("ziphash file is missing") })
        } else if err != nil {
            return (dir, err)
        }
    }
    return (dir, nil)
}

// DownloadDirPartialError is returned by DownloadDir if a module directory
// exists but was not completely populated.
// DownloadDirPartialError is equivalent to fs.ErrNotExist.
export struct DownloadDirPartialError {
    export dir: string,
    export err: Error,
}

export function (e: &DownloadDirPartialError).error() -> string {
    return fmt::sprintf("%s: %v", e.dir, e.err)
}

export function (e: &DownloadDirPartialError).is(err: Error) -> boolean {
    return err == fs::err_not_exist
}

// lock_version locks a file within the module cache that guards the downloading
// and extraction of the zipfile for the given module version.
function lock_version(ctx: context::Context, mod: module_val::Version) -> (() -> unit, Error) {
    let mutable err: Error = nil
    let mutable path: string = ""
    (path, err) = cache_path(ctx, mod, "lock")
    if err != nil {
        return (nil, err)
    }
    {
        let err = os::mkdir_all(filepath::dir(path), 0o777)
        if err != nil {
            return (nil, err)
        }
    }
    return lockedfile::mutex_at(path).lock()
}

// side_lock locks a file within the module cache that previously guarded
// edits to files outside the cache, such as go.sum and go.mod files in the
// user's working directory.
// If err is nil, the caller MUST eventually call the unlock function.
export function side_lock(ctx: context::Context) -> (() -> unit, Error) {
    {
        let err = check_cache_dir(ctx)
        if err != nil {
            return (nil, err)
        }
    }
    let path = filepath::join(cfg::gomodcache, "cache", "lock")
    {
        let err = os::mkdir_all(filepath::dir(path), 0o777)
        if err != nil {
            return (nil, fmt::errorf("failed to create cache directory: %w", err))
        }
    }
    return lockedfile::mutex_at(path).lock()
}

// A cachingRepo is a cache around an underlying Repo,
// avoiding redundant calls to ModulePath, Versions, Stat, Latest, and GoMod (but not CheckReuse or Zip).
// It is also safe for simultaneous use by multiple tasks
// (so that it can be returned from Lookup multiple times).
// It serializes calls to the underlying Repo.
struct CachingRepo {
    path: string,
    versions_cache: par::ErrCache<string, &Versions>,
    stat_cache: par::ErrCache<string, &RevInfo>,
    latest_cache: par::ErrCache<struct {}, &RevInfo>,
    gomod_cache: par::ErrCache<string, [byte]>,
    once: sync::Once,
    init_repo: (context::Context) -> (Repo, Error),
    r: Repo,
    fetcher: &Fetcher,
}

function new_caching_repo(ctx: context::Context, fetcher: &Fetcher, path: string, init_repo: (context::Context) -> (Repo, Error)) -> &CachingRepo {
    return &CachingRepo { path: path, init_repo: init_repo, fetcher: fetcher }
}

function (mutable r: &CachingRepo).repo(ctx: context::Context) -> Repo {
    r.once.do(function() {
        let mutable err: Error = nil
        (r.r, err) = r.init_repo(ctx)
        if err != nil {
            r.r = ErrRepo { module_path_field: r.path, err: err }
        }
    })
    return r.r
}

export function (mutable r: &CachingRepo).check_reuse(ctx: context::Context, old: &codehost::Origin) -> Error {
    return r.repo(ctx).check_reuse(ctx, old)
}

export function (r: &CachingRepo).module_path() -> string {
    return r.path
}

export function (mutable r: &CachingRepo).versions(ctx: context::Context, prefix: string) -> (&Versions, Error) {
    let (v, err) = r.versions_cache.do(prefix, function() -> (&Versions, Error) {
        return r.repo(ctx).versions(ctx, prefix)
    })
    if err != nil {
        return (nil, err)
    }
    return (&Versions { origin: v.origin, list: (nil as [string]).extend(v.list) }, nil)
}

struct CachedInfo {
    info: &RevInfo,
    err: Error,
}

export function (mutable r: &CachingRepo).stat(ctx: context::Context, rev: string) -> (&RevInfo, Error) {
    if gover::is_toolchain(r.path) {
        return r.repo(ctx).stat(ctx, rev)
    }
    let (mutable info, err) = r.stat_cache.do(rev, function() -> (&RevInfo, Error) {
        let (mutable file, mutable info, mutable err) = read_disk_stat(ctx, r.path, rev)
        if err == nil {
            return (info, err)
        }
        (info, err) = r.repo(ctx).stat(ctx, rev)
        if err == nil {
            if info.version != rev {
                (file, _) = cache_path(ctx, module_val::Version { path: r.path, version: info.version }, "info")
                r.stat_cache.do(info.version, function() -> (&RevInfo, Error) {
                    return (info, nil)
                })
            }
            {
                let err = write_disk_stat(ctx, file, info)
                if err != nil and not is_err_read_only_fs(err) {
                    fmt::fprintf(os::stderr, "go: writing stat cache: %v\n", err)
                }
            }
        }
        return (info, err)
    })
    if info != nil {
        let mutable copy = *info
        info = &copy
    }
    return (info, err)
}

export function (mutable r: &CachingRepo).latest(ctx: context::Context) -> (&RevInfo, Error) {
    if gover::is_toolchain(r.path) {
        return r.repo(ctx).latest(ctx)
    }
    let (mutable info, err) = r.latest_cache.do(struct {}, function() -> (&RevInfo, Error) {
        let (info, err) = r.repo(ctx).latest(ctx)
        if err == nil {
            r.stat_cache.do(info.version, function() -> (&RevInfo, Error) {
                return (info, nil)
            })
            {
                let (file, _, err) = read_disk_stat(ctx, r.path, info.version)
                if err != nil {
                    write_disk_stat(ctx, file, info)
                }
            }
        }
        return (info, err)
    })
    if info != nil {
        let mutable copy = *info
        info = &copy
    }
    return (info, err)
}

export function (mutable r: &CachingRepo).go_mod(ctx: context::Context, version: string) -> ([byte], Error) {
    if gover::is_toolchain(r.path) {
        return r.repo(ctx).go_mod(ctx, version)
    }
    let (text, err) = r.gomod_cache.do(version, function() -> ([byte], Error) {
        let (file, mutable text, mutable err) = r.fetcher.read_disk_go_mod(ctx, r.path, version)
        if err == nil {
            return (text, nil)
        }
        (text, err) = r.repo(ctx).go_mod(ctx, version)
        if err == nil {
            {
                let err = check_go_mod(r.fetcher, r.path, version, text)
                if err != nil {
                    return (text, err)
                }
            }
            {
                let err = write_disk_go_mod(ctx, file, text)
                if err != nil and not is_err_read_only_fs(err) {
                    fmt::fprintf(os::stderr, "go: writing go.mod cache: %v\n", err)
                }
            }
        }
        return (text, err)
    })
    if err != nil {
        return (nil, err)
    }
    return ((nil as [byte]).extend(text), nil)
}

export function (mutable r: &CachingRepo).zip(ctx: context::Context, dst: io::Writer, version: string) -> Error {
    if gover::is_toolchain(r.path) {
        return err_toolchain
    }
    return r.repo(ctx).zip(ctx, dst, version)
}

// Fetcher.info_file is like Lookup(ctx, path).Stat(version) but also returns the name of the file
// containing the cached information.
export function (mutable f: &Fetcher).info_file(ctx: context::Context, path: string, version: string) -> (&RevInfo, string, Error) {
    if not gover::mod_is_valid(path, version) {
        return (nil, "", fmt::errorf("invalid version %q", version))
    }
    {
        let (file, info, err) = read_disk_stat(ctx, path, version)
        if err == nil {
            return (info, file, nil)
        }
    }
    let mutable info: &RevInfo = nil
    let mutable err2info: {Error: &RevInfo} = nil
    let mutable err = try_proxies(function(proxy: string) -> Error {
        let (i, err) = f.lookup(ctx, proxy, path).stat(ctx, version)
        if err == nil {
            info = i
        } else {
            if err2info == nil {
                err2info = ({Error: &RevInfo})::new()
            }
            err2info[err] = info
        }
        return err
    })
    if err != nil {
        return (err2info[err], "", err)
    }
    let mutable file: string = ""
    (file, err) = cache_path(ctx, module_val::Version { path: path, version: version }, "info")
    if err != nil {
        return (nil, "", err)
    }
    return (info, file, nil)
}

// Fetcher.go_mod is like Lookup(ctx, path).GoMod(rev) but avoids the
// repository path resolution in Lookup if the result is
// already cached on local disk.
export function (mutable f: &Fetcher).go_mod(ctx: context::Context, path: string, mutable rev: string) -> ([byte], Error) {
    if not gover::mod_is_valid(path, rev) {
        {
            let (_, info, err) = read_disk_stat(ctx, path, rev)
            if err == nil {
                rev = info.version
            } else {
                if errors::is(err, stat_cache_err) {
                    return (nil, err)
                }
                let err = try_proxies(function(proxy: string) -> Error {
                    let (info, err) = f.lookup(ctx, proxy, path).stat(ctx, rev)
                    if err == nil {
                        rev = info.version
                    }
                    return err
                })
                if err != nil {
                    return (nil, err)
                }
            }
        }
    }
    let (_, mutable data, mutable err) = f.read_disk_go_mod(ctx, path, rev)
    if err == nil {
        return (data, nil)
    }
    err = try_proxies(function(proxy: string) -> Error {
        let mutable err: Error = nil
        (data, err) = f.lookup(ctx, proxy, path).go_mod(ctx, rev)
        return err
    })
    return (data, err)
}

// Fetcher.go_mod_file is like GoMod but returns the name of the file containing
// the cached information.
export function (mutable f: &Fetcher).go_mod_file(ctx: context::Context, path: string, version: string) -> (string, Error) {
    if not gover::mod_is_valid(path, version) {
        return ("", fmt::errorf("invalid version %q", version))
    }
    {
        let (_, err) = f.go_mod(ctx, path, version)
        if err != nil {
            return ("", err)
        }
    }
    let (file, err) = cache_path(ctx, module_val::Version { path: path, version: version }, "mod")
    if err != nil {
        return ("", err)
    }
    return (file, nil)
}

// Fetcher.go_mod_sum returns the go.sum entry for the module version's go.mod file.
// (That is, it returns the entry listed in go.sum as "path version/go.mod".)
export function (mutable f: &Fetcher).go_mod_sum(ctx: context::Context, path: string, version: string) -> (string, Error) {
    if not gover::mod_is_valid(path, version) {
        return ("", fmt::errorf("invalid version %q", version))
    }
    let (data, mutable err) = f.go_mod(ctx, path, version)
    if err != nil {
        return ("", err)
    }
    let mutable sum: string = ""
    (sum, err) = go_mod_sum(data)
    if err != nil {
        return ("", err)
    }
    return (sum, nil)
}

let err_not_cached = fmt::errorf("not in cache")

// read_disk_stat reads a cached stat result from disk,
// returning the name of the cache file and the result.
// If the read fails, the caller can use
// writeDiskStat(file, info) to write a new cache entry.
function read_disk_stat(ctx: context::Context, path: string, rev: string) -> (string, &RevInfo, Error) {
    let mutable file: string = ""
    let mutable info: &RevInfo = nil
    let mutable err: Error = nil
    if gover::is_toolchain(path) {
        return ("", nil, err_not_cached)
    }
    let mutable data: [byte] = nil
    (file, data, err) = read_disk_cache(ctx, path, rev, "info")
    if err != nil {
        if cfg::goproxy == "off" {
            {
                let (file, info, err) = read_disk_stat_by_hash(ctx, path, rev)
                if err == nil {
                    return (file, info, nil)
                }
            }
        }
        return (file, nil, err)
    }
    info = &RevInfo {}
    {
        let err = json::unmarshal(data, info)
        if err != nil {
            return (file, nil, err_not_cached)
        }
    }
    let mutable data2: [byte] = nil
    (data2, err) = json::marshal(info)
    if err == nil and not bytes::equal(data2, data) {
        write_disk_cache(ctx, file, data2)
    }
    return (file, info, nil)
}

// read_disk_stat_by_hash is a fallback for readDiskStat for the case
// where rev is a commit hash instead of a proper semantic version.
// In that case, we look for a cached pseudo-version that matches
// the commit hash. If we find one, we use it.
// This matters most for converting legacy package management
// configs, when we are often looking up commits by full hash.
// Without this check we'd be doing network I/O to the remote repo
// just to find out about a commit we already know about
// (and have cached under its pseudo-version).
function read_disk_stat_by_hash(ctx: context::Context, path: string, mutable rev: string) -> (string, &RevInfo, Error) {
    let mutable file: string = ""
    let mutable info: &RevInfo = nil
    let mutable err: Error = nil
    if gover::is_toolchain(path) {
        return ("", nil, err_not_cached)
    }
    if cfg::gomodcache == "" {
        return ("", nil, err_not_cached)
    }
    if not codehost::all_hex(rev) or rev.length() < 12 {
        return ("", nil, err_not_cached)
    }
    rev = rev[..<12]
    let mutable cdir: string = ""
    (cdir, err) = cache_dir(ctx, path)
    if err != nil {
        return ("", nil, err_not_cached)
    }
    let mutable dir: &os::File = nil
    (dir, err) = os::open(cdir)
    if err != nil {
        return ("", nil, err_not_cached)
    }
    let mutable names: [string] = nil
    (names, err) = dir.readdirnames(-1)
    dir.close()
    if err != nil {
        return ("", nil, err_not_cached)
    }
    let mutable max_version: string = ""
    let suffix = "-" + rev + ".info"
    err = err_not_cached
    for name in names {
        if strings::has_suffix(name, suffix) {
            let v = strings::trim_suffix(name, ".info")
            if module_val::is_pseudo_version(v) and semver::compare(v, max_version) > 0 {
                max_version = v
                (file, info, err) = read_disk_stat(ctx, path, strings::trim_suffix(name, ".info"))
            }
        }
    }
    return (file, info, err)
}

// old_vgo_prefix is the prefix in the old auto-generated cached go.mod files.
// We stopped trying to auto-generate the go.mod files. Now we use a trivial
// go.mod with only a module line, and we've dropped the version prefix
// entirely. If we see a version prefix, that means we're looking at an old copy
// and should ignore it.
let old_vgo_prefix = "//vgo 0.0." as [byte]

// Fetcher.read_disk_go_mod reads a cached go.mod file from disk,
// returning the name of the cache file and the result.
// If the read fails, the caller can use
// writeDiskGoMod(file, data) to write a new cache entry.
function (f: &Fetcher).read_disk_go_mod(ctx: context::Context, path: string, rev: string) -> (string, [byte], Error) {
    let mutable file: string = ""
    let mutable data: [byte] = nil
    let mutable err: Error = nil
    if gover::is_toolchain(path) {
        return ("", nil, err_not_cached)
    }
    (file, data, err) = read_disk_cache(ctx, path, rev, "mod")
    if bytes::has_prefix(data, old_vgo_prefix) {
        err = err_not_cached
        data = nil
    }
    if err == nil {
        {
            let err = check_go_mod(f, path, rev, data)
            if err != nil {
                return ("", nil, err)
            }
        }
    }
    return (file, data, err)
}

// read_disk_cache is the generic "read from a cache file" implementation.
// It takes the revision and an identifying suffix for the kind of data being cached.
// It returns the name of the cache file and the content of the file.
// If the read fails, the caller can use
// writeDiskCache(file, data) to write a new cache entry.
function read_disk_cache(ctx: context::Context, path: string, rev: string, suffix: string) -> (string, [byte], Error) {
    let mutable file: string = ""
    let mutable data: [byte] = nil
    let mutable err: Error = nil
    if gover::is_toolchain(path) {
        return ("", nil, err_not_cached)
    }
    (file, err) = cache_path(ctx, module_val::Version { path: path, version: rev }, suffix)
    if err != nil {
        return ("", nil, err_not_cached)
    }
    (data, err) = robustio::read_file(file)
    if err != nil {
        return (file, nil, err_not_cached)
    }
    return (file, data, nil)
}

// write_disk_stat writes a stat result cache entry.
// The file name must have been returned by a previous call to readDiskStat.
function write_disk_stat(ctx: context::Context, file: string, mutable info: &RevInfo) -> Error {
    if file == "" {
        return nil
    }
    if info.origin != nil {
        let mutable clean = *info
        info = &clean
        let mutable o = *info.origin
        info.origin = &o
        o.tag_sum = ""
        o.tag_prefix = ""
        o.repo_sum = ""
        if module_val::is_pseudo_version(info.version) {
            o.ref = ""
        }
    }
    let (js, err) = json::marshal(info)
    if err != nil {
        return err
    }
    return write_disk_cache(ctx, file, js)
}

// write_disk_go_mod writes a go.mod cache entry.
// The file name must have been returned by a previous call to readDiskGoMod.
function write_disk_go_mod(ctx: context::Context, file: string, text: [byte]) -> Error {
    return write_disk_cache(ctx, file, text)
}

// write_disk_cache is the generic "write to a cache file" implementation.
// The file must have been returned by a previous call to readDiskCache.
function write_disk_cache(ctx: context::Context, file: string, data: [byte]) -> Error {
    if file == "" {
        return nil
    }
    {
        let err = os::mkdir_all(filepath::dir(file), 0o777)
        if err != nil {
            return err
        }
    }
    let (mutable f, err) = temp_file(ctx, filepath::dir(file), filepath::base(file), 0o666)
    if err != nil {
        return err
    }
    defer function() {
        if err != nil {
            f.close()
            os::remove(f.name())
        }
    }()
    {
        let (_, err) = f.write(data)
        if err != nil {
            return err
        }
    }
    {
        let err = f.close()
        if err != nil {
            return err
        }
    }
    {
        let err = robustio::rename(f.name(), file)
        if err != nil {
            return err
        }
    }
    if strings::has_suffix(file, ".mod") {
        rewrite_version_list(ctx, filepath::dir(file))
    }
    return nil
}

// is_err_read_only_fs reports whether err is a read-only filesystem error
// (syscall.EROFS on Unix/wasip1, ERROR_NOT_SUPPORTED on Windows).
function is_err_read_only_fs(err: Error) -> boolean {
    when runtime::GOOS is {
        "plan9" => {
            return false
        }
        "windows" => {
            const ERROR_NOT_SUPPORTED = 50
            return errors::is(err, ERROR_NOT_SUPPORTED as syscall::Errno)
        }
        "wasip1" => {
            const EROFS = 69
            return errors::is(err, EROFS as syscall::Errno)
        }
        _ => {
            const EROFS = 30
            return errors::is(err, EROFS as syscall::Errno)
        }
    }
}

// temp_file creates a new temporary file with given permission bits.
function temp_file(ctx: context::Context, dir: string, prefix: string, perm: fs::FileMode) -> (&os::File, Error) {
    let mutable f: &os::File = nil
    let mutable err: Error = nil
    {
        let mutable i = 0
        while i < 10000 {
            let name = filepath::join(dir, prefix + strconv::itoa(rand::intn(1000000000)) + ".tmp")
            (f, err) = os::open_file(name, os::O_RDWR | os::O_CREATE | os::O_EXCL, perm)
            if os::is_exist(err) {
                if ctx.err() != nil {
                    return (nil, ctx.err())
                }
                i += 1
                continue
            }
            break
            i += 1
        }
    }
    return (f, err)
}

// rewrite_version_list rewrites the version list in dir
// after a new *.mod file has been written.
function rewrite_version_list(ctx: context::Context, dir: string) -> Error {
    let mutable err: Error = nil
    if filepath::base(dir) != "@v" {
        base::fatalf("go: internal error: misuse of rewriteVersionList")
    }
    let list_file = filepath::join(dir, "list")
    let mutable f: &lockedfile::File = nil
    (f, err) = lockedfile::edit(list_file)
    if err != nil {
        return err
    }
    defer function() {
        {
            let cerr = f.close()
            if cerr != nil and err == nil {
                err = cerr
            }
        }
    }()
    let mutable infos: [os::DirEntry] = nil
    (infos, err) = os::read_dir(dir)
    if err != nil {
        return err
    }
    let mutable list: [string] = nil
    for info in infos {
        let name = info.name()
        {
            let (v, found) = strings::cut_suffix(name, ".mod")
            if found {
                if v != "" and module_val::canonical_version(v) == v {
                    list = list.appending(v)
                }
            }
        }
    }
    semver::sort(list)
    let mutable buf = bytes::Buffer {}
    for v in list {
        buf.write_string(v)
        buf.write_string("\n")
    }
    {
        let (fi, err) = f.os_file.file.stat()
        if err == nil and fi.size() as integer == buf.len() {
            let old = ([byte])::with_length(buf.len() + 1)
            {
                let (n, err) = f.os_file.file.read_at(old, 0)
                if err == io::eof and n == buf.len() and bytes::equal(buf.bytes(), old[..<n]) {
                    return nil
                }
            }
        }
    }
    {
        let err = f.os_file.file.truncate(0)
        if err != nil {
            return err
        }
    }
    {
        let err = f.os_file.file.truncate(buf.len() as int64)
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = f.os_file.file.write(buf.bytes())
        if err != nil {
            f.os_file.file.truncate(0)
            return err
        }
    }
    return nil
}

let mutable stat_cache_once = sync::Once {}

let mutable stat_cache_err: Error = nil

let mutable counter_errors_gomodcache_entry_relative = counter::new("go/errors:gomodcache-entry-relative")

// check_cache_dir checks if the directory specified by GOMODCACHE exists. An
// error is returned if it does not.
function check_cache_dir(ctx: context::Context) -> Error {
    if cfg::gomodcache == "" {
        return fmt::errorf("module cache not found: neither GOMODCACHE nor GOPATH is set")
    }
    if not filepath::is_abs(cfg::gomodcache) {
        counter_errors_gomodcache_entry_relative.inc()
        return fmt::errorf("GOMODCACHE entry is relative; must be absolute path: %q.\n", cfg::gomodcache)
    }
    stat_cache_once.do(function() {
        let (fi, err) = os::stat(cfg::gomodcache)
        if err != nil {
            if not os::is_not_exist(err) {
                stat_cache_err = fmt::errorf("could not create module cache: %w", err)
                return
            }
            {
                let err = os::mkdir_all(cfg::gomodcache, 0o777)
                if err != nil {
                    stat_cache_err = fmt::errorf("could not create module cache: %w", err)
                    return
                }
            }
            return
        }
        if not fi.is_dir() {
            stat_cache_err = fmt::errorf("could not create module cache: %q is not a directory", cfg::gomodcache)
            return
        }
    })
    return stat_cache_err
}
