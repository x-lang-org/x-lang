// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modget/query.go
module modget

import fmt
import path.filepath
import regexp
import strings
import sync
import unicode.utf8
import cmd.go.internal.base
import cmd.go.internal.gover
import cmd.go.internal.modload
import cmd.go.internal.search
import cmd.go.internal.str
import cmd.internal.pkgpattern
import "golang.org/x/mod/module" as module_val

// A query describes a command-line argument and the modules and/or packages
// to which that argument may resolve..
struct Query {
    raw: string,
    raw_version: string,
    pattern: string,
    pattern_is_local: boolean,
    version: string,
    match_wildcard: (string) -> boolean,
    can_match_wildcard_in_module: (string) -> boolean,
    conflict: &Query,
    candidates: [PathSet],
    candidates_mu: sync::Mutex,
    path_seen: sync::Map,
    resolved: [module_val::Version],
    matches_packages: boolean,
}

// A pathSet describes the possible options for resolving a specific path
// to a package and/or module.
struct PathSet {
    path: string,
    pkg_mods: [module_val::Version],
    mod: module_val::Version,
    err: Error,
}

// err_set returns a pathSet containing the given error.
function err_set(err: Error) -> PathSet {
    return PathSet { err: err }
}

// new_query returns a new query parsed from the raw argument,
// which must be either path or path@version.
function new_query(ld: &modload::Loader, raw: string) -> (&Query, Error) {
    let (pattern, raw_vers, found, err) = modload::parse_path_version(raw)
    if err != nil {
        return (nil, err)
    }
    if found and (strings::contains(raw_vers, "@") or raw_vers == "") {
        return (nil, fmt::errorf("invalid module version syntax %q", raw))
    }
    let mutable version = raw_vers
    if version == "" {
        if get_u.version == "" {
            version = "upgrade"
        } else {
            version = get_u.version
        }
    }
    let mutable q = &Query {
        raw: raw,
        raw_version: raw_vers,
        pattern: pattern,
        pattern_is_local: filepath::is_abs(pattern) or search::is_relative_path(pattern),
        version: version,
    }
    if strings::contains(q.pattern, "...") {
        q.match_wildcard = pkgpattern::match_pattern(q.pattern)
        q.can_match_wildcard_in_module = pkgpattern::tree_can_match_pattern(q.pattern)
    }
    {
        let err = q.validate(ld)
        if err != nil {
            return (q, err)
        }
    }
    return (q, nil)
}

// Query.validate reports a non-nil error if q is not sensible and well-formed.
function (q: &Query).validate(mutable ld: &modload::Loader) -> Error {
    if q.pattern_is_local {
        if q.raw_version != "" {
            return fmt::errorf("can't request explicit version %q of path %q in main module", q.raw_version, q.pattern)
        }
        return nil
    }
    if q.pattern == "all" {
        if not ld.has_mod_root() {
            return fmt::errorf("cannot match \"all\": %v", modload::new_no_main_modules_error(ld))
        }
        if not version_ok_for_main_module(q.version) {
            return &modload::QueryUpgradesAllError { main_modules: ld.main_modules.versions(), query: q.version }
        }
    }
    if search::is_meta_package(q.pattern) and q.pattern != "all" {
        if q.pattern != q.raw {
            if q.pattern == "tool" {
                return fmt::errorf("can't request explicit version of \"tool\" pattern")
            }
            return fmt::errorf("can't request explicit version of standard-library pattern %q", q.pattern)
        }
    }
    return nil
}

// Query.string returns the original argument from which q was parsed.
export function (q: &Query).string() -> string {
    return q.raw
}

// Query.resolved_string returns a string describing m as a resolved match for q.
export function (mutable q: &Query).resolved_string(m: module_val::Version) -> string {
    if m.path != q.pattern {
        if m.version != q.version {
            return fmt::sprintf("%v (matching %s@%s)", m, q.pattern, q.version)
        }
        return fmt::sprintf("%v (matching %v)", m, q)
    }
    if m.version != q.version {
        return fmt::sprintf("%s@%s (%s)", q.pattern, q.version, m.version)
    }
    return q.string()
}

// Query.is_wildcard reports whether q is a pattern that can match multiple paths.
function (q: &Query).is_wildcard() -> boolean {
    return q.match_wildcard != nil or (q.pattern_is_local and strings::contains(q.pattern, "..."))
}

// Query.matches_path reports whether the given path matches q.pattern.
function (q: &Query).matches_path(path: string) -> boolean {
    if q.match_wildcard != nil and not gover::is_toolchain(path) {
        return q.match_wildcard(path)
    }
    return path == q.pattern
}

// Query.can_match_in_module reports whether the given module path can potentially
// contain q.pattern.
function (q: &Query).can_match_in_module(m_path: string) -> boolean {
    if gover::is_toolchain(m_path) {
        return false
    }
    if q.can_match_wildcard_in_module != nil {
        return q.can_match_wildcard_in_module(m_path)
    }
    return str::has_path_prefix(q.pattern, m_path)
}

// Query.path_once invokes f to generate the pathSet for the given path,
// if one is still needed.
// Note that, unlike sync.Once, pathOnce does not guarantee that a concurrent
// call to f for the given path has completed on return.
// pathOnce is safe for concurrent use by multiple tasks, but note that
// multiple concurrent calls will result in the sets being added in
// nondeterministic order.
function (mutable q: &Query).path_once(path: string, f: () -> PathSet) {
    {
        let (_, dup) = q.path_seen.load_or_store(path, nil)
        if dup {
            return
        }
    }
    let mutable cs = f()
    if cs.pkg_mods.length() > 0 or cs.mod != module_val::Version {} or cs.err != nil {
        cs.path = path
        q.candidates_mu.lock()
        q.candidates = q.candidates.appending(cs)
        q.candidates_mu.unlock()
    }
}

// report_error logs err concisely using base.Errorf.
function report_error(mutable q: &Query, err: Error) {
    let err_str = err.error()
    if not utf8::valid_string(q.pattern) or not utf8::valid_string(q.version) {
        base::errorf("go: %s", err_str)
        return
    }
    let mutable pattern_re = regexp::must_compile("(?m)(?:[ \t(\"`]|^)" + regexp::quote_meta(q.pattern) + "(?:[ @:;)\"`]|$)")
    if pattern_re.match_string(err_str) {
        if q.raw_version == "" {
            base::errorf("go: %s", err_str)
            return
        }
        let mutable version_re = regexp::must_compile("(?m)(?:[ @(\"`]|^)" + regexp::quote_meta(q.version) + "(?:[ :;)\"`]|$)")
        if version_re.match_string(err_str) {
            base::errorf("go: %s", err_str)
            return
        }
    }
    {
        let qs = q.string()
        if qs != "" {
            base::errorf("go: %s: %s", qs, err_str)
        } else {
            base::errorf("go: %s", err_str)
        }
    }
}

function report_conflict(mutable pq: &Query, m: module_val::Version, mutable conflict: VersionReason) {
    if pq.conflict != nil {
        return
    }
    pq.conflict = conflict.reason
    let mutable proposed = VersionReason { version: m.version, reason: pq }
    if pq.is_wildcard() and not conflict.reason.is_wildcard() {
        (proposed, conflict) = (conflict, proposed)
    }
    report_error(pq, &ConflictError { m_path: m.path, proposed: proposed, conflict: conflict })
}

struct ConflictError {
    m_path: string,
    proposed: VersionReason,
    conflict: VersionReason,
}

export function (e: &ConflictError).error() -> string {
    let arg_str = function(mutable q: &Query, v: string) -> string {
        if v != q.version {
            return fmt::sprintf("%s@%s (%s)", q.pattern, q.version, v)
        }
        return q.string()
    }
    let pq = e.proposed.reason
    let rq = e.conflict.reason
    let mutable mod_detail = ""
    if e.m_path != pq.pattern {
        mod_detail = fmt::sprintf("for module %s, ", e.m_path)
    }
    return fmt::sprintf("%s%s conflicts with %s", mod_detail, arg_str(pq, e.proposed.version), arg_str(rq, e.conflict.version))
}

function version_ok_for_main_module(version: string) -> boolean {
    return version == "upgrade" or version == "patch"
}
