// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modload/query.go
module modload

import bytes
import context
import errors
import fmt
import io.fs
import os
import path as pathpkg
import slices
import sort
import strings
import sync
import time
import cmd.go.internal.cfg
import cmd.go.internal.gover
import cmd.go.internal.imports
import cmd.go.internal.modfetch
import cmd.go.internal.modfetch.codehost
import cmd.go.internal.modinfo
import cmd.go.internal.search
import cmd.go.internal.str
import cmd.go.internal.trace
import cmd.internal.pkgpattern
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/semver"

// query looks up a revision of a given module given a version query string.
// The module must be a complete module path.
// The version must take one of the following forms:
// - the literal string "latest", denoting the latest available, allowed
// tagged version, with non-prereleases preferred over prereleases.
// If there are no tagged versions in the repo, latest returns the most
// recent commit.
// - the literal string "upgrade", equivalent to "latest" except that if
// current is a newer version, current will be returned (see below).
// - the literal string "patch", denoting the latest available tagged version
// with the same major and minor number as current (see below).
// - v1, denoting the latest available tagged version v1.x.x.
// - v1.2, denoting the latest available tagged version v1.2.x.
// - v1.2.3, a semantic version string denoting that tagged version.
// - <v1.2.3, <=v1.2.3, >v1.2.3, >=v1.2.3,
// denoting the version closest to the target and satisfying the given operator,
// with non-prereleases preferred over prereleases.
// - a repository commit identifier or tag, denoting that commit.
// current denotes the currently-selected version of the module; it may be
// "none" if no version is currently selected, or "" if the currently-selected
// version is unknown or should not be considered. If query is
// "upgrade" or "patch", current will be returned if it is a newer
// semantic version or a chronologically later pseudo-version than the
// version that would otherwise be chosen. This prevents accidental downgrades
// from newer pre-release or development versions.
// The allowed function (which may be nil) is used to filter out unsuitable
// versions (see AllowedFunc documentation for details). If the query refers to
// a specific revision (for example, "master"; see IsRevisionQuery), and the
// revision is disallowed by allowed, Query returns the error. If the query
// does not refer to a specific revision (for example, "latest"), Query
// acts as if versions disallowed by allowed do not exist.
// If path is the path of the main module and the query is "latest",
// Query returns Target.Version as the version.
// Query often returns a non-nil *RevInfo with a non-nil error,
// to provide an info.Origin that can allow the error to be cached.
export function query(ld: &Loader, mutable ctx: context::Context, path: string, query: string, current: string, allowed: AllowedFunc) -> (&modfetch::RevInfo, Error) {
    let mutable span: &trace::Span = nil
    (ctx, span) = trace::start_span(ctx, "modload.Query " + path)
    defer span.done()
    return query_reuse(ld, ctx, path, query, current, allowed, nil)
}

// query_reuse is like Query but also takes a map of module info that can be reused
// if the validation criteria in Origin are met.
function query_reuse(ld: &Loader, ctx: context::Context, path: string, query: string, current: string, allowed: AllowedFunc, reuse: {module_val::Version: &modinfo::ModulePublic}) -> (&modfetch::RevInfo, Error) {
    let mutable info: &modfetch::RevInfo = nil
    let err = modfetch::try_proxies(function(proxy: string) -> Error {
        let mutable err: Error = nil
        (info, err) = query_proxy(ld, ctx, proxy, path, query, current, allowed, reuse)
        return err
    })
    return (info, err)
}

// check_reuse checks whether a revision of a given module
// for a given module may be reused, according to the information in origin.
function check_reuse(ld: &Loader, ctx: context::Context, m: module_val::Version, old: &codehost::Origin) -> Error {
    return modfetch::try_proxies(function(proxy: string) -> Error {
        let (repo, err) = lookup_repo(ld, ctx, proxy, m.path)
        if err != nil {
            return err
        }
        return check_reuse_repo(ctx, repo, m.path, m.version, old)
    })
}

function check_reuse_repo(ctx: context::Context, repo: VersionRepo, path: string, query: string, origin: &codehost::Origin) -> Error {
    if origin == nil {
        return errors::new("nil Origin")
    }
    when {
        origin.repo_sum != "" => {
        }
        query == module_val::canonical_version(query) => {
            if origin.hash == "" and origin.ref == "" and origin.tag_sum == "" {
                return errors::new("no Origin information to check")
            }
        }
        is_revision_query(path, query) => {
            if origin.hash == "" and origin.ref == "" {
                return fmt::errorf("query %q requires a Hash or Ref", query)
            }
            if origin.tag_sum == "" {
                return fmt::errorf("query %q requires a TagSum", query)
            }
        }
        _ => {
            if origin.tag_sum == "" {
                return fmt::errorf("query %q requires a TagSum", query)
            }
        }
    }
    return repo.check_reuse(ctx, origin)
}

// AllowedFunc is used by Query and other functions to filter out unsuitable
// versions, for example, those listed in exclude directives in the main
// module's go.mod file.
// An AllowedFunc returns an error equivalent to ErrDisallowed for an unsuitable
// version. Any other error indicates the function was unable to determine
// whether the version should be allowed, for example, the function was unable
// to fetch or parse a go.mod file containing retractions. Typically, errors
// other than ErrDisallowed may be ignored.
export type AllowedFunc = (context::Context, module_val::Version) -> Error

let err_query_disabled: Error = QueryDisabledError {}

struct QueryDisabledError {}

export function (QueryDisabledError).error() -> string {
    if cfg::build_mod_reason == "" {
        return fmt::sprintf("cannot query module due to -mod=%s", cfg::build_mod)
    }
    return fmt::sprintf("cannot query module due to -mod=%s\n\t(%s)", cfg::build_mod, cfg::build_mod_reason)
}

function query_proxy(mutable ld: &Loader, mutable ctx: context::Context, proxy: string, path: string, query: string, current: string, mutable allowed: AllowedFunc, reuse: {module_val::Version: &modinfo::ModulePublic}) -> (&modfetch::RevInfo, Error) {
    let mutable span: &trace::Span = nil
    (ctx, span) = trace::start_span(ctx, "modload.queryProxy " + path + " " + query)
    defer span.done()
    if current != "" and current != "none" and not gover::mod_is_valid(path, current) {
        return (nil, fmt::errorf("invalid previous version %v@%v", path, current))
    }
    if cfg::build_mod == "vendor" {
        return (nil, err_query_disabled)
    }
    if allowed == nil {
        allowed = function(_: context::Context, _: module_val::Version) -> Error {
            return nil
        }
    }
    if ld.main_modules.contains(path) and (query == "upgrade" or query == "patch") {
        let m = module_val::Version { path: path }
        {
            let err = allowed(ctx, m)
            if err != nil {
                return (nil, fmt::errorf("internal error: main module version is not allowed: %w", err))
            }
        }
        return (&modfetch::RevInfo { version: m.version }, nil)
    }
    if path == "std" or path == "cmd" {
        return (nil, fmt::errorf("can't query specific version (%q) of standard-library module %q", query, path))
    }
    let (repo, mutable err) = lookup_repo(ld, ctx, proxy, path)
    if err != nil {
        return (nil, err)
    }
    {
        let old = reuse[module_val::Version { path: path, version: query }]
        if old != nil {
            {
                let err = check_reuse_repo(ctx, repo, path, query, old.origin)
                if err == nil {
                    let mutable info = &modfetch::RevInfo { version: old.version, origin: old.origin }
                    if old.time != nil {
                        info.time = *old.time
                    }
                    return (info, nil)
                }
            }
        }
    }
    let mutable qm: &QueryMatcher = nil
    (qm, err) = new_query_matcher(path, query, current, allowed)
    if (err == nil and qm.can_stat) or err == err_rev_query {
        let (mutable info, mutable err) = repo.stat(ctx, query)
        if err != nil {
            let query_err = err
            let canonical_query = module_val::canonical_version(query)
            if canonical_query != "" and query != canonical_query {
                (info, err) = repo.stat(ctx, canonical_query)
                if err != nil and not errors::is(err, fs::err_not_exist) {
                    return (info, err)
                }
            }
            if err != nil {
                return (info, query_err)
            }
        }
        {
            let err = allowed(ctx, module_val::Version { path: path, version: info.version })
            if errors::is(err, err_disallowed) {
                return (nil, err)
            }
        }
        return (info, nil)
    } else if err != nil {
        return (nil, err)
    }
    let mutable versions: &modfetch::Versions = nil
    (versions, err) = repo.versions(ctx, qm.prefix)
    if err != nil {
        return (nil, err)
    }
    let mutable origin = versions.origin
    let rev_with_origin = function(rev: &modfetch::RevInfo) -> &modfetch::RevInfo {
        if rev == nil {
            if origin == nil {
                return nil
            }
            return &modfetch::RevInfo { origin: origin }
        }
        let mutable clone = *rev
        clone.origin = origin
        return &clone
    }
    let mutable releases: [string] = nil
    let mutable prereleases: [string] = nil
    (releases, prereleases, err) = qm.filter_versions(ld, ctx, versions.list)
    if err != nil {
        return (rev_with_origin(nil), err)
    }
    let lookup = function(v: string) -> (&modfetch::RevInfo, Error) {
        let (mutable rev, err) = repo.stat(ctx, v)
        if rev != nil {
            origin = merge_origin(origin, rev.origin)
        }
        if err != nil {
            return (rev_with_origin(nil), err)
        }
        if (query == "upgrade" or query == "patch") and module_val::is_pseudo_version(current) and not rev.time.is_zero() {
            let (current_time, mutable err) = module_val::pseudo_version_time(current)
            if err == nil and rev.time.before(current_time) {
                {
                    let err = allowed(ctx, module_val::Version { path: path, version: current })
                    if errors::is(err, err_disallowed) {
                        return (rev_with_origin(nil), err)
                    }
                }
                (rev, err) = repo.stat(ctx, current)
                if rev != nil {
                    origin = merge_origin(origin, rev.origin)
                }
                if err != nil {
                    return (rev_with_origin(nil), err)
                }
                return (rev_with_origin(rev), nil)
            }
        }
        return (rev_with_origin(rev), nil)
    }
    if qm.prefer_lower {
        if releases.length() > 0 {
            return lookup(releases[0])
        }
        if prereleases.length() > 0 {
            return lookup(prereleases[0])
        }
    } else {
        if releases.length() > 0 {
            return lookup(releases[releases.length() - 1])
        }
        if prereleases.length() > 0 {
            return lookup(prereleases[prereleases.length() - 1])
        }
    }
    if qm.may_use_latest {
        let (latest, err) = repo.latest(ctx)
        if latest != nil {
            origin = merge_origin(origin, latest.origin)
        }
        if err == nil {
            if qm.allows_version(ctx, latest.version) {
                return lookup(latest.version)
            }
        } else if not errors::is(err, fs::err_not_exist) {
            return (rev_with_origin(nil), err)
        }
    }
    if (query == "upgrade" or query == "patch") and current != "" and current != "none" {
        {
            let err = allowed(ctx, module_val::Version { path: path, version: current })
            if errors::is(err, err_disallowed) {
                return (rev_with_origin(nil), err)
            }
        }
        return lookup(current)
    }
    return (rev_with_origin(nil), &NoMatchingVersionError { query: query, current: current })
}

// is_revision_query returns true if vers is a version query that may refer to
// a particular version or revision in a repository like "v1.0.0", "master",
// or "0123abcd". IsRevisionQuery returns false if vers is a query that
// chooses from among available versions like "latest" or ">v1.0.0".
export function is_revision_query(path: string, vers: string) -> boolean {
    if vers == "latest" or vers == "upgrade" or vers == "patch" or strings::has_prefix(vers, "<") or strings::has_prefix(vers, ">") or (gover::mod_is_valid(path, vers) and gover::mod_is_prefix(path, vers)) {
        return false
    }
    return true
}

struct QueryMatcher {
    path: string,
    prefix: string,
    filter: (string) -> boolean,
    allowed: AllowedFunc,
    can_stat: boolean,
    prefer_lower: boolean,
    may_use_latest: boolean,
    prefer_incompatible: boolean,
}

let err_rev_query = errors::new("query refers to a non-semver revision")

// new_query_matcher returns a new queryMatcher that matches the versions
// specified by the given query on the module with the given path.
// If the query can only be resolved by statting a non-SemVer revision,
// newQueryMatcher returns errRevQuery.
function new_query_matcher(path: string, query: string, current: string, allowed: AllowedFunc) -> (&QueryMatcher, Error) {
    let bad_version = function(v: string) -> (&QueryMatcher, Error) {
        return (nil, fmt::errorf("invalid semantic version %q in range %q", v, query))
    }
    let matches_major = function(v: string) -> boolean {
        let (_, path_major, ok) = module_val::split_path_version(path)
        if not ok {
            return false
        }
        return module_val::check_path_major(v, path_major) == nil
    }
    let mutable qm = &QueryMatcher { path: path, allowed: allowed, prefer_incompatible: strings::has_suffix(current, "+incompatible") }
    when {
        query == "latest" => {
            qm.may_use_latest = true
        }
        query == "upgrade" => {
            if current == "" or current == "none" {
                qm.may_use_latest = true
            } else {
                qm.may_use_latest = module_val::is_pseudo_version(current)
                qm.filter = function(mv: string) -> boolean {
                    return gover::mod_compare(qm.path, mv, current) >= 0
                }
            }
        }
        query == "patch" => {
            if current == "" or current == "none" {
                return (nil, &NoPatchBaseError { path: path })
            }
            if current == "" {
                qm.may_use_latest = true
            } else {
                qm.may_use_latest = module_val::is_pseudo_version(current)
                qm.prefix = gover::mod_major_minor(qm.path, current) + "."
                qm.filter = function(mv: string) -> boolean {
                    return gover::mod_compare(qm.path, mv, current) >= 0
                }
            }
        }
        strings::has_prefix(query, "<=") => {
            let v = query["<=".length()..]
            if not gover::mod_is_valid(path, v) {
                return bad_version(v)
            }
            if gover::mod_is_prefix(path, v) {
                return (nil, fmt::errorf("ambiguous semantic version %q in range %q", v, query))
            }
            qm.filter = function(mv: string) -> boolean {
                return gover::mod_compare(qm.path, mv, v) <= 0
            }
            if not matches_major(v) {
                qm.prefer_incompatible = true
            }
        }
        strings::has_prefix(query, "<") => {
            let v = query["<".length()..]
            if not gover::mod_is_valid(path, v) {
                return bad_version(v)
            }
            qm.filter = function(mv: string) -> boolean {
                return gover::mod_compare(qm.path, mv, v) < 0
            }
            if not matches_major(v) {
                qm.prefer_incompatible = true
            }
        }
        strings::has_prefix(query, ">=") => {
            let v = query[">=".length()..]
            if not gover::mod_is_valid(path, v) {
                return bad_version(v)
            }
            qm.filter = function(mv: string) -> boolean {
                return gover::mod_compare(qm.path, mv, v) >= 0
            }
            qm.prefer_lower = true
            if not matches_major(v) {
                qm.prefer_incompatible = true
            }
        }
        strings::has_prefix(query, ">") => {
            let v = query[">".length()..]
            if not gover::mod_is_valid(path, v) {
                return bad_version(v)
            }
            if gover::mod_is_prefix(path, v) {
                return (nil, fmt::errorf("ambiguous semantic version %q in range %q", v, query))
            }
            qm.filter = function(mv: string) -> boolean {
                return gover::mod_compare(qm.path, mv, v) > 0
            }
            qm.prefer_lower = true
            if not matches_major(v) {
                qm.prefer_incompatible = true
            }
        }
        gover::mod_is_valid(path, query) => {
            if gover::mod_is_prefix(path, query) {
                qm.prefix = query + "."
                qm.filter = function(mv: string) -> boolean {
                    return gover::mod_compare(qm.path, mv, query) >= 0
                }
            } else {
                qm.can_stat = true
                qm.filter = function(mv: string) -> boolean {
                    return gover::mod_compare(qm.path, mv, query) == 0
                }
                qm.prefix = semver::canonical(query)
            }
            if not matches_major(query) {
                qm.prefer_incompatible = true
            }
        }
        _ => {
            return (nil, err_rev_query)
        }
    }
    return (qm, nil)
}

// QueryMatcher.allows_version reports whether version v is allowed by the prefix, filter, and
// AllowedFunc of qm.
function (qm: &QueryMatcher).allows_version(ctx: context::Context, v: string) -> boolean {
    if qm.prefix != "" and not strings::has_prefix(v, qm.prefix) {
        if gover::is_toolchain(qm.path) and strings::trim_suffix(qm.prefix, ".") == v {
        } else {
            return false
        }
    }
    if qm.filter != nil and not qm.filter(v) {
        return false
    }
    if qm.allowed != nil {
        {
            let err = qm.allowed(ctx, module_val::Version { path: qm.path, version: v })
            if errors::is(err, err_disallowed) {
                return false
            }
        }
    }
    return true
}

// QueryMatcher.filter_versions classifies versions into releases and pre-releases, filtering
// out:
// 1. versions that do not satisfy the 'allowed' predicate, and
// 2. "+incompatible" versions, if a compatible one satisfies the predicate
// and the incompatible version is not preferred.
// If the allowed predicate returns an error not equivalent to ErrDisallowed,
// filterVersions returns that error.
function (mutable qm: &QueryMatcher).filter_versions(ld: &Loader, ctx: context::Context, versions: [string]) -> ([string], [string], Error) {
    let mutable releases: [string] = nil
    let mutable prereleases: [string] = nil
    let mutable need_incompatible = qm.prefer_incompatible
    let mutable last_compatible: string = ""
    for v in versions {
        if not qm.allows_version(ctx, v) {
            continue
        }
        if not need_incompatible {
            if not strings::has_suffix(v, "+incompatible") {
                last_compatible = v
            } else if last_compatible != "" {
                let (ok, err) = version_has_go_mod(ld, ctx, module_val::Version { path: qm.path, version: last_compatible })
                if err != nil {
                    return (nil, nil, err)
                }
                if ok {
                    break
                }
                need_incompatible = true
            }
        }
        if gover::mod_is_prerelease(qm.path, v) {
            prereleases = prereleases.appending(v)
        } else {
            releases = releases.appending(v)
        }
    }
    return (releases, prereleases, nil)
}

export struct QueryResult {
    export mod: module_val::Version,
    export rev: &modfetch::RevInfo,
    export packages: [string],
}

// query_packages is like QueryPattern, but requires that the pattern match at
// least one package and omits the non-package result (if any).
export function query_packages(ld: &Loader, ctx: context::Context, pattern: string, query: string, current: (string) -> string, allowed: AllowedFunc) -> ([QueryResult], Error) {
    let (pkg_mods, mod_only, err) = query_pattern(ld, ctx, pattern, query, current, allowed)
    if pkg_mods.length() == 0 and err == nil {
        let replacement_1 = replacement(ld, mod_only.mod)
        return (nil, &PackageNotInModuleError { mod: mod_only.mod, replacement: replacement_1, query: query, pattern: pattern })
    }
    return (pkg_mods, err)
}

// query_pattern looks up the module(s) containing at least one package matching
// the given pattern at the given version. The results are sorted by module path
// length in descending order. If any proxy provides a non-empty set of candidate
// modules, no further proxies are tried.
// For wildcard patterns, QueryPattern looks in modules with package paths up to
// the first "..." in the pattern. For the pattern "example.com/a/b.../c",
// QueryPattern would consider prefixes of "example.com/a".
// If any matching package is in the main module, QueryPattern considers only
// the main module and only the version "latest", without checking for other
// possible modules.
// QueryPattern always returns at least one QueryResult (which may be only
// modOnly) or a non-nil error.
export function query_pattern(mutable ld: &Loader, mutable ctx: context::Context, pattern: string, query: string, current: (string) -> string, allowed: AllowedFunc) -> ([QueryResult], &QueryResult, Error) {
    let mutable mod_only: &QueryResult = nil
    let mutable err: Error = nil
    let mutable span: &trace::Span = nil
    (ctx, span) = trace::start_span(ctx, "modload.QueryPattern " + pattern + " " + query)
    defer span.done()
    let mutable base = pattern
    let first_error = function(m: &search::Match) -> Error {
        if m.errs.length() == 0 {
            return nil
        }
        return m.errs[0]
    }
    let mutable match: (module_val::Version, [string], boolean) -> &search::Match = nil
    let match_pattern = pkgpattern::match_pattern(pattern)
    {
        let i = strings::index(pattern, "...")
        if i >= 0 {
            base = pathpkg::dir(pattern[..<i + 3])
            if base == "." {
                return (nil, nil, &WildcardInFirstElementError { pattern: pattern, query: query })
            }
            match = function(mod: module_val::Version, roots: [string], is_local: boolean) -> &search::Match {
                let m = search::new_match(pattern)
                match_packages(ld, ctx, m, imports::any_tags(), OMIT_STD, [mod])
                return m
            }
        } else {
            match = function(mod: module_val::Version, roots: [string], is_local: boolean) -> &search::Match {
                let mutable m = search::new_match(pattern)
                let mutable prefix = mod.path
                if ld.main_modules.contains(mod.path) {
                    prefix = ld.main_modules.path_prefix(module_val::Version { path: mod.path })
                }
                for root in roots {
                    {
                        let (_, ok, err) = dir_in_module(pattern, prefix, root, is_local)
                        if err != nil {
                            m.add_error(err)
                        } else if ok {
                            m.pkgs = [pattern]
                        }
                    }
                }
                return m
            }
        }
    }
    let mutable main_module_matches: [module_val::Version] = nil
    for main_module in ld.main_modules.versions() {
        let m = match(main_module, ld.mod_roots, true)
        if m.pkgs.length() > 0 {
            if query != "upgrade" and query != "patch" {
                return (nil, nil, &QueryMatchesPackagesInMainModuleError { pattern: pattern, query: query, packages: m.pkgs })
            }
            {
                let err = allowed(ctx, main_module)
                if err != nil {
                    return (nil, nil, fmt::errorf("internal error: package %s is in the main module (%s), but version is not allowed: %w", pattern, main_module.path, err))
                }
            }
            return ([QueryResult { mod: main_module, rev: &modfetch::RevInfo { version: main_module.version }, packages: m.pkgs }], nil, nil)
        }
        {
            let err = first_error(m)
            if err != nil {
                return (nil, nil, err)
            }
        }
        let mutable matches_main_module: boolean = false
        if match_pattern(main_module.path) {
            main_module_matches = main_module_matches.appending(main_module)
            matches_main_module = true
        }
        if (query == "upgrade" or query == "patch") and matches_main_module {
            {
                let err = allowed(ctx, main_module)
                if err == nil {
                    mod_only = &QueryResult { mod: main_module, rev: &modfetch::RevInfo { version: main_module.version } }
                }
            }
        }
    }
    let mutable results: [QueryResult] = nil
    let candidate_modules = module_prefixes_excluding_target(ld, base)
    if candidate_modules.length() == 0 {
        if mod_only != nil {
            return (nil, mod_only, nil)
        } else if main_module_matches.length() != 0 {
            return (nil, nil, &QueryMatchesMainModulesError {
                main_modules: main_module_matches,
                pattern: pattern,
                query: query,
                pattern_is_module: ld.main_modules.contains(pattern),
            })
        } else {
            return (nil, nil, &PackageNotInModuleError { main_modules: main_module_matches, query: query, pattern: pattern })
        }
    }
    err = modfetch::try_proxies(function(proxy: string) -> Error {
        let query_module = function(mutable ctx: context::Context, path: string) -> (QueryResult, Error) {
            let mutable r = QueryResult {}
            let mutable err: Error = nil
            let mutable span: &trace::Span = nil
            (ctx, span) = trace::start_span(ctx, "modload.QueryPattern.queryModule [" + proxy + "] " + path)
            defer span.done()
            let path_current = current(path)
            r.mod.path = path
            (r.rev, err) = query_proxy(ld, ctx, proxy, path, query, path_current, allowed, nil)
            if err != nil {
                return (r, err)
            }
            r.mod.version = r.rev.version
            if gover::is_toolchain(r.mod.path) {
                return (r, nil)
            }
            let mutable root: string = ""
            let mutable is_local: boolean = false
            (root, is_local, err) = fetch(ld, ctx, r.mod)
            if err != nil {
                return (r, err)
            }
            let m = match(r.mod, [root], is_local)
            r.packages = m.pkgs
            if r.packages.length() == 0 and not match_pattern(path) {
                {
                    let err = first_error(m)
                    if err != nil {
                        return (r, err)
                    }
                }
                let replacement_1 = replacement(ld, r.mod)
                return (r, &PackageNotInModuleError { mod: r.mod, replacement: replacement_1, query: query, pattern: pattern })
            }
            return (r, nil)
        }
        let (all_results, err) = query_prefix_modules(ld, ctx, candidate_modules, query_module)
        results = all_results[..<0]
        for r in all_results {
            if r.packages.length() == 0 {
                mod_only = &r
            } else {
                results = results.appending(r)
            }
        }
        return err
    })
    if main_module_matches.length() > 0 and results.length() == 0 and mod_only == nil and errors::is(err, fs::err_not_exist) {
        return (nil, nil, &QueryMatchesMainModulesError { pattern: pattern, query: query, pattern_is_module: ld.main_modules.contains(pattern) })
    }
    return (slices::clip(results), mod_only, err)
}

// module_prefixes_excluding_target returns all prefixes of path that may plausibly
// exist as a module, excluding targetPrefix but otherwise including path
// itself, sorted by descending length. Prefixes that are not valid module paths
// but are valid package paths (like "m" or "example.com/.gen") are included,
// since they might be replaced.
function module_prefixes_excluding_target(mutable ld: &Loader, mutable path: string) -> [string] {
    let mutable prefixes = ([string])::with_capacity(strings::count(path, "/") + 1)
    let mutable main_module_prefixes = ({string: boolean})::new()
    for m in ld.main_modules.versions() {
        main_module_prefixes[m.path] = true
    }
    loop {
        if not main_module_prefixes[path] {
            {
                let (_, _, ok) = module_val::split_path_version(path)
                if ok {
                    prefixes = prefixes.appending(path)
                }
            }
        }
        let j = strings::last_index_byte(path, '/')
        if j < 0 {
            break
        }
        path = path[..<j]
    }
    return prefixes
}

function query_prefix_modules(mutable ld: &Loader, mutable ctx: context::Context, candidate_modules: [string], query_module: (context::Context, string) -> (QueryResult, Error)) -> ([QueryResult], Error) {
    let mutable found: [QueryResult] = nil
    let mutable err: Error = nil
    let mutable span: &trace::Span = nil
    (ctx, span) = trace::start_span(ctx, "modload.queryPrefixModules")
    defer span.done()
    // If the path we're attempting is not in the module cache and we don't have a
    // fetch result cached either, we'll end up making a (potentially slow)
    // request to the proxy or (often even slower) the origin server.
    // To minimize latency, execute all of those requests in parallel.
    struct Result {
        export query_result: QueryResult,
        err: Error,
    }
    let mutable results = ([Result])::with_length(candidate_modules.length())
    let mutable wg = sync::WaitGroup {}
    wg.add(candidate_modules.length())
    for (i, p) in candidate_modules {
        let ctx = trace::start_goroutine(ctx)
        concurrently { function(p: string, mutable r: &Result) {
            (r.query_result, r.err) = query_module(ctx, p)
            wg.done()
        }(p, &results[i]) }
    }
    wg.wait()
    let mutable no_package: &PackageNotInModuleError = nil
    let mutable no_version: &NoMatchingVersionError = nil
    let mutable no_patch_base: &NoPatchBaseError = nil
    let mutable invalid_path: &module_val::InvalidPathError = nil
    let mutable invalid_version: Error = nil
    let mutable not_exist_err: Error = nil
    for r in results {
        {
            let r_err = r.err
            when r_err is {
                nil => {
                    found = found.appending(r.query_result)
                }
                &PackageNotInModuleError as r_err => {
                    if no_package == nil or ld.main_modules.contains(no_package.mod.path) {
                        no_package = r_err
                    }
                }
                &NoMatchingVersionError as r_err => {
                    if no_version == nil {
                        no_version = r_err
                    }
                }
                &NoPatchBaseError as r_err => {
                    if no_patch_base == nil {
                        no_patch_base = r_err
                    }
                }
                &module_val::InvalidPathError as r_err => {
                    if invalid_path == nil {
                        invalid_path = r_err
                    }
                }
                _ => {
                    if errors::is(r_err, fs::err_not_exist) {
                        if not_exist_err == nil {
                            not_exist_err = r_err
                        }
                    } else {
                        {
                            let (_, ok) = errors::as_type<&module_val::InvalidVersionError>(r_err)
                            if ok {
                                if invalid_version == nil {
                                    invalid_version = r_err
                                }
                            } else if err == nil {
                                if found.length() > 0 or no_package != nil {
                                } else {
                                    err = r.err
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    if found.length() == 0 and err == nil {
        when {
            no_package != nil => {
                err = no_package
            }
            no_version != nil => {
                err = no_version
            }
            no_patch_base != nil => {
                err = no_patch_base
            }
            invalid_path != nil => {
                err = invalid_path
            }
            invalid_version != nil => {
                err = invalid_version
            }
            not_exist_err != nil => {
                err = not_exist_err
            }
            _ => {
                panic("queryPrefixModules: no modules found, but no error detected")
            }
        }
    }
    return (found, err)
}

// A NoMatchingVersionError indicates that Query found a module at the requested
// path, but not at any versions satisfying the query string and allow-function.
// NOTE: NoMatchingVersionError MUST NOT implement Is(fs.ErrNotExist).
// If the module came from a proxy, that proxy had to return a successful status
// code for the versions it knows about, and thus did not have the opportunity
// to return a non-400 status code to suppress fallback.
export struct NoMatchingVersionError {
    query: string,
    current: string,
}

export function (e: &NoMatchingVersionError).error() -> string {
    let mutable current_suffix = ""
    if (e.query == "upgrade" or e.query == "patch") and e.current != "" and e.current != "none" {
        current_suffix = fmt::sprintf(" (current version is %s)", e.current)
    }
    return fmt::sprintf("no matching versions for query %q", e.query) + current_suffix
}

// A NoPatchBaseError indicates that Query was called with the query "patch"
// but with a current version of "" or "none".
export struct NoPatchBaseError {
    path: string,
}

export function (e: &NoPatchBaseError).error() -> string {
    return fmt::sprintf("can't query version \"patch\" of module %s: no existing version is required", e.path)
}

// A WildcardInFirstElementError indicates that a pattern passed to QueryPattern
// had a wildcard in its first path element, and therefore had no pattern-prefix
// modules to search in.
export struct WildcardInFirstElementError {
    export pattern: string,
    export query: string,
}

export function (e: &WildcardInFirstElementError).error() -> string {
    return fmt::sprintf("no modules to query for %s@%s because first path element contains a wildcard", e.pattern, e.query)
}

// A PackageNotInModuleError indicates that QueryPattern found a candidate
// module at the requested version, but that module did not contain any packages
// matching the requested pattern.
// NOTE: PackageNotInModuleError MUST NOT implement Is(fs.ErrNotExist).
// If the module came from a proxy, that proxy had to return a successful status
// code for the versions it knows about, and thus did not have the opportunity
// to return a non-400 status code to suppress fallback.
export struct PackageNotInModuleError {
    export main_modules: [module_val::Version],
    export mod: module_val::Version,
    export replacement: module_val::Version,
    export query: string,
    export pattern: string,
}

export function (e: &PackageNotInModuleError).error() -> string {
    if e.main_modules.length() > 0 {
        let mutable prefix = "workspace modules do"
        if e.main_modules.length() == 1 {
            prefix = fmt::sprintf("main module (%s) does", e.main_modules[0])
        }
        if strings::contains(e.pattern, "...") {
            return fmt::sprintf("%s not contain packages matching %s", prefix, e.pattern)
        }
        return fmt::sprintf("%s not contain package %s", prefix, e.pattern)
    }
    let mutable found = ""
    {
        let r = e.replacement
        if r.path != "" {
            let mutable replacement = r.path
            if r.version != "" {
                replacement = fmt::sprintf("%s@%s", r.path, r.version)
            }
            if e.query == e.mod.version {
                found = fmt::sprintf(" (replaced by %s)", replacement)
            } else {
                found = fmt::sprintf(" (%s, replaced by %s)", e.mod.version, replacement)
            }
        } else if e.query != e.mod.version {
            found = fmt::sprintf(" (%s)", e.mod.version)
        }
    }
    if strings::contains(e.pattern, "...") {
        return fmt::sprintf("module %s@%s found%s, but does not contain packages matching %s", e.mod.path, e.query, found, e.pattern)
    }
    return fmt::sprintf("module %s@%s found%s, but does not contain package %s", e.mod.path, e.query, found, e.pattern)
}

export function (e: &PackageNotInModuleError).import_path() -> string {
    if not strings::contains(e.pattern, "...") {
        return e.pattern
    }
    return ""
}

// version_has_go_mod returns whether a version has a go.mod file.
// versionHasGoMod fetches the go.mod file (possibly a fake) and true if it
// contains anything other than a module directive with the same path. When a
// module does not have a real go.mod file, the go command acts as if it had one
// that only contained a module directive. Normal go.mod files created after
// 1.12 at least have a go directive.
// This function is a heuristic, since it's possible to commit a file that would
// pass this test. However, we only need a heuristic for determining whether
// +incompatible versions may be "latest", which is what this function is used
// for.
// This heuristic is useful for two reasons: first, when using a proxy,
// this lets us fetch from the .mod endpoint which is much faster than the .zip
// endpoint. The .mod file is used anyway, even if the .zip file contains a
// go.mod with different content. Second, if we don't fetch the .zip, then
// we don't need to verify it in go.sum. This makes 'go list -m -u' faster
// and simpler.
function version_has_go_mod(ld: &Loader, _: context::Context, m: module_val::Version) -> (boolean, Error) {
    let (_, data, err) = raw_go_mod_data(ld, m)
    if err != nil {
        return (false, err)
    }
    let is_fake = bytes::equal(data, modfetch::legacy_go_mod(m.path))
    return (not is_fake, nil)
}

// A versionRepo is a subset of modfetch.Repo that can report information about
// available versions, but cannot fetch specific source files.
interface VersionRepo {
    function module_path() -> string
    function check_reuse(_: context::Context, _: &codehost::Origin) -> Error
    function versions(ctx: context::Context, prefix: string) -> (&modfetch::Versions, Error)
    function stat(ctx: context::Context, rev: string) -> (&modfetch::RevInfo, Error)
    function latest(ctx: context::Context) -> (&modfetch::RevInfo, Error)
}

function lookup_repo(mutable ld: &Loader, ctx: context::Context, proxy: string, path: string) -> (VersionRepo, Error) {
    let mutable repo: VersionRepo = nil
    let mutable err: Error = nil
    if path != "go" and path != "toolchain" {
        err = module_val::check_path(path)
    }
    if err == nil {
        repo = ld.fetcher().lookup(ctx, proxy, path)
    } else {
        repo = EmptyRepo { path: path, err: err }
    }
    if ld.main_modules == nil {
        return (repo, err)
    } else {
        {
            let (_, ok) = ld.main_modules.highest_replaced()[path]
            if ok {
                return (&ReplacementRepo { repo: repo, ld: ld }, nil)
            }
        }
    }
    return (repo, err)
}

// An emptyRepo is a versionRepo that contains no versions.
struct EmptyRepo {
    path: string,
    err: Error,
}

export function (er: EmptyRepo).module_path() -> string {
    return er.path
}

export function (er: EmptyRepo).check_reuse(ctx: context::Context, old: &codehost::Origin) -> Error {
    return fmt::errorf("empty repo")
}

export function (er: EmptyRepo).versions(ctx: context::Context, prefix: string) -> (&modfetch::Versions, Error) {
    return (&modfetch::Versions {}, nil)
}

export function (er: EmptyRepo).stat(ctx: context::Context, rev: string) -> (&modfetch::RevInfo, Error) {
    return (nil, er.err)
}

export function (er: EmptyRepo).latest(ctx: context::Context) -> (&modfetch::RevInfo, Error) {
    return (nil, er.err)
}

// A replacementRepo augments a versionRepo to include the replacement versions
// (if any) found in the main module's go.mod file.
// A replacementRepo suppresses "not found" errors for otherwise-nonexistent
// modules, so a replacementRepo should only be constructed for a module that
// actually has one or more valid replacements.
struct ReplacementRepo {
    repo: VersionRepo,
    ld: &Loader,
}

export function (rr: &ReplacementRepo).module_path() -> string {
    return rr.repo.module_path()
}

export function (rr: &ReplacementRepo).check_reuse(ctx: context::Context, old: &codehost::Origin) -> Error {
    return fmt::errorf("replacement repo")
}

// ReplacementRepo.versions returns the versions from rr.repo augmented with any matching
// replacement versions.
export function (mutable rr: &ReplacementRepo).versions(ctx: context::Context, prefix: string) -> (&modfetch::Versions, Error) {
    let (mutable repo_versions, err) = rr.repo.versions(ctx, prefix)
    if err != nil {
        if not errors::is(err, os::err_not_exist) {
            return (nil, err)
        }
        repo_versions = &modfetch::Versions {}
    }
    let mutable versions = repo_versions.list
    for mm in rr.ld.main_modules.versions() {
        {
            let index = rr.ld.main_modules.index(mm)
            if index != nil and index.replace.length() > 0 {
                let path = rr.module_path()
                for m in index.replace.keys() {
                    if m.path == path and strings::has_prefix(m.version, prefix) and m.version != "" and not module_val::is_pseudo_version(m.version) {
                        versions = versions.appending(m.version)
                    }
                }
            }
        }
    }
    if versions.length() == repo_versions.list.length() {
        return (repo_versions, nil)
    }
    let path = rr.module_path()
    sort::slice(versions, function(i: integer, j: integer) -> boolean {
        return gover::mod_compare(path, versions[i], versions[j]) < 0
    })
    str::uniq(&versions)
    return (&modfetch::Versions { list: versions }, nil)
}

export function (mutable rr: &ReplacementRepo).stat(ctx: context::Context, rev: string) -> (&modfetch::RevInfo, Error) {
    let (info, err) = rr.repo.stat(ctx, rev)
    if err == nil {
        return (info, err)
    }
    let mutable has_replacements: boolean = false
    for v in rr.ld.main_modules.versions() {
        {
            let index = rr.ld.main_modules.index(v)
            if index != nil and index.replace.length() > 0 {
                has_replacements = true
            }
        }
    }
    if not has_replacements {
        return (info, err)
    }
    let mutable v = module_val::canonical_version(rev)
    if v != rev {
        return (info, err)
    }
    let path = rr.module_path()
    let (_, path_major, ok) = module_val::split_path_version(path)
    if ok and path_major == "" {
        {
            let err = module_val::check_path_major(v, path_major)
            if err != nil and semver::build(v) == "" {
                v += "+incompatible"
            }
        }
    }
    {
        let r = replacement(rr.ld, module_val::Version { path: path, version: v })
        if r.path == "" {
            return (info, err)
        }
    }
    return rr.replacement_stat(v)
}

export function (mutable rr: &ReplacementRepo).latest(ctx: context::Context) -> (&modfetch::RevInfo, Error) {
    let (info, err) = rr.repo.latest(ctx)
    let path = rr.module_path()
    {
        let (mutable v, ok) = rr.ld.main_modules.highest_replaced()[path]
        if ok {
            if v == "" {
                {
                    let (_, path_major, ok) = module_val::split_path_version(path)
                    if ok and path_major.length() > 0 {
                        v = module_val::pseudo_version(path_major[1..], "", time::Time {}, "000000000000")
                    } else {
                        v = module_val::pseudo_version("v0", "", time::Time {}, "000000000000")
                    }
                }
            }
            if err != nil or gover::mod_compare(path, v, info.version) > 0 {
                return rr.replacement_stat(v)
            }
        }
    }
    return (info, err)
}

function (rr: &ReplacementRepo).replacement_stat(v: string) -> (&modfetch::RevInfo, Error) {
    let mutable rev = &modfetch::RevInfo { version: v }
    if module_val::is_pseudo_version(v) {
        (rev.time, _) = module_val::pseudo_version_time(v)
        (rev.short, _) = module_val::pseudo_version_rev(v)
    }
    return (rev, nil)
}

// A QueryMatchesMainModulesError indicates that a query requests
// a version of the main module that cannot be satisfied.
// (The main module's version cannot be changed.)
export struct QueryMatchesMainModulesError {
    export main_modules: [module_val::Version],
    export pattern: string,
    export query: string,
    export pattern_is_module: boolean,
}

export function (e: &QueryMatchesMainModulesError).error() -> string {
    if e.pattern_is_module {
        return fmt::sprintf("can't request version %q of the main module (%s)", e.query, e.pattern)
    }
    let mutable plural = ""
    let mutable main_module_paths = ([string])::with_length(e.main_modules.length())
    for i in 0..<e.main_modules.length() {
        main_module_paths[i] = e.main_modules[i].path
    }
    if e.main_modules.length() > 1 {
        plural = "s"
    }
    return fmt::sprintf("can't request version %q of pattern %q that includes the main module%s (%s)", e.query, e.pattern, plural, strings::join(main_module_paths, ", "))
}

// A QueryUpgradesAllError indicates that a query requests
// an upgrade on the all pattern.
// (The main module's version cannot be changed.)
export struct QueryUpgradesAllError {
    export main_modules: [module_val::Version],
    export query: string,
}

export function (e: &QueryUpgradesAllError).error() -> string {
    let mutable plural: string = ""
    if e.main_modules.length() != 1 {
        plural = "s"
    }
    return fmt::sprintf("can't request version %q of pattern \"all\" that includes the main module%s", e.query, plural)
}

// A QueryMatchesPackagesInMainModuleError indicates that a query cannot be
// satisfied because it matches one or more packages found in the main module.
export struct QueryMatchesPackagesInMainModuleError {
    export pattern: string,
    export query: string,
    export packages: [string],
}

export function (e: &QueryMatchesPackagesInMainModuleError).error() -> string {
    if e.packages.length() > 1 {
        return fmt::sprintf("pattern %s matches %d packages in the main module, so can't request version %s", e.pattern, e.packages.length(), e.query)
    }
    if search::is_meta_package(e.pattern) or strings::contains(e.pattern, "...") {
        return fmt::sprintf("pattern %s matches package %s in the main module, so can't request version %s", e.pattern, e.packages[0], e.query)
    }
    return fmt::sprintf("package %s is in the main module, so can't request version %s", e.packages[0], e.query)
}
