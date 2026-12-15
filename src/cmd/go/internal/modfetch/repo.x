// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/modfetch/repo.x
module modfetch

import context
import fmt
import io
import io.fs
import os
import strconv
import time
import cmd.go.internal.cfg
import cmd.go.internal.modfetch.codehost
import cmd.go.internal.vcs
import cmd.go.internal.web as web
import cmd.internal.par
import "golang.org/x/mod/module" as module_val

const TRACE_REPO = false

// A Repo represents a repository storing all versions of a single module.
// It must be safe for simultaneous use by multiple tasks.
export interface Repo {
    function module_path() -> string
    function check_reuse(ctx: context::Context, old: &codehost::Origin) -> Error
    function versions(ctx: context::Context, prefix: string) -> (&Versions, Error)
    function stat(ctx: context::Context, rev: string) -> (&RevInfo, Error)
    function latest(ctx: context::Context) -> (&RevInfo, Error)
    function go_mod(ctx: context::Context, version: string) -> ([byte], Error)
    function zip(ctx: context::Context, dst: io::Writer, version: string) -> Error
}

// A Versions describes the available versions in a module repository.
export struct Versions {
    export origin: &codehost::Origin `json:",omitempty"`,
    export list: [string],
}

// A RevInfo describes a single revision in a module repository.
export struct RevInfo {
    export version: string,
    export time: time::Time,
    export name: string `json:"-"`,
    export short: string `json:"-"`,
    export origin: &codehost::Origin `json:",omitempty"`,
}

struct LookupCacheKey {
    proxy: string,
    path: string,
}

// Fetcher.lookup returns the module with the given module path,
// fetched through the given proxy.
// The distinguished proxy "direct" indicates that the path should be fetched
// from its origin, and "noproxy" indicates that the patch should be fetched
// directly only if GONOPROXY matches the given path.
// For the distinguished proxy "off", Lookup always returns a Repo that returns
// a non-nil error for every method call.
// A successful return does not guarantee that the module
// has any defined versions.
export function (mutable f: &Fetcher).lookup(ctx: context::Context, proxy: string, path: string) -> Repo {
    if TRACE_REPO {
        defer log_call("Lookup(%q, %q)", proxy, path)()
    }
    return f.lookup_cache.do(LookupCacheKey { proxy: proxy, path: path }, function() -> Repo {
        return new_caching_repo(ctx, f, path, function(ctx: context::Context) -> (Repo, Error) {
            let (mutable r, err) = lookup(f, ctx, proxy, path)
            if err == nil and TRACE_REPO {
                r = new_logging_repo(r)
            }
            return (r, err)
        })
    })
}

let mutable lookup_local_cache = &par::Cache<string, Repo> {}

// Fetcher.lookup_local returns a Repo that accesses local VCS information.
// codeRoot is the module path of the root module in the repository.
// path is the module path of the module being looked up.
// dir is the file system path of the repository containing the module.
export function (f: &Fetcher).lookup_local(ctx: context::Context, code_root: string, path: string, dir: string) -> Repo {
    if TRACE_REPO {
        defer log_call("LookupLocal(%q)", path)()
    }
    return lookup_local_cache.do(path, function() -> Repo {
        return new_caching_repo(ctx, f, path, function(ctx: context::Context) -> (Repo, Error) {
            let (repo_dir, vcs_cmd, mutable err) = vcs::from_dir(dir, "")
            if err != nil {
                return (nil, err)
            }
            let (code, _re_0_1) = lookup_code_repo(ctx, &vcs::RepoRoot { repo: repo_dir, root: repo_dir, vcs: vcs_cmd }, true)
            err = _re_0_1
            if err != nil {
                return (nil, err)
            }
            let (mutable r, _re_1_1) = new_code_repo(code, code_root, "", path)
            err = _re_1_1
            if err == nil and TRACE_REPO {
                r = new_logging_repo(r)
            }
            return (r, err)
        })
    })
}

// lookup returns the module with the given module path.
function lookup(mutable fetcher_: &Fetcher, ctx: context::Context, proxy: string, path: string) -> (Repo, Error) {
    if cfg::build_mod == "vendor" {
        return (nil, err_lookup_disabled)
    }
    when path is {
        "go" | "toolchain" => {
            return (&ToolchainRepo { path: path, repo: fetcher_.lookup(ctx, proxy, "golang.org/toolchain") }, nil)
        }
    }
    if module_val::match_prefix_patterns(cfg::gonoproxy, path) {
        when proxy is {
            "noproxy" | "direct" => {
                return lookup_direct(ctx, path)
            }
            _ => {
                return (nil, err_noproxy)
            }
        }
    }
    when proxy is {
        "off" => {
            return (ErrRepo { module_path_field: path, err: err_proxy_off }, nil)
        }
        "direct" => {
            return lookup_direct(ctx, path)
        }
        "noproxy" => {
            return (nil, err_use_proxy)
        }
        _ => {
            return new_proxy_repo(proxy, path)
        }
    }
}

struct LookupDisabledError {}

export function (LookupDisabledError).error() -> string {
    if cfg::build_mod_reason == "" {
        return fmt::sprintf("module lookup disabled by -mod=%s", cfg::build_mod)
    }
    return fmt::sprintf("module lookup disabled by -mod=%s\n\t(%s)", cfg::build_mod, cfg::build_mod_reason)
}

let err_lookup_disabled: Error = LookupDisabledError {}

let err_proxy_off = not_exist_errorf("module lookup disabled by GOPROXY=off")

let err_noproxy: Error = not_exist_errorf("disabled by GOPRIVATE/GONOPROXY")

let err_use_proxy: Error = not_exist_errorf("path does not match GOPRIVATE/GONOPROXY")

function lookup_direct(ctx: context::Context, path: string) -> (Repo, Error) {
    let mutable security = web::SECURE_ONLY
    if module_val::match_prefix_patterns(cfg::goinsecure, path) {
        security = web::INSECURE
    }
    let (rr, mutable err) = vcs::repo_root_for_import_path(path, vcs::PREFER_MOD, security)
    if err != nil {
        return (nil, NotExistError { err: err })
    }
    if rr.vcs.name == "mod" {
        return new_proxy_repo(rr.repo, path)
    }
    let (code, _re_2_1) = lookup_code_repo(ctx, rr, false)
    err = _re_2_1
    if err != nil {
        return (nil, err)
    }
    return new_code_repo(code, rr.root, rr.sub_dir, path)
}

function lookup_code_repo(ctx: context::Context, rr: &vcs::RepoRoot, local: boolean) -> (codehost::Repo, Error) {
    let (code, err) = codehost::new_repo(ctx, rr.vcs.cmd, rr.repo, local)
    if err != nil {
        {
            let (_, ok) = try_as<&codehost::VCSError>(err)
            if ok {
                return (nil, err)
            }
        }
        return (nil, fmt::errorf("lookup %s: %v", rr.root, err))
    }
    return (code, nil)
}

// A loggingRepo is a wrapper around an underlying Repo
// that prints a log message at the start and end of each call.
// It can be inserted when debugging.
struct LoggingRepo {
    r: Repo,
}

function new_logging_repo(r: Repo) -> &LoggingRepo {
    return &LoggingRepo { r: r }
}

// log_call prints a log message using format and args and then
// also returns a function that will print the same message again,
// along with the elapsed time.
// Typical usage is:
// defer logCall("hello %s", arg)()
// Note the final ().
function log_call(format: string, args: [any]...) -> () -> unit {
    let start = time::now()
    fmt::fprintf(os::stderr, "+++ %s\n", fmt::sprintf(format, args...))
    return function() {
        fmt::fprintf(os::stderr, "%.3fs %s\n", time::since(start).seconds(), fmt::sprintf(format, args...))
    }
}

export function (l: &LoggingRepo).module_path() -> string {
    return l.r.module_path()
}

export function (l: &LoggingRepo).check_reuse(ctx: context::Context, old: &codehost::Origin) -> (mutable err: Error) {
    defer function() {
        log_call("CheckReuse[%s]: %v", l.r.module_path(), err)
    }()
    return l.r.check_reuse(ctx, old)
}

export function (l: &LoggingRepo).versions(ctx: context::Context, prefix: string) -> (&Versions, Error) {
    defer log_call("Repo[%s]: Versions(%q)", l.r.module_path(), prefix)()
    return l.r.versions(ctx, prefix)
}

export function (l: &LoggingRepo).stat(ctx: context::Context, rev: string) -> (&RevInfo, Error) {
    defer log_call("Repo[%s]: Stat(%q)", l.r.module_path(), rev)()
    return l.r.stat(ctx, rev)
}

export function (l: &LoggingRepo).latest(ctx: context::Context) -> (&RevInfo, Error) {
    defer log_call("Repo[%s]: Latest()", l.r.module_path())()
    return l.r.latest(ctx)
}

export function (l: &LoggingRepo).go_mod(ctx: context::Context, version: string) -> ([byte], Error) {
    defer log_call("Repo[%s]: GoMod(%q)", l.r.module_path(), version)()
    return l.r.go_mod(ctx, version)
}

export function (l: &LoggingRepo).zip(ctx: context::Context, dst: io::Writer, version: string) -> Error {
    let mutable dst_name = "_"
    {
        let (dst, ok) = try_as<interface { function name() -> string }>(dst)
        if ok {
            dst_name = strconv::quote(dst.name())
        }
    }
    defer log_call("Repo[%s]: Zip(%s, %q)", l.r.module_path(), dst_name, version)()
    return l.r.zip(ctx, dst, version)
}

// ErrRepo is a Repo that returns the same error for all operations.
// It is useful in conjunction with caching, since cache hits will not attempt
// the prohibited operations.
struct ErrRepo {
    module_path_field: string,
    err: Error,
}

export function (r: ErrRepo).module_path() -> string {
    return r.module_path_field
}

export function (r: ErrRepo).check_reuse(ctx: context::Context, old: &codehost::Origin) -> Error {
    return r.err
}

export function (r: ErrRepo).versions(ctx: context::Context, prefix: string) -> (&Versions, Error) {
    return (nil, r.err)
}

export function (r: ErrRepo).stat(ctx: context::Context, rev: string) -> (&RevInfo, Error) {
    return (nil, r.err)
}

export function (r: ErrRepo).latest(ctx: context::Context) -> (&RevInfo, Error) {
    return (nil, r.err)
}

export function (r: ErrRepo).go_mod(ctx: context::Context, version: string) -> ([byte], Error) {
    return (nil, r.err)
}

export function (r: ErrRepo).zip(ctx: context::Context, dst: io::Writer, version: string) -> Error {
    return r.err
}

// A notExistError is like fs.ErrNotExist, but with a custom message
struct NotExistError {
    err: Error,
}

function not_exist_errorf(format: string, args: [any]...) -> Error {
    return NotExistError { err: fmt::errorf(format, args...) }
}

export function (e: NotExistError).error() -> string {
    return e.err.error()
}

export function (NotExistError).is(target: Error) -> boolean {
    return target == fs::err_not_exist
}

export function (e: NotExistError).unwrap() -> Error {
    return e.err
}
