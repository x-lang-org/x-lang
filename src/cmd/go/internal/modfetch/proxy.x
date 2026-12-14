// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modfetch/proxy.go
module modfetch

import context
import encoding.json
import errors
import fmt
import io
import io.fs
import net.url
import path as pathpkg
import path.filepath
import strings
import sync
import time
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.modfetch.codehost
import cmd.go.internal.web
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/semver"

export let help_goproxy = &base::Command { usage_line: "goproxy", short: "module proxy protocol", long: "\nA Go module proxy is any web server that can respond to GET requests for\nURLs of a specified form. The requests have no query parameters, so even\na site serving from a fixed file system (including a file:/// URL)\ncan be a module proxy.\n\nFor details on the GOPROXY protocol, see\nhttps://go.dev/ref/mod#goproxy-protocol.\n" }

let mutable proxy_once = struct { export once: sync::Once, list: [ProxySpec], err: Error } {}

struct ProxySpec {
    url: string,
    fall_back_on_error: boolean,
}

function proxy_list() -> ([ProxySpec], Error) {
    proxy_once.once.do(function() {
        if cfg::gonoproxy != "" and cfg::goproxy != "direct" {
            proxy_once.list = proxy_once.list.appending(ProxySpec { url: "noproxy" })
        }
        let mutable goproxy = cfg::goproxy
        while goproxy != "" {
            let mutable url: string = ""
            let mutable fall_back_on_error = false
            {
                let i = strings::index_any(goproxy, ",|")
                if i >= 0 {
                    url = goproxy[..<i]
                    fall_back_on_error = goproxy[i] == '|'
                    goproxy = goproxy[i + 1..]
                } else {
                    url = goproxy
                    goproxy = ""
                }
            }
            url = strings::trim_space(url)
            if url == "" {
                continue
            }
            if url == "off" {
                proxy_once.list = proxy_once.list.appending(ProxySpec { url: "off" })
                break
            }
            if url == "direct" {
                proxy_once.list = proxy_once.list.appending(ProxySpec { url: "direct" })
                break
            }
            if strings::contains_any(url, ".:/") and not strings::contains(url, ":/") and not filepath::is_abs(url) and not pathpkg::is_abs(url) {
                url = "https://" + url
            }
            {
                let (_, err) = new_proxy_repo(url, "golang.org/x/text")
                if err != nil {
                    proxy_once.err = err
                    return
                }
            }
            proxy_once.list = proxy_once.list.appending(ProxySpec { url: url, fall_back_on_error: fall_back_on_error })
        }
        if proxy_once.list.length() == 0 or (proxy_once.list.length() == 1 and proxy_once.list[0].url == "noproxy") {
            proxy_once.err = fmt::errorf("GOPROXY list is not the empty string, but contains no entries")
        }
    })
    return (proxy_once.list, proxy_once.err)
}

// try_proxies iterates f over each configured proxy (including "noproxy" and
// "direct" if applicable) until f returns no error or until f returns an
// error that is not equivalent to fs.ErrNotExist on a proxy configured
// not to fall back on errors.
// TryProxies then returns that final error.
// If GOPROXY is set to "off", TryProxies invokes f once with the argument
// "off".
export function try_proxies(f: (string) -> Error) -> Error {
    let (proxies, err) = proxy_list()
    if err != nil {
        return err
    }
    if proxies.length() == 0 {
        panic("GOPROXY list is empty")
    }
    const NOT_EXIST_RANK = 0
    const PROXY_RANK = 1
    const DIRECT_RANK = 2
    let mutable best_err: Error = nil
    let mutable best_err_rank = NOT_EXIST_RANK
    for proxy in proxies {
        let err = f(proxy.url)
        if err == nil {
            return nil
        }
        let is_not_exist_err = errors::is(err, fs::err_not_exist)
        if proxy.url == "direct" or (proxy.url == "noproxy" and err != err_use_proxy) {
            best_err = err
            best_err_rank = DIRECT_RANK
        } else if best_err_rank <= PROXY_RANK and not is_not_exist_err {
            best_err = err
            best_err_rank = PROXY_RANK
        } else if best_err_rank == NOT_EXIST_RANK {
            best_err = err
        }
        if not proxy.fall_back_on_error and not is_not_exist_err {
            break
        }
    }
    return best_err
}

struct ProxyRepo {
    url: &url::URL,
    path: string,
    redacted_base: string,
    list_latest_once: sync::Once,
    list_latest: &RevInfo,
    list_latest_err: Error,
}

function new_proxy_repo(base_url: string, path: string) -> (Repo, Error) {
    let (mutable base, mutable err) = url::parse(base_url)
    if err != nil {
        return (nil, err)
    }
    let redacted_base = base.redacted()
    when base.scheme is {
        "http" | "https" => {
        }
        "file" => {
            if *base != url::URL { scheme: base.scheme, path: base.path, raw_path: base.raw_path } {
                return (nil, fmt::errorf("invalid file:// proxy URL with non-path elements: %s", redacted_base))
            }
        }
        "" => {
            return (nil, fmt::errorf("invalid proxy URL missing scheme: %s", redacted_base))
        }
        _ => {
            return (nil, fmt::errorf("invalid proxy URL scheme (must be https, http, file): %s", redacted_base))
        }
    }
    let mutable url = base
    let mutable enc: string = ""
    (enc, err) = module_val::escape_path(path)
    if err != nil {
        return (nil, err)
    }
    url.path = strings::trim_suffix(base.path, "/") + "/" + enc
    url.raw_path = strings::trim_suffix(base.raw_path, "/") + "/" + path_escape(enc)
    return (&ProxyRepo {
        url: url,
        path: path,
        redacted_base: redacted_base,
        list_latest_once: sync::Once {},
        list_latest: nil,
        list_latest_err: nil,
    }, nil)
}

export function (p: &ProxyRepo).module_path() -> string {
    return p.path
}

let err_proxy_reuse = fmt::errorf("proxy does not support CheckReuse")

export function (p: &ProxyRepo).check_reuse(ctx: context::Context, old: &codehost::Origin) -> Error {
    return err_proxy_reuse
}

// ProxyRepo.version_error returns err wrapped in a ModuleError for p.path.
function (p: &ProxyRepo).version_error(version: string, err: Error) -> Error {
    if version != "" and version != module_val::canonical_version(version) {
        let mutable iv: &module_val::InvalidVersionError = nil
        if not errors::as(err, &iv) {
            iv = &module_val::InvalidVersionError { version: version, pseudo: module_val::is_pseudo_version(version), err: err }
        }
        return &module_val::ModuleError { path: p.path, err: iv }
    }
    return &module_val::ModuleError { path: p.path, version: version, err: err }
}

function (mutable p: &ProxyRepo).get_bytes(ctx: context::Context, path: string) -> ([byte], Error) {
    let (body, redacted_url, mutable err) = p.get_body(ctx, path)
    if err != nil {
        return (nil, err)
    }
    defer body.close()
    let mutable b: [byte] = nil
    (b, err) = io::read_all(body)
    if err != nil {
        return (b, &url::ErrorValue { op: "read", url: redacted_url, err: err })
    }
    return (b, nil)
}

function (p: &ProxyRepo).get_body(ctx: context::Context, path: string) -> (io::ReadCloser, string, Error) {
    let mutable err: Error = nil
    let full_path = pathpkg::join(p.url.path, path)
    let mutable target = *p.url
    target.path = full_path
    target.raw_path = pathpkg::join(target.raw_path, path_escape(path))
    let mutable resp: &web::Response = nil
    (resp, err) = web::get(web::DEFAULT_SECURITY, &target)
    if err != nil {
        return (nil, "", err)
    }
    {
        let err = resp.err()
        if err != nil {
            resp.body.close()
            return (nil, "", err)
        }
    }
    return (resp.body, resp.url, nil)
}

export function (mutable p: &ProxyRepo).versions(ctx: context::Context, prefix: string) -> (&Versions, Error) {
    let (data, err) = p.get_bytes(ctx, "@v/list")
    if err != nil {
        p.list_latest_once.do(function() {
            (p.list_latest, p.list_latest_err) = (nil, p.version_error("", err))
        })
        return (nil, p.version_error("", err))
    }
    let mutable list: [string] = nil
    let all_line = strings::split(data as string, "\n")
    for line in all_line {
        let f = strings::fields(line)
        if f.length() >= 1 and semver::is_valid(f[0]) and strings::has_prefix(f[0], prefix) and not module_val::is_pseudo_version(f[0]) {
            list = list.appending(f[0])
        }
    }
    p.list_latest_once.do(function() {
        (p.list_latest, p.list_latest_err) = p.latest_from_list(ctx, all_line)
    })
    semver::sort(list)
    return (&Versions { list: list }, nil)
}

function (mutable p: &ProxyRepo).latest_inner(ctx: context::Context) -> (&RevInfo, Error) {
    p.list_latest_once.do(function() {
        let (data, err) = p.get_bytes(ctx, "@v/list")
        if err != nil {
            p.list_latest_err = p.version_error("", err)
            return
        }
        let list = strings::split(data as string, "\n")
        (p.list_latest, p.list_latest_err) = p.latest_from_list(ctx, list)
    })
    return (p.list_latest, p.list_latest_err)
}

function (mutable p: &ProxyRepo).latest_from_list(ctx: context::Context, all_line: [string]) -> (&RevInfo, Error) {
    let mutable best_time = time::Time {}
    let mutable best_version: string = ""
    for line in all_line {
        let f = strings::fields(line)
        if f.length() >= 1 and semver::is_valid(f[0]) {
            let mutable ft = time::Time {}
            if f.length() >= 2 {
                (ft, _) = time::parse(time::RFC3339, f[1])
            } else if module_val::is_pseudo_version(f[0]) {
                (ft, _) = module_val::pseudo_version_time(f[0])
            } else {
                continue
            }
            if best_time.before(ft) {
                best_time = ft
                best_version = f[0]
            }
        }
    }
    if best_version == "" {
        return (nil, p.version_error("", codehost::err_no_commits))
    }
    return p.stat(ctx, best_version)
}

export function (mutable p: &ProxyRepo).stat(ctx: context::Context, rev: string) -> (&RevInfo, Error) {
    let (enc_rev, mutable err) = module_val::escape_version(rev)
    if err != nil {
        return (nil, p.version_error(rev, err))
    }
    let mutable data: [byte] = nil
    (data, err) = p.get_bytes(ctx, "@v/" + enc_rev + ".info")
    if err != nil {
        return (nil, p.version_error(rev, err))
    }
    let info = &RevInfo {}
    {
        let err = json::unmarshal(data, info)
        if err != nil {
            return (nil, p.version_error(rev, fmt::errorf("invalid response from proxy %q: %w", p.redacted_base, err)))
        }
    }
    if info.version != rev and rev == module_val::canonical_version(rev) and module_val::check(p.path, rev) == nil {
        return (nil, p.version_error(rev, fmt::errorf("proxy returned info for version %s instead of requested version", info.version)))
    }
    return (info, nil)
}

export function (mutable p: &ProxyRepo).latest(ctx: context::Context) -> (&RevInfo, Error) {
    let (data, err) = p.get_bytes(ctx, "@latest")
    if err != nil {
        if not errors::is(err, fs::err_not_exist) {
            return (nil, p.version_error("", err))
        }
        return p.latest_inner(ctx)
    }
    let info = &RevInfo {}
    {
        let err = json::unmarshal(data, info)
        if err != nil {
            return (nil, p.version_error("", fmt::errorf("invalid response from proxy %q: %w", p.redacted_base, err)))
        }
    }
    return (info, nil)
}

export function (mutable p: &ProxyRepo).go_mod(ctx: context::Context, version: string) -> ([byte], Error) {
    if version != module_val::canonical_version(version) {
        return (nil, p.version_error(version, fmt::errorf("internal error: version passed to GoMod is not canonical")))
    }
    let (enc_ver, mutable err) = module_val::escape_version(version)
    if err != nil {
        return (nil, p.version_error(version, err))
    }
    let mutable data: [byte] = nil
    (data, err) = p.get_bytes(ctx, "@v/" + enc_ver + ".mod")
    if err != nil {
        return (nil, p.version_error(version, err))
    }
    return (data, nil)
}

export function (mutable p: &ProxyRepo).zip(ctx: context::Context, dst: io::Writer, version: string) -> Error {
    if version != module_val::canonical_version(version) {
        return p.version_error(version, fmt::errorf("internal error: version passed to Zip is not canonical"))
    }
    let (enc_ver, mutable err) = module_val::escape_version(version)
    if err != nil {
        return p.version_error(version, err)
    }
    let path = "@v/" + enc_ver + ".zip"
    let mutable body: io::ReadCloser = nil
    let mutable redacted_url: string = ""
    (body, redacted_url, err) = p.get_body(ctx, path)
    if err != nil {
        return p.version_error(version, err)
    }
    defer body.close()
    let lr = &io::LimitedReader { r: body, n: codehost::MAX_ZIP_FILE + 1 }
    {
        let (_, mutable err) = io::copy(dst, lr)
        if err != nil {
            err = &url::ErrorValue { op: "read", url: redacted_url, err: err }
            return p.version_error(version, err)
        }
    }
    if lr.n <= 0 {
        return p.version_error(version, fmt::errorf("downloaded zip file too large"))
    }
    return nil
}

// path_escape escapes s so it can be used in a path.
// That is, it escapes things like ? and # (which really shouldn't appear anyway).
// It does not escape / to %2F: our REST API is designed so that / can be left as is.
function path_escape(s: string) -> string {
    return strings::replace_all(url::path_escape(s), "%2F", "/")
}
