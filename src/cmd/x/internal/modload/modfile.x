// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/modload/modfile.x
module modload

import context
import errors
import fmt
import os
import path.filepath
import strings
import sync
import unicode
import cmd.x.internal.base
import cmd.x.internal.cfg
import cmd.x.internal.fsys
import cmd.x.internal.gover
import cmd.x.internal.lockedfile
import cmd.x.internal.modfetch
import cmd.x.internal.trace
import cmd.internal.par
import "golang.org/x/mod/modfile"
import "golang.org/x/mod/module" as module_val

// read_mod_file reads and parses the mod file at gomod. ReadModFile properly applies the
// overlay, locks the file while reading, and applies fix, if applicable.
export function read_mod_file(gomod: string, fix: modfile::VersionFixer) -> ([byte], &modfile::File, Error) {
    let mutable data: [byte] = nil
    let mutable f: &modfile::File = nil
    let mutable err: Error = nil
    if fsys::replaced(gomod) {
        (data, err) = os::read_file(fsys::actual(gomod))
    } else {
        (data, err) = lockedfile::read(gomod)
    }
    if err != nil {
        return (nil, nil, err)
    }
    (f, err) = modfile::parse(gomod, data, fix)
    if err != nil {
        let (f, lax_err) = modfile::parse_lax(gomod, data, fix)
        if lax_err == nil {
            if f.go != nil and gover::compare(f.go.version, gover::local()) > 0 {
                let mutable toolchain = ""
                if f.toolchain != nil {
                    toolchain = f.toolchain.name
                }
                return (nil, nil, &gover::TooNewError { what: base::short_path(gomod), go_version: f.go.version, toolchain: toolchain })
            }
        }
        return (nil, nil, fmt::errorf("errors parsing %s:\n%w", base::short_path(gomod), short_path_error_list(err)))
    }
    if f.go != nil and gover::compare(f.go.version, gover::local()) > 0 {
        let mutable toolchain = ""
        if f.toolchain != nil {
            toolchain = f.toolchain.name
        }
        return (nil, nil, &gover::TooNewError { what: base::short_path(gomod), go_version: f.go.version, toolchain: toolchain })
    }
    if f.module == nil {
        return (nil, nil, fmt::errorf("error reading %s: missing module declaration. To specify the module path:\n\tgo mod edit -module=example.com/mod", base::short_path(gomod)))
    } else {
        {
            let err = check_reserved_module_path(f.module.mod.path)
            if err != nil {
                return (nil, nil, fmt::errorf("error reading %s: invalid module path: %q", base::short_path(gomod), f.module.mod.path))
            }
        }
    }
    return (data, f, err)
}

function short_path_error_list(err: Error) -> Error {
    {
        let (mutable el, ok) = errors::as_type<modfile::ErrorList>(err)
        if ok {
            for i in 0..<el.length() {
                el[i].filename = base::short_path(el[i].filename)
            }
        }
    }
    return err
}

// A modFileIndex is an index of data corresponding to a modFile
// at a specific point in time.
struct ModFileIndex {
    data: [byte],
    data_needs_fix: boolean,
    module: module_val::Version,
    go_version: string,
    toolchain: string,
    require: {module_val::Version: RequireMeta},
    replace: {module_val::Version: module_val::Version},
    exclude: {module_val::Version: boolean},
    ignore: [string],
}

struct RequireMeta {
    indirect: boolean,
}

// A modPruning indicates whether transitive dependencies of Go 1.17 dependencies
// are pruned out of the module subgraph rooted at a given module.
// (See https://golang.org/ref/mod#graph-pruning.)
type ModPruning = uint8

const PRUNED: ModPruning = 0

const UNPRUNED: ModPruning = 1

const WORKSPACE: ModPruning = 2

export function (p: ModPruning).string() -> string {
    when p is {
        PRUNED => {
            return "pruned"
        }
        UNPRUNED => {
            return "unpruned"
        }
        WORKSPACE => {
            return "workspace"
        }
        _ => {
            return fmt::sprintf("%T(%d)", p, p)
        }
    }
}

function pruning_for_go_version(go_version: string) -> ModPruning {
    if strings::has_prefix(go_version, "0.") {
        return PRUNED
    }
    if gover::compare(go_version, gover::EXPLICIT_INDIRECT_VERSION) < 0 {
        return UNPRUNED
    }
    return PRUNED
}

// Loader.check_allowed returns an error equivalent to ErrDisallowed if m is excluded by
// the main module's go.mod or retracted by its author. Most version queries use
// this to filter out versions that should not be used.
export function (mutable ld: &Loader).check_allowed(ctx: context::Context, m: module_val::Version) -> Error {
    {
        let err = ld.check_exclusions(ctx, m)
        if err != nil {
            return err
        }
    }
    {
        let err = ld.check_retractions(ctx, m)
        if err != nil {
            return err
        }
    }
    return nil
}

// err_disallowed is returned by version predicates passed to Query and similar
// functions to indicate that a version should not be considered.
export let err_disallowed = errors::new("disallowed module version")

// Loader.check_exclusions returns an error equivalent to ErrDisallowed if module m is
// excluded by the main module's go.mod file.
export function (mutable ld: &Loader).check_exclusions(ctx: context::Context, m: module_val::Version) -> Error {
    for main_module in ld.main_modules.versions() {
        {
            let index = ld.main_modules.index(main_module)
            if index != nil and index.exclude[m] {
                return module_val::version_error(m, err_excluded)
            }
        }
    }
    return nil
}

let err_excluded = &ExcludedError {}

struct ExcludedError {}

export function (e: &ExcludedError).error() -> string {
    return "excluded by go.mod"
}

export function (e: &ExcludedError).is(err: Error) -> boolean {
    return err == err_disallowed
}

// Loader.check_retractions returns an error if module m has been retracted by
// its author.
export function (ld: &Loader).check_retractions(ctx: context::Context, m: module_val::Version) -> Error {
    let mutable err: Error = nil
    defer function() {
        if err == nil {
            return
        }
        {
            let (_, ok) = errors::as_type<&ModuleRetractedError>(err)
            if ok {
                return
            }
        }
        {
            let (m_err, ok) = errors::as_type<&module_val::ModuleError>(err)
            if ok {
                err = m_err.err
            }
        }
        err = &RetractionLoadingError { m: m, err: err }
    }()
    if m.version == "" {
        return nil
    }
    {
        let repl = replacement(ld, module_val::Version { path: m.path })
        if repl.path != "" {
            return nil
        }
    }
    let mutable rm = module_val::Version {}
    (rm, err) = query_latest_version_ignoring_retractions(ld, ctx, m.path)
    if err != nil {
        return err
    }
    let mutable summary: &ModFileSummary = nil
    (summary, err) = raw_go_mod_summary(ld, rm)
    if err != nil and not errors::is(err, gover::err_too_new) {
        return err
    }
    let mutable rationale: [string] = nil
    let mutable is_retracted = false
    for r in summary.retract {
        if gover::mod_compare(m.path, r.version_interval.low, m.version) <= 0 and gover::mod_compare(m.path, m.version, r.version_interval.high) <= 0 {
            is_retracted = true
            if r.rationale != "" {
                rationale = rationale.appending(r.rationale)
            }
        }
    }
    if is_retracted {
        return module_val::version_error(m, &ModuleRetractedError { rationale: rationale })
    }
    return nil
}

export struct ModuleRetractedError {
    export rationale: [string],
}

export function (e: &ModuleRetractedError).error() -> string {
    let mutable msg = "retracted by module author"
    if e.rationale.length() > 0 {
        msg += ": " + short_message(e.rationale[0], "retracted by module author")
    }
    return msg
}

export function (e: &ModuleRetractedError).is(err: Error) -> boolean {
    return err == err_disallowed
}

struct RetractionLoadingError {
    m: module_val::Version,
    err: Error,
}

export function (e: &RetractionLoadingError).error() -> string {
    return fmt::sprintf("loading module retractions for %v: %v", e.m, e.err)
}

export function (e: &RetractionLoadingError).unwrap() -> Error {
    return e.err
}

// short_message returns a string from go.mod (for example, a retraction
// rationale or deprecation message) that is safe to print in a terminal.
// If the given string is empty, ShortMessage returns the given default. If the
// given string is too long or contains non-printable characters, ShortMessage
// returns a hard-coded string.
export function short_message(mutable message: string, empty_default: string) -> string {
    const MAX_LEN = 500
    {
        let i = strings::index(message, "\n")
        if i >= 0 {
            message = message[..<i]
        }
    }
    message = strings::trim_space(message)
    if message == "" {
        return empty_default
    }
    if message.length() > MAX_LEN {
        return "(message omitted: too long)"
    }
    for r in message {
        if not unicode::is_graphic(r) and not unicode::is_space(r) {
            return "(message omitted: contains non-printable characters)"
        }
    }
    return message
}

// check_deprecation returns a deprecation message from the go.mod file of the
// latest version of the given module. Deprecation messages are comments
// before or on the same line as the module directives that start with
// "Deprecated:" and run until the end of the paragraph.
// CheckDeprecation returns an error if the message can't be loaded.
// CheckDeprecation returns "", nil if there is no deprecation message.
export function check_deprecation(ld: &Loader, ctx: context::Context, m: module_val::Version) -> (string, Error) {
    let mutable err: Error = nil
    defer function() {
        if err != nil {
            err = fmt::errorf("loading deprecation for %s: %w", m.path, err)
        }
    }()
    if m.version == "" {
        return ("", nil)
    }
    {
        let repl = replacement(ld, module_val::Version { path: m.path })
        if repl.path != "" {
            return ("", nil)
        }
    }
    let mutable latest = module_val::Version {}
    (latest, err) = query_latest_version_ignoring_retractions(ld, ctx, m.path)
    if err != nil {
        return ("", err)
    }
    let mutable summary: &ModFileSummary = nil
    (summary, err) = raw_go_mod_summary(ld, latest)
    if err != nil and not errors::is(err, gover::err_too_new) {
        return ("", err)
    }
    return (summary.deprecated, nil)
}

function replacement_inner(mod: module_val::Version, replace: {module_val::Version: module_val::Version}) -> (string, module_val::Version, boolean) {
    {
        let (r, ok) = replace[mod]
        if ok {
            return (mod.version, r, true)
        }
    }
    {
        let (r, ok) = replace[module_val::Version { path: mod.path }]
        if ok {
            return ("", r, true)
        }
    }
    return ("", module_val::Version {}, false)
}

// replacement returns the replacement for mod, if any. If the path in the
// module.Version is relative it's relative to the single main module outside
// workspace mode, or the workspace's directory in workspace mode.
export function replacement(ld: &Loader, mod: module_val::Version) -> module_val::Version {
    let (r, found_mod_root, _) = replacement_from(ld, mod)
    return canonicalize_replace_path(ld, r, found_mod_root)
}

// replacement_from returns the replacement for mod, if any, the modroot of the replacement if it appeared in a go.mod,
// and the source of the replacement. The replacement is relative to the go.work or go.mod file it appears in.
function replacement_from(mutable ld: &Loader, mod: module_val::Version) -> (module_val::Version, string, string) {
    let found_from = ""
    let mutable found = module_val::Version {}
    let mutable found_mod_root = ""
    if ld.main_modules == nil {
        return (module_val::Version {}, "", "")
    } else if ld.main_modules.contains(mod.path) and mod.version == "" {
        return (module_val::Version {}, "", "")
    }
    {
        let (_, r, ok) = replacement_inner(mod, ld.main_modules.work_file_replace_map())
        if ok {
            return (r, "", ld.work_file_path)
        }
    }
    for v in ld.main_modules.versions() {
        {
            let index = ld.main_modules.index(v)
            if index != nil {
                {
                    let (from, r, ok) = replacement_inner(mod, index.replace)
                    if ok {
                        let mod_root = ld.main_modules.mod_root(v)
                        if found_mod_root != "" and found_from != from and found != r {
                            base::errorf("conflicting replacements found for %v in workspace modules defined by %v and %v", mod, mod_file_path(found_mod_root), mod_file_path(mod_root))
                            return (found, found_mod_root, mod_file_path(found_mod_root))
                        }
                        (found, found_mod_root) = (r, mod_root)
                    }
                }
            }
        }
    }
    return (found, found_mod_root, mod_file_path(found_mod_root))
}

function replace_relative_to(mutable ld: &Loader) -> string {
    {
        let work_file_path_1 = work_file_path(ld)
        if work_file_path_1 != "" {
            return filepath::dir(work_file_path_1)
        }
    }
    return ld.main_modules.mod_root(ld.main_modules.must_get_single_main_module(ld))
}

// canonicalize_replace_path ensures that relative, on-disk, replaced module paths
// are relative to the workspace directory (in workspace mode) or to the module's
// directory (in module mode, as they already are).
function canonicalize_replace_path(ld: &Loader, r: module_val::Version, mod_root: string) -> module_val::Version {
    if filepath::is_abs(r.path) or r.version != "" or mod_root == "" {
        return r
    }
    let work_file_path_1 = work_file_path(ld)
    if work_file_path_1 == "" {
        return r
    }
    let abs = filepath::join(mod_root, r.path)
    {
        let (rel, err) = filepath::rel(filepath::dir(work_file_path_1), abs)
        if err == nil {
            return module_val::Version { path: to_directory_path(rel), version: r.version }
        }
    }
    return module_val::Version { path: to_directory_path(abs), version: r.version }
}

// resolve_replacement returns the module actually used to load the source code
// for m: either m itself, or the replacement for m (iff m is replaced).
// It also returns the modroot of the module providing the replacement if
// one was found.
function resolve_replacement(ld: &Loader, m: module_val::Version) -> module_val::Version {
    {
        let r = replacement(ld, m)
        if r.path != "" {
            return r
        }
    }
    return m
}

function to_replace_map(replacements: [&modfile::Replace]) -> {module_val::Version: module_val::Version} {
    let mutable replace_map = ({module_val::Version: module_val::Version})::with_capacity(replacements.length())
    for r in replacements {
        {
            let (prev, dup) = replace_map[r.old]
            if dup and prev != r.new {
                base::fatalf("go: conflicting replacements for %v:\n\t%v\n\t%v", r.old, prev, r.new)
            }
        }
        replace_map[r.old] = r.new
    }
    return replace_map
}

// index_mod_file rebuilds the index of modFile.
// If modFile has been changed since it was first read,
// modFile.Cleanup must be called before indexModFile.
function index_mod_file(data: [byte], mod_file: &modfile::File, mod: module_val::Version, needs_fix: boolean) -> &ModFileIndex {
    let mutable i = &ModFileIndex {}
    i.data = data
    i.data_needs_fix = needs_fix
    i.module = module_val::Version {}
    if mod_file.module != nil {
        i.module = mod_file.module.mod
    }
    i.go_version = ""
    if mod_file.go == nil {
        raw_go_version.store(mod, "")
    } else {
        i.go_version = mod_file.go.version
        raw_go_version.store(mod, mod_file.go.version)
    }
    if mod_file.toolchain != nil {
        i.toolchain = mod_file.toolchain.name
    }
    i.require = ({module_val::Version: RequireMeta})::with_capacity(mod_file.require.length())
    for r in mod_file.require {
        i.require[r.mod] = RequireMeta { indirect: r.indirect }
    }
    i.replace = to_replace_map(mod_file.replace)
    i.exclude = ({module_val::Version: boolean})::with_capacity(mod_file.exclude.length())
    for x in mod_file.exclude {
        i.exclude[x.mod] = true
    }
    if mod_file.ignore != nil {
        for x in mod_file.ignore {
            i.ignore = i.ignore.appending(x.path)
        }
    }
    return i
}

// ModFileIndex.mod_file_is_dirty reports whether the go.mod file differs meaningfully
// from what was indexed.
// If modFile has been changed (even cosmetically) since it was first read,
// modFile.Cleanup must be called before modFileIsDirty.
function (i: &ModFileIndex).mod_file_is_dirty(mod_file: &modfile::File) -> boolean {
    if i == nil {
        return mod_file != nil
    }
    if i.data_needs_fix {
        return true
    }
    if mod_file.module == nil {
        if i.module != module_val::Version {} {
            return true
        }
    } else if mod_file.module.mod != i.module {
        return true
    }
    let mutable go_v: string = ""
    let mutable toolchain: string = ""
    if mod_file.go != nil {
        go_v = mod_file.go.version
    }
    if mod_file.toolchain != nil {
        toolchain = mod_file.toolchain.name
    }
    if go_v != i.go_version or toolchain != i.toolchain or mod_file.require.length() != i.require.length() or mod_file.replace.length() != i.replace.length() or mod_file.exclude.length() != i.exclude.length() {
        return true
    }
    for r in mod_file.require {
        {
            let (meta, ok) = i.require[r.mod]
            if not ok {
                return true
            } else if r.indirect != meta.indirect {
                if cfg::build_mod == "readonly" {
                } else {
                    return true
                }
            }
        }
    }
    for r in mod_file.replace {
        if r.new != i.replace[r.old] {
            return true
        }
    }
    for x in mod_file.exclude {
        if not i.exclude[x.mod] {
            return true
        }
    }
    return false
}

// raw_go_version records the Go version parsed from each module's go.mod file.
// If a module is replaced, the version of the replacement is keyed by the
// replacement module.Version, not the version being replaced.
let mutable raw_go_version: sync::Map

// A modFileSummary is a summary of a go.mod file for which we do not need to
// retain complete information — for example, the go.mod file of a dependency
// module.
struct ModFileSummary {
    module: module_val::Version,
    go_version: string,
    toolchain: string,
    ignore: [string],
    pruning: ModPruning,
    require: [module_val::Version],
    retract: [Retraction],
    deprecated: string,
}

// A retraction consists of a retracted version interval and rationale.
// retraction is like modfile.Retract, but it doesn't point to the syntax tree.
struct Retraction {
    export version_interval: modfile::VersionInterval,
    export rationale: string,
}

// go_mod_summary returns a summary of the go.mod file for module m,
// taking into account any replacements for m, exclusions of its dependencies,
// and/or vendoring.
// m must be a version in the module graph, reachable from the Target module.
// In readonly mode, the go.sum file must contain an entry for m's go.mod file
// (or its replacement). goModSummary must not be called for the Target module
// itself, as its requirements may change. Use rawGoModSummary for other
// module versions.
// The caller must not modify the returned summary.
function go_mod_summary(mutable ld: &Loader, m: module_val::Version) -> (&ModFileSummary, Error) {
    if m.version == "" and not ld.in_workspace_mode() and ld.main_modules.contains(m.path) {
        panic("internal error: goModSummary called on a main module")
    }
    if gover::is_toolchain(m.path) {
        return raw_go_mod_summary(ld, m)
    }
    if cfg::build_mod == "vendor" {
        let mutable summary = &ModFileSummary { module: module_val::Version { path: m.path } }
        read_vendor_list(vendor_dir(ld))
        if vendor_version[m.path] != m.version {
            return (summary, nil)
        }
        summary.require = vendor_list
        return (summary, nil)
    }
    let actual = resolve_replacement(ld, m)
    if must_have_sums(ld) and actual.version != "" {
        let key = module_val::Version { path: actual.path, version: actual.version + "/go.mod" }
        if not modfetch::have_sum(ld.fetcher(), key) {
            let suggestion = fmt::sprintf(" for go.mod file; to add it:\n\tgo mod download %s", m.path)
            return (nil, module_val::version_error(actual, &SumMissingError { suggestion: suggestion }))
        }
    }
    let (mutable summary, err) = raw_go_mod_summary(ld, actual)
    if err != nil {
        return (nil, err)
    }
    if actual.version == "" {
    } else {
        if summary.module.path == "" {
            return (nil, module_val::version_error(actual, errors::new("parsing go.mod: missing module line")))
        }
        {
            let mpath = summary.module.path
            if mpath != m.path and mpath != actual.path {
                return (nil, module_val::version_error(actual, fmt::errorf("parsing go.mod:\n" + "\tmodule declares its path as: %s\n" + "\t        but was required as: %s", mpath, m.path)))
            }
        }
    }
    for main_module in ld.main_modules.versions() {
        {
            let index = ld.main_modules.index(main_module)
            if index != nil and index.exclude.length() > 0 {
                let mutable have_excluded_reqs = false
                for r in summary.require {
                    if index.exclude[r] {
                        have_excluded_reqs = true
                        break
                    }
                }
                if have_excluded_reqs {
                    let mutable s = &ModFileSummary {}
                    *s = *summary
                    s.require = ([module_val::Version])::with_capacity(summary.require.length())
                    for r in summary.require {
                        if not index.exclude[r] {
                            s.require = s.require.appending(r)
                        }
                    }
                    summary = s
                }
            }
        }
    }
    return (summary, nil)
}

// raw_go_mod_summary returns a new summary of the go.mod file for module m,
// ignoring all replacements that may apply to m and excludes that may apply to
// its dependencies.
// rawGoModSummary cannot be used on the main module outside of workspace mode.
// The modFileSummary can still be used for retractions and deprecations
// even if a TooNewError is returned.
function raw_go_mod_summary(mutable ld: &Loader, m: module_val::Version) -> (&ModFileSummary, Error) {
    if gover::is_toolchain(m.path) {
        if m.path == "go" and gover::compare(m.version, gover::GO_STRICT_VERSION) >= 0 {
            return (&ModFileSummary { module: m, require: [module_val::Version { path: "toolchain", version: "go" + m.version }] }, nil)
        }
        return (&ModFileSummary { module: m }, nil)
    }
    if m.version == "" and not ld.in_workspace_mode() and ld.main_modules.contains(m.path) {
        panic("internal error: rawGoModSummary called on a main module")
    }
    if m.version == "" and ld.in_workspace_mode() and m.path == "command-line-arguments" {
        return (&ModFileSummary { module: m }, nil)
    } else if m.version == "" and ld.in_workspace_mode() and ld.main_modules.contains(m.path) {
        {
            let mf = ld.main_modules.mod_file(m)
            if mf != nil {
                return summary_from_mod_file(m, ld.main_modules.mod_files[m])
            }
        }
    }
    return raw_go_mod_summary_cache.do(m, function() -> (&ModFileSummary, Error) {
        let (name, data, mutable err) = raw_go_mod_data(ld, m)
        if err != nil {
            return (nil, err)
        }
        let mutable f: &modfile::File = nil
        (f, err) = modfile::parse_lax(name, data, nil)
        if err != nil {
            return (nil, module_val::version_error(m, fmt::errorf("parsing %s: %v", base::short_path(name), err)))
        }
        return summary_from_mod_file(m, f)
    })
}

function summary_from_mod_file(m: module_val::Version, f: &modfile::File) -> (&ModFileSummary, Error) {
    let mutable summary = &ModFileSummary {}
    if f.module != nil {
        summary.module = f.module.mod
        summary.deprecated = f.module.deprecated
    }
    if f.go != nil {
        raw_go_version.load_or_store(m, f.go.version)
        summary.go_version = f.go.version
        summary.pruning = pruning_for_go_version(f.go.version)
    } else {
        summary.pruning = UNPRUNED
    }
    if f.toolchain != nil {
        summary.toolchain = f.toolchain.name
    }
    if f.ignore != nil {
        for i in f.ignore {
            summary.ignore = summary.ignore.appending(i.path)
        }
    }
    if f.require.length() > 0 {
        summary.require = ([module_val::Version])::with_capacity(f.require.length() + 1)
        for req in f.require {
            summary.require = summary.require.appending(req.mod)
        }
    }
    if f.retract.length() > 0 {
        summary.retract = ([Retraction])::with_capacity(f.retract.length())
        for ret in f.retract {
            summary.retract = summary.retract.appending(Retraction { version_interval: ret.version_interval, rationale: ret.rationale })
        }
    }
    if summary.go_version != "" and gover::compare(summary.go_version, gover::GO_STRICT_VERSION) >= 0 {
        summary.require = summary.require.appending(module_val::Version { path: "go", version: summary.go_version })
        if gover::compare(summary.go_version, gover::local()) > 0 {
            return (summary, &gover::TooNewError { what: "module " + m.string(), go_version: summary.go_version })
        }
    }
    return (summary, nil)
}

let mutable raw_go_mod_summary_cache: par::ErrCache<module_val::Version, &ModFileSummary>

// raw_go_mod_data returns the content of the go.mod file for module m, ignoring
// all replacements that may apply to m.
// rawGoModData cannot be used on the main module outside of workspace mode.
// Unlike rawGoModSummary, rawGoModData does not cache its results in memory.
// Use rawGoModSummary instead unless you specifically need these bytes.
function raw_go_mod_data(mutable ld: &Loader, m: module_val::Version) -> (string, [byte], Error) {
    let mutable name: string = ""
    let mutable data: [byte] = nil
    let mutable err: Error = nil
    if m.version == "" {
        let mutable dir = m.path
        if not filepath::is_abs(dir) {
            if ld.in_workspace_mode() and ld.main_modules.contains(m.path) {
                dir = ld.main_modules.mod_root(m)
            } else {
                dir = filepath::join(replace_relative_to(ld), dir)
            }
        }
        name = mod_file_in_dir(dir)
        if fsys::replaced(name) {
            (data, err) = os::read_file(fsys::actual(name))
        } else {
            (data, err) = lockedfile::read(name)
        }
        if err != nil {
            return ("", nil, module_val::version_error(m, fmt::errorf("reading %s: %v", base::short_path(name), err)))
        }
    } else {
        if not gover::mod_is_valid(m.path, m.version) {
            base::fatalf("go: internal error: %s@%s: unexpected invalid semantic version", m.path, m.version)
        }
        name = "go.mod"
        (data, err) = ld.fetcher().go_mod(context::todo(), m.path, m.version)
    }
    return (name, data, err)
}

// query_latest_version_ignoring_retractions looks up the latest version of the
// module with the given path without considering retracted or excluded
// versions.
// If all versions of the module are replaced,
// queryLatestVersionIgnoringRetractions returns the replacement without making
// a query.
// If the queried latest version is replaced,
// queryLatestVersionIgnoringRetractions returns the replacement.
function query_latest_version_ignoring_retractions(ld: &Loader, ctx: context::Context, path: string) -> (module_val::Version, Error) {
    return latest_version_ignoring_retractions_cache.do(path, function() -> (module_val::Version, Error) {
        let (ctx, mutable span) = trace::start_span(ctx, "queryLatestVersionIgnoringRetractions " + path)
        defer span.done()
        {
            let repl = replacement(ld, module_val::Version { path: path })
            if repl.path != "" {
                return (repl, nil)
            }
        }
        // Find the latest version of the module.
        // Ignore exclusions from the main module's go.mod.
        const IGNORE_SELECTED = ""
        let allow_all: AllowedFunc = nil
        let (rev, err) = query(ld, ctx, path, "latest", IGNORE_SELECTED, allow_all)
        if err != nil {
            return (module_val::Version {}, err)
        }
        let mutable latest = module_val::Version { path: path, version: rev.version }
        {
            let repl = resolve_replacement(ld, latest)
            if repl.path != "" {
                latest = repl
            }
        }
        return (latest, nil)
    })
}

let mutable latest_version_ignoring_retractions_cache: par::ErrCache<string, module_val::Version>

// to_directory_path adds a prefix if necessary so that path in unambiguously
// an absolute path or a relative path starting with a '.' or '..'
// path component.
export function to_directory_path(path: string) -> string {
    if modfile::is_directory_path(path) {
        return path
    }
    return "./" + filepath::to_slash(filepath::clean(path))
}
