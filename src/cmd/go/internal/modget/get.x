// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package modget implements the module-aware “go get” command.

// Translated from go1.27.5 src/cmd/go/internal/modget/get.go
module modget

import context
import errors
import fmt
import os
import path.filepath
import runtime
import sort
import strconv
import strings
import sync
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.gover
import cmd.go.internal.imports
import cmd.go.internal.modfetch
import cmd.go.internal.modload
import cmd.go.internal.search
import cmd.go.internal.toolchain
import cmd.go.internal.work
import cmd.internal.par
import "golang.org/x/mod/modfile"
import "golang.org/x/mod/module" as module_val

export let mutable cmd_get = &base::Command { usage_line: "go get [-t] [-u] [-tool] [build flags] [packages]", short: "add dependencies to current module and install them", long: "\nGet resolves its command-line arguments to packages at specific module versions,\nupdates go.mod to require those versions, and downloads source code into the\nmodule cache.\n\nTo add a dependency for a package or upgrade it to its latest version:\n\n\tgo get example.com/pkg\n\nTo upgrade or downgrade a package to a specific version:\n\n\tgo get example.com/pkg@v1.2.3\n\nTo remove a dependency on a module and downgrade modules that require it:\n\n\tgo get example.com/mod@none\n\nTo upgrade the minimum required Go version to the latest released Go version:\n\n\tgo get go@latest\n\nTo upgrade the Go toolchain to the latest patch release of the current Go toolchain:\n\n\tgo get toolchain@patch\n\nSee https://go.dev/ref/mod#go-get for details.\n\nIn earlier versions of Go, 'go get' was used to build and install packages.\nNow, 'go get' is dedicated to adjusting dependencies in go.mod. 'go install'\nmay be used to build and install commands instead. When a version is specified,\n'go install' runs in module-aware mode and ignores the go.mod file in the\ncurrent directory. For example:\n\n\tgo install example.com/pkg@v1.2.3\n\tgo install example.com/pkg@latest\n\nSee 'go help install' or https://go.dev/ref/mod#go-install for details.\n\n'go get' accepts the following flags.\n\nThe -t flag instructs get to consider modules needed to build tests of\npackages specified on the command line.\n\nThe -u flag instructs get to update modules providing dependencies\nof packages named on the command line to use newer minor or patch\nreleases when available.\n\nThe -u=patch flag (not -u patch) also instructs get to update dependencies,\nbut changes the default to select patch releases.\n\nWhen the -t and -u flags are used together, get will update\ntest dependencies as well.\n\nThe -tool flag instructs go to add a matching tool line to go.mod for each\nlisted package. If -tool is used with @none, the line will be removed.\nSee 'go help tool' for more information.\n\nThe -x flag prints commands as they are executed. This is useful for\ndebugging version control commands when a module is downloaded directly\nfrom a repository.\n\nFor more about build flags, see 'go help build'.\n\nFor more about modules, see https://go.dev/ref/mod.\n\nFor more about using 'go get' to update the minimum Go version and\nsuggested Go toolchain, see https://go.dev/doc/toolchain.\n\nFor more about specifying packages, see 'go help packages'.\n\nSee also: go build, go install, go clean, go mod.\n\t" }

export let help_vcs = &base::Command { usage_line: "vcs", short: "controlling version control with GOVCS", long: "\nThe go command can run version control commands like git\nto download imported code. This functionality is critical to the decentralized\nGo package ecosystem, in which code can be imported from any server,\nbut it is also a potential security problem, if a malicious server finds a\nway to cause the invoked version control command to run unintended code.\n\nTo balance the functionality and security concerns, the go command\nby default will only use git and hg to download code from public servers.\nBut it will use any known version control system (fossil, git, hg, svn)\nto download code from private servers, defined as those hosting packages\nmatching the GOPRIVATE variable (see 'go help private'). The rationale behind\nallowing only Git and Mercurial is that these two systems have had the most\nattention to issues of being run as clients of untrusted servers. In contrast,\nBazaar, Fossil, and Subversion have primarily been used in trusted,\nauthenticated environments and are not as well scrutinized as attack surfaces.\n\nThe version control command restrictions only apply when using direct version\ncontrol access to download code. When downloading modules from a proxy,\nthe go command uses the proxy protocol instead, which is always permitted.\nBy default, the go command uses the Go module mirror (proxy.golang.org)\nfor public packages and only falls back to version control for private\npackages or when the mirror refuses to serve a public package (typically for\nlegal reasons). Therefore, clients can still access public code served from\nBazaar, Fossil, or Subversion repositories by default, because those downloads\nuse the Go module mirror, which takes on the security risk of running the\nversion control commands using a custom sandbox.\n\nThe GOVCS variable can be used to change the allowed version control systems\nfor specific packages (identified by a module or import path).\nThe GOVCS variable applies when building package in both module-aware mode\nand GOPATH mode. When using modules, the patterns match against the module path.\nWhen using GOPATH, the patterns match against the import path corresponding to\nthe root of the version control repository.\n\nThe general form of the GOVCS setting is a comma-separated list of\npattern:vcslist rules. The pattern is a glob pattern that must match\none or more leading elements of the module or import path. The vcslist\nis a pipe-separated list of allowed version control commands, or \"all\"\nto allow use of any known command, or \"off\" to disallow all commands.\nNote that if a module matches a pattern with vcslist \"off\", it may still be\ndownloaded if the origin server uses the \"mod\" scheme, which instructs the\ngo command to download the module using the GOPROXY protocol.\nThe earliest matching pattern in the list applies, even if later patterns\nmight also match.\n\nFor example, consider:\n\n\tGOVCS=github.com:git,evil.com:off,*:git|hg\n\nWith this setting, code with a module or import path beginning with\ngithub.com/ can only use git; paths on evil.com cannot use any version\ncontrol command, and all other paths (* matches everything) can use\nonly git or hg.\n\nThe special patterns \"public\" and \"private\" match public and private\nmodule or import paths. A path is private if it matches the GOPRIVATE\nvariable; otherwise it is public.\n\nIf no rules in the GOVCS variable match a particular module or import path,\nthe 'go get' command applies its default rule, which can now be summarized\nin GOVCS notation as 'public:git|hg,private:all'.\n\nTo allow unfettered use of any version control system for any package, use:\n\n\tGOVCS=*:all\n\nTo disable all use of version control, use:\n\n\tGOVCS=*:off\n\nThe 'go env -w' command (see 'go help env') can be used to set the GOVCS\nvariable for future go command invocations.\n" }

let mutable get_d: DFlag

let get_f = cmd_get.flag.bool("f", false, "")

let get_fix = cmd_get.flag.bool("fix", false, "")

let get_m = cmd_get.flag.bool("m", false, "")

let get_t = cmd_get.flag.bool("t", false, "")

let mutable get_u: UpgradeFlag

let get_tool = cmd_get.flag.bool("tool", false, "")

let get_insecure = cmd_get.flag.bool("insecure", false, "")

// UpgradeFlag is a custom flag.Value for -u.
struct UpgradeFlag {
    raw_version: string,
    version: string,
}

export function (&UpgradeFlag).is_bool_flag() -> boolean {
    return true
}

export function (mutable v: &UpgradeFlag).set(s: string) -> Error {
    if s == "false" {
        v.version = ""
        v.raw_version = ""
    } else if s == "true" {
        v.version = "upgrade"
        v.raw_version = ""
    } else {
        v.version = s
        v.raw_version = s
    }
    return nil
}

export function (v: &UpgradeFlag).string() -> string {
    return ""
}

// DFlag is a custom flag.Value for the deprecated -d flag
// which will be used to provide warnings or errors if -d
// is provided.
struct DFlag {
    value: boolean,
    set_field: boolean,
}

export function (v: &DFlag).is_bool_flag() -> boolean {
    return true
}

export function (mutable v: &DFlag).set(s: string) -> Error {
    v.set_field = true
    let (value, mutable err) = strconv::parse_bool(s)
    if err != nil {
        err = errors::new("parse error")
    }
    v.value = value
    return err
}

export function (b: &DFlag).string() -> string {
    return ""
}

function init() {
    work::add_build_flags(cmd_get, work::OMIT_MOD_FLAG)
    cmd_get.run = run_get
    cmd_get.flag.var(&get_d, "d", "")
    cmd_get.flag.var(&get_u, "u", "")
}

function run_get(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    when get_u.version is {
        "" | "upgrade" | "patch" => {
        }
        _ => {
            base::fatalf("go: unknown upgrade flag -u=%s", get_u.raw_version)
        }
    }
    if get_d.set_field {
        if not get_d.value {
            base::fatalf("go: -d flag may not be set to false")
        }
        fmt::fprintf(os::stderr, "go: -d flag is deprecated. -d=true is a no-op\n")
    }
    if *get_f {
        fmt::fprintf(os::stderr, "go: -f flag is a no-op\n")
    }
    if *get_fix {
        fmt::fprintf(os::stderr, "go: -fix flag is a no-op\n")
    }
    if *get_m {
        base::fatalf("go: -m flag is no longer supported")
    }
    if *get_insecure {
        base::fatalf("go: -insecure flag is no longer supported; use GOINSECURE instead")
    }
    module_loader.force_use_modules = true
    modload::explicit_write_go_mod = true
    module_loader.allow_missing_module_imports()
    modload::init(module_loader)
    if not module_loader.has_mod_root() {
        base::fatalf("go: go.mod file not found in current directory or any parent directory.\n" + "\t'go get' is no longer supported outside a module.\n" + "\tTo build and install a command, use 'go install' with a version,\n" + "\tlike 'go install example.com/cmd@latest'\n" + "\tFor more information, see https://go.dev/doc/go-get-install-deprecation\n" + "\tor run 'go help get' or 'go help install'.")
    }
    let (drop_toolchain, queries) = parse_args(module_loader, ctx, args)
    let mutable opts = modload::WriteOpts { drop_toolchain: drop_toolchain }
    for q in queries {
        if q.pattern == "toolchain" {
            opts.explicit_toolchain = true
        }
    }
    let mutable r = new_resolver(module_loader, ctx, queries)
    r.perform_local_queries(module_loader, ctx)
    r.perform_path_queries(module_loader, ctx)
    r.perform_tool_queries(module_loader, ctx)
    r.perform_work_queries(module_loader, ctx)
    loop {
        r.perform_wildcard_queries(module_loader, ctx)
        r.perform_pattern_all_queries(module_loader, ctx)
        {
            let changed = r.resolve_queries(module_loader, ctx, queries)
            if changed {
                continue
            }
        }
        let upgrades = r.find_and_upgrade_imports(module_loader, ctx, queries)
        {
            let changed = r.apply_upgrades(module_loader, ctx, upgrades)
            if changed {
                continue
            }
        }
        r.find_missing_wildcards(module_loader, ctx)
        {
            let changed = r.resolve_queries(module_loader, ctx, r.wildcard_queries)
            if changed {
                continue
            }
        }
        break
    }
    r.check_wildcard_versions(module_loader, ctx)
    let mutable pkg_patterns: [string] = nil
    for q in queries {
        if q.matches_packages {
            pkg_patterns = pkg_patterns.appending(q.pattern)
        }
    }
    if *get_tool {
        update_tools(module_loader, ctx, r, queries, &opts)
    }
    r.check_package_problems(module_loader, ctx, pkg_patterns)
    let old_reqs = reqs_from_go_mod(modload::mod_file(module_loader))
    {
        let err = modload::write_go_mod(module_loader, ctx, opts)
        if err != nil {
            toolchain::switch_or_fatal(module_loader, ctx, err)
        }
    }
    let new_reqs = reqs_from_go_mod(modload::mod_file(module_loader))
    r.report_changes(old_reqs, new_reqs)
    {
        let gowork = module_loader.find_go_work(base::cwd())
        if gowork != "" {
            let (wf, err) = modload::read_work_file(gowork)
            if err == nil and modload::update_work_go_version(wf, module_loader.main_modules.go_version(module_loader)) {
                modload::write_work_file(gowork, wf)
            }
        }
    }
}

function update_tools(ld: &modload::Loader, ctx: context::Context, mutable r: &Resolver, queries: [&Query], mutable opts: &modload::WriteOpts) {
    let pkg_opts = modload::PackageOpts {
        vendor_modules_in_goroot_src: true,
        load_tests: *get_t,
        resolve_missing_imports: false,
        allow_errors: true,
        silence_no_go_errors: true,
    }
    let mutable patterns: [string] = []
    for q in queries {
        if search::is_meta_package(q.pattern) or q.pattern == "toolchain" {
            base::fatalf("go: go get -tool does not work with \"%s\".", q.pattern)
        }
        patterns = patterns.appending(q.pattern)
    }
    let (matches, _) = modload::load_packages(ld, ctx, pkg_opts, patterns...)
    for (i, m) in matches {
        if queries[i].version == "none" {
            opts.drop_tools = opts.drop_tools.extend(m.pkgs)
        } else {
            opts.add_tools = opts.add_tools.extend(m.pkgs)
        }
    }
    let (mutable mg, err) = modload::load_mod_graph(ld, ctx, "")
    if err != nil {
        toolchain::switch_or_fatal(ld, ctx, err)
    }
    r.build_list = mg.build_list()
    r.build_list_version = ({string: string})::with_capacity(r.build_list.length())
    for m in r.build_list {
        r.build_list_version[m.path] = m.version
    }
}

// parse_args parses command-line arguments and reports errors.
// The command-line arguments are of the form path@version or simply path, with
// implicit @upgrade. path@none is "downgrade away".
function parse_args(ld: &modload::Loader, ctx: context::Context, raw_args: [string]) -> (boolean, [&Query]) {
    let mutable drop_toolchain: boolean = false
    let mutable queries: [&Query] = nil
    defer base::exit_if_errors()
    for arg in search::clean_patterns(raw_args) {
        let (mutable q, err) = new_query(ld, arg)
        if err != nil {
            base::error_val(err)
            continue
        }
        if q.version == "none" {
            when q.pattern is {
                "go" => {
                    base::errorf("go: cannot use go@none")
                    continue
                }
                "toolchain" => {
                    drop_toolchain = true
                    continue
                }
            }
        }
        if raw_args.length() == 0 {
            q.raw = ""
        }
        if strings::has_suffix(q.raw, ".go") and q.raw_version == "" {
            if not strings::contains(q.raw, "/") {
                base::errorf("go: %s: arguments must be package or module paths", q.raw)
                continue
            }
            {
                let (fi, err) = os::stat(q.raw)
                if err == nil and not fi.is_dir() {
                    base::errorf("go: %s exists as a file, but 'go get' requires package arguments", q.raw)
                    continue
                }
            }
        }
        queries = queries.appending(q)
    }
    return (drop_toolchain, queries)
}

struct Resolver {
    local_queries: [&Query],
    path_queries: [&Query],
    wildcard_queries: [&Query],
    pattern_all_queries: [&Query],
    work_queries: [&Query],
    tool_queries: [&Query],
    nones_by_path: {string: &Query},
    wildcard_nones: [&Query],
    resolved_version: {string: VersionReason},
    build_list: [module_val::Version],
    build_list_version: {string: string},
    initial_version: {string: string},
    missing: [PathSet],
    work: &par::Queue,
    match_in_module_cache: par::ErrCache<MatchInModuleKey, [string]>,
    workspace: &Workspace,
}

struct VersionReason {
    version: string,
    reason: &Query,
}

struct MatchInModuleKey {
    pattern: string,
    m: module_val::Version,
}

function new_resolver(mutable ld: &modload::Loader, ctx: context::Context, queries: [&Query]) -> &Resolver {
    let (mutable mg, err) = modload::load_mod_graph(ld, ctx, "")
    if err != nil {
        toolchain::switch_or_fatal(ld, ctx, err)
    }
    let build_list = mg.build_list()
    let mutable initial_version = ({string: string})::with_capacity(build_list.length())
    for m in build_list {
        initial_version[m.path] = m.version
    }
    let mutable r = &Resolver {
        work: par::new_queue(runtime::gomaxprocs(0)),
        resolved_version: ({string: VersionReason})::new(),
        build_list: build_list,
        build_list_version: initial_version,
        initial_version: initial_version,
        nones_by_path: ({string: &Query})::new(),
        workspace: load_workspace(ld.find_go_work(base::cwd())),
    }
    for q in queries {
        if q.pattern == "all" {
            r.pattern_all_queries = r.pattern_all_queries.appending(q)
        } else if q.pattern == "work" {
            r.work_queries = r.work_queries.appending(q)
        } else if q.pattern == "tool" {
            r.tool_queries = r.tool_queries.appending(q)
        } else if q.pattern_is_local {
            r.local_queries = r.local_queries.appending(q)
        } else if q.is_wildcard() {
            r.wildcard_queries = r.wildcard_queries.appending(q)
        } else {
            r.path_queries = r.path_queries.appending(q)
        }
        if q.version == "none" {
            if q.is_wildcard() {
                r.wildcard_nones = r.wildcard_nones.appending(q)
            } else {
                r.nones_by_path[q.pattern] = q
            }
        }
    }
    return r
}

// Resolver.initial_selected returns the version of the module with the given path that
// was selected at the start of this 'go get' invocation.
function (r: &Resolver).initial_selected(m_path: string) -> string {
    let (v, ok) = r.initial_version[m_path]
    if not ok {
        return "none"
    }
    return v
}

// Resolver.selected returns the version of the module with the given path that is
// selected in the resolver's current build list.
function (r: &Resolver).selected(m_path: string) -> string {
    let (v, ok) = r.build_list_version[m_path]
    if not ok {
        return "none"
    }
    return v
}

// Resolver.none_for_path returns a "none" query matching the given module path,
// or found == false if no such query exists.
function (r: &Resolver).none_for_path(m_path: string) -> (&Query, boolean) {
    let mutable nq: &Query = nil
    {
        nq = r.nones_by_path[m_path]
        if nq != nil {
            return (nq, true)
        }
    }
    for nq in r.wildcard_nones {
        if nq.matches_path(m_path) {
            return (nq, true)
        }
    }
    return (nil, false)
}

// Resolver.query_module wraps modload.Query, substituting r.checkAllowedOr to decide
// allowed versions.
function (mutable r: &Resolver).query_module(ld: &modload::Loader, ctx: context::Context, m_path: string, query: string, selected: (string) -> string) -> (module_val::Version, Error) {
    let current = r.initial_selected(m_path)
    let (rev, err) = modload::query(ld, ctx, m_path, query, current, r.check_allowed_or(ld, query, selected))
    if err != nil {
        return (module_val::Version {}, err)
    }
    return (module_val::Version { path: m_path, version: rev.version }, nil)
}

// Resolver.query_packages wraps modload.QueryPackage, substituting r.checkAllowedOr to
// decide allowed versions.
function (mutable r: &Resolver).query_packages(ld: &modload::Loader, ctx: context::Context, pattern: string, query: string, selected: (string) -> string) -> ([module_val::Version], Error) {
    let mutable pkg_mods: [module_val::Version] = nil
    let mutable err: Error = nil
    let mutable results: [modload::QueryResult] = nil
    (results, err) = modload::query_packages(ld, ctx, pattern, query, selected, r.check_allowed_or(ld, query, selected))
    if results.length() > 0 {
        pkg_mods = ([module_val::Version])::with_capacity(results.length())
        for qr in results {
            pkg_mods = pkg_mods.appending(qr.mod)
        }
    }
    return (pkg_mods, err)
}

// Resolver.query_pattern wraps modload.QueryPattern, substituting r.checkAllowedOr to
// decide allowed versions.
function (mutable r: &Resolver).query_pattern(ld: &modload::Loader, ctx: context::Context, pattern: string, query: string, selected: (string) -> string) -> ([module_val::Version], module_val::Version, Error) {
    let mutable pkg_mods: [module_val::Version] = nil
    let mutable mod = module_val::Version {}
    let mutable err: Error = nil
    let mutable results: [modload::QueryResult] = nil
    let mutable mod_only: &modload::QueryResult = nil
    (results, mod_only, err) = modload::query_pattern(ld, ctx, pattern, query, selected, r.check_allowed_or(ld, query, selected))
    if results.length() > 0 {
        pkg_mods = ([module_val::Version])::with_capacity(results.length())
        for qr in results {
            pkg_mods = pkg_mods.appending(qr.mod)
        }
    }
    if mod_only != nil {
        mod = mod_only.mod
    }
    return (pkg_mods, mod, err)
}

// Resolver.check_allowed_or is like modload.CheckAllowed, but it always allows the requested
// and current versions (even if they are retracted or otherwise excluded).
function (r: &Resolver).check_allowed_or(mutable s: &modload::Loader, requested: string, selected: (string) -> string) -> modload::AllowedFunc {
    return function(ctx: context::Context, m: module_val::Version) -> Error {
        if m.version == requested {
            return s.check_exclusions(ctx, m)
        }
        if (requested == "upgrade" or requested == "patch") and m.version == selected(m.path) {
            return nil
        }
        return s.check_allowed(ctx, m)
    }
}

// Resolver.match_in_module is a caching wrapper around modload.MatchInModule.
function (mutable r: &Resolver).match_in_module(ld: &modload::Loader, ctx: context::Context, pattern: string, m: module_val::Version) -> ([string], Error) {
    return r.match_in_module_cache.do(MatchInModuleKey { pattern: pattern, m: m }, function() -> ([string], Error) {
        let match = modload::match_in_module(ld, ctx, pattern, m, imports::any_tags())
        if match.errs.length() > 0 {
            return (match.pkgs, match.errs[0])
        }
        return (match.pkgs, nil)
    })
}

// Resolver.query_none adds a candidate set to q for each module matching q.pattern.
// Each candidate set has only one possible module version: the matched
// module at version "none".
// We interpret arguments to 'go get' as packages first, and fall back to
// modules second. However, no module exists at version "none", and therefore no
// package exists at that version either: we know that the argument cannot match
// any packages, and thus it must match modules instead.
function (r: &Resolver).query_none(mutable ld: &modload::Loader, ctx: context::Context, mutable q: &Query) {
    if search::is_meta_package(q.pattern) {
        panic(fmt::sprintf("internal error: queryNone called with pattern %q", q.pattern))
    }
    if not q.is_wildcard() {
        q.path_once(q.pattern, function() -> PathSet {
            let has_mod_root = ld.has_mod_root()
            if has_mod_root and ld.main_modules.contains(q.pattern) {
                let v = module_val::Version { path: q.pattern }
                return err_set(&modload::QueryMatchesMainModulesError {
                    main_modules: [v],
                    pattern: q.pattern,
                    query: q.version,
                    pattern_is_module: ld.main_modules.contains(q.pattern),
                })
            }
            return PathSet { mod: module_val::Version { path: q.pattern, version: "none" } }
        })
    }
    for cur_m in r.build_list {
        if not q.matches_path(cur_m.path) {
            continue
        }
        q.path_once(cur_m.path, function() -> PathSet {
            if ld.has_mod_root() and cur_m.version == "" and ld.main_modules.contains(cur_m.path) {
                return err_set(&modload::QueryMatchesMainModulesError {
                    main_modules: [cur_m],
                    pattern: q.pattern,
                    query: q.version,
                    pattern_is_module: ld.main_modules.contains(q.pattern),
                })
            }
            return PathSet { mod: module_val::Version { path: cur_m.path, version: "none" } }
        })
    }
}

function (r: &Resolver).perform_local_queries(mutable ld: &modload::Loader, ctx: context::Context) {
    for q in r.local_queries {
        q.path_once(q.pattern, function() -> PathSet {
            let mutable abs_detail = ""
            if not filepath::is_abs(q.pattern) {
                {
                    let (abs_path, err) = filepath::abs(q.pattern)
                    if err == nil {
                        abs_detail = fmt::sprintf(" (%s)", abs_path)
                    }
                }
            }
            let (pkg_pattern, main_module) = ld.main_modules.dir_import_path(ld, ctx, q.pattern)
            if pkg_pattern == "." {
                ld.must_have_mod_root()
                let versions = ld.main_modules.versions()
                let mutable mod_roots = ([string])::with_capacity(versions.length())
                for m in versions {
                    mod_roots = mod_roots.appending(ld.main_modules.mod_root(m))
                }
                let mutable plural: string = ""
                if mod_roots.length() != 1 {
                    plural = "s"
                }
                return err_set(fmt::errorf("%s%s is not within module%s rooted at %s", q.pattern, abs_detail, plural, strings::join(mod_roots, ", ")))
            }
            let match = modload::match_in_module(ld, ctx, pkg_pattern, main_module, imports::any_tags())
            if match.errs.length() > 0 {
                return PathSet { err: match.errs[0] }
            }
            if match.pkgs.length() == 0 {
                if q.raw == "" or q.raw == "." {
                    return err_set(fmt::errorf("no package to get in current directory"))
                }
                if not q.is_wildcard() {
                    ld.must_have_mod_root()
                    return err_set(fmt::errorf("%s%s is not a package in module rooted at %s", q.pattern, abs_detail, ld.main_modules.mod_root(main_module)))
                }
                search::warn_unmatched([match])
                return PathSet {}
            }
            return PathSet { pkg_mods: [main_module] }
        })
    }
}

// Resolver.perform_wildcard_queries populates the candidates for each query whose pattern
// is a wildcard.
// The candidates for a given module path matching (or containing a package
// matching) a wildcard query depend only on the initial build list, but the set
// of modules may be expanded by other queries, so wildcard queries need to be
// re-evaluated whenever a potentially-matching module path is added to the
// build list.
function (mutable r: &Resolver).perform_wildcard_queries(ld: &modload::Loader, ctx: context::Context) {
    for q in r.wildcard_queries {
        let q = q
        r.work.add(function() {
            if q.version == "none" {
                r.query_none(ld, ctx, q)
            } else {
                r.query_wildcard(ld, ctx, q)
            }
        })
    }
    r.work.idle().receive()
}

// Resolver.query_wildcard adds a candidate set to q for each module for which:
// - some version of the module is already in the build list, and
// - that module exists at some version matching q.version, and
// - either the module path itself matches q.pattern, or some package within
// the module at q.version matches q.pattern.
function (mutable r: &Resolver).query_wildcard(mutable ld: &modload::Loader, ctx: context::Context, mutable q: &Query) {
    for cur_m in r.build_list {
        if not q.can_match_in_module(cur_m.path) {
            continue
        }
        q.path_once(cur_m.path, function() -> PathSet {
            {
                let (_, hit) = r.none_for_path(cur_m.path)
                if hit {
                    return PathSet {}
                }
            }
            if ld.main_modules.contains(cur_m.path) and not version_ok_for_main_module(q.version) {
                if q.matches_path(cur_m.path) {
                    return err_set(&modload::QueryMatchesMainModulesError {
                        main_modules: [cur_m],
                        pattern: q.pattern,
                        query: q.version,
                        pattern_is_module: ld.main_modules.contains(q.pattern),
                    })
                }
                let (packages, err) = r.match_in_module(ld, ctx, q.pattern, cur_m)
                if err != nil {
                    return err_set(err)
                }
                if packages.length() > 0 {
                    return err_set(&modload::QueryMatchesPackagesInMainModuleError { pattern: q.pattern, query: q.version, packages: packages })
                }
                return r.try_wildcard(ld, ctx, q, cur_m)
            }
            let (m, err) = r.query_module(ld, ctx, cur_m.path, q.version, r.initial_selected)
            if err != nil {
                if not is_no_such_module_version(err) {
                    return err_set(err)
                }
                return PathSet {}
            }
            return r.try_wildcard(ld, ctx, q, m)
        })
    }
}

// Resolver.try_wildcard returns a pathSet for module m matching query q.
// If m does not actually match q, tryWildcard returns an empty pathSet.
function (mutable r: &Resolver).try_wildcard(ld: &modload::Loader, ctx: context::Context, mutable q: &Query, m: module_val::Version) -> PathSet {
    let m_matches = q.matches_path(m.path)
    let (packages, err) = r.match_in_module(ld, ctx, q.pattern, m)
    if err != nil {
        return err_set(err)
    }
    if packages.length() > 0 {
        return PathSet { pkg_mods: [m] }
    }
    if m_matches {
        return PathSet { mod: m }
    }
    return PathSet {}
}

// Resolver.find_missing_wildcards adds a candidate set for each query in r.wildcardQueries
// that has not yet resolved to any version containing packages.
function (mutable r: &Resolver).find_missing_wildcards(ld: &modload::Loader, ctx: context::Context) {
    for q in r.wildcard_queries {
        if q.version == "none" or q.matches_packages {
            continue
        }
        r.work.add(function() {
            q.path_once(q.pattern, function() -> PathSet {
                let (pkg_mods, mod, err) = r.query_pattern(ld, ctx, q.pattern, q.version, r.initial_selected)
                if err != nil {
                    if is_no_such_package_version(err) and q.resolved.length() > 0 {
                        return PathSet {}
                    }
                    return err_set(err)
                }
                return PathSet { pkg_mods: pkg_mods, mod: mod }
            })
        })
    }
    r.work.idle().receive()
}

// Resolver.check_wildcard_versions reports an error if any module in the build list has a
// path (or contains a package) matching a query with a wildcard pattern, but
// has a selected version that does *not* match the query.
function (mutable r: &Resolver).check_wildcard_versions(ld: &modload::Loader, ctx: context::Context) {
    defer base::exit_if_errors()
    for q in r.wildcard_queries {
        for cur_m in r.build_list {
            if not q.can_match_in_module(cur_m.path) {
                continue
            }
            if not q.matches_path(cur_m.path) {
                let (packages, err) = r.match_in_module(ld, ctx, q.pattern, cur_m)
                if packages.length() == 0 {
                    if err != nil {
                        report_error(q, err)
                    }
                    continue
                }
            }
            let (rev, err) = r.query_module(ld, ctx, cur_m.path, q.version, r.initial_selected)
            if err != nil {
                report_error(q, err)
                continue
            }
            if rev.version == cur_m.version {
                continue
            }
            if not q.matches_path(cur_m.path) {
                let m = module_val::Version { path: cur_m.path, version: rev.version }
                let (packages, err) = r.match_in_module(ld, ctx, q.pattern, m)
                if err != nil {
                    report_error(q, err)
                    continue
                }
                if packages.length() == 0 {
                    let mutable version: any = m
                    if rev.version != q.version {
                        version = fmt::sprintf("%s@%s (%s)", m.path, q.version, m.version)
                    }
                    report_error(q, fmt::errorf("%v matches packages in %v but not %v: specify a different version for module %s", q, cur_m, version, m.path))
                    continue
                }
            }
            report_error(q, fmt::errorf("internal error: selected %v instead of %v", cur_m, rev.version))
        }
    }
}

// Resolver.perform_path_queries populates the candidates for each query whose pattern is
// a path literal.
// The candidate packages and modules for path literals depend only on the
// initial build list, not the current build list, so we only need to query path
// literals once.
function (mutable r: &Resolver).perform_path_queries(ld: &modload::Loader, ctx: context::Context) {
    for q in r.path_queries {
        let q = q
        r.work.add(function() {
            if q.version == "none" {
                r.query_none(ld, ctx, q)
            } else {
                r.query_path(ld, ctx, q)
            }
        })
    }
    r.work.idle().receive()
}

// Resolver.query_path adds a candidate set to q for the package with path q.pattern.
// The candidate set consists of all modules that could provide q.pattern
// and have a version matching q, plus (if it exists) the module whose path
// is itself q.pattern (at a matching version).
function (mutable r: &Resolver).query_path(ld: &modload::Loader, ctx: context::Context, mutable q: &Query) {
    q.path_once(q.pattern, function() -> PathSet {
        if search::is_meta_package(q.pattern) or q.is_wildcard() {
            panic(fmt::sprintf("internal error: queryPath called with pattern %q", q.pattern))
        }
        if q.version == "none" {
            panic("internal error: queryPath called with version \"none\"")
        }
        if search::is_standard_import_path(q.pattern) {
            let std_only = module_val::Version {}
            let (packages, _) = r.match_in_module(ld, ctx, q.pattern, std_only)
            if packages.length() > 0 {
                if q.raw_version != "" {
                    return err_set(fmt::errorf("can't request explicit version %q of standard library package %s", q.version, q.pattern))
                }
                q.matches_packages = true
                return PathSet {}
            }
        }
        let (pkg_mods, mod, err) = r.query_pattern(ld, ctx, q.pattern, q.version, r.initial_selected)
        if err != nil {
            return err_set(err)
        }
        return PathSet { pkg_mods: pkg_mods, mod: mod }
    })
}

// Resolver.perform_tool_queries populates the candidates for each query whose
// pattern is "tool".
function (mutable r: &Resolver).perform_tool_queries(mutable ld: &modload::Loader, ctx: context::Context) {
    for q in r.tool_queries {
        for tool in ld.main_modules.tools().keys() {
            q.path_once(tool, function() -> PathSet {
                let (pkg_mods, err) = r.query_packages(ld, ctx, tool, q.version, r.initial_selected)
                return PathSet { pkg_mods: pkg_mods, err: err }
            })
        }
    }
}

// Resolver.perform_work_queries populates the candidates for each query whose pattern is "work".
// The candidate module to resolve the work pattern is exactly the single main module.
function (r: &Resolver).perform_work_queries(mutable ld: &modload::Loader, ctx: context::Context) {
    for q in r.work_queries {
        q.path_once(q.pattern, function() -> PathSet {
            if ld.main_modules.versions().length() != 1 {
                panic("internal error: number of main modules is not exactly one in resolution phase of go get")
            }
            let main_module = ld.main_modules.versions()[0]
            let match = modload::match_in_module(ld, ctx, q.pattern, main_module, imports::any_tags())
            if match.errs.length() > 0 {
                return PathSet { err: match.errs[0] }
            }
            if match.pkgs.length() == 0 {
                search::warn_unmatched([match])
                return PathSet {}
            }
            return PathSet { pkg_mods: [main_module] }
        })
    }
}

// Resolver.perform_pattern_all_queries populates the candidates for each query whose
// pattern is "all".
// The candidate modules for a given package in "all" depend only on the initial
// build list, but we cannot follow the dependencies of a given package until we
// know which candidate is selected — and that selection may depend on the
// results of other queries. We need to re-evaluate the "all" queries whenever
// the module for one or more packages in "all" are resolved.
function (mutable r: &Resolver).perform_pattern_all_queries(ld: &modload::Loader, ctx: context::Context) {
    if r.pattern_all_queries.length() == 0 {
        return
    }
    let find_package = function(ctx: context::Context, path: string, m: module_val::Version) -> boolean {
        let mutable version_ok: boolean = false
        version_ok = true
        for q in r.pattern_all_queries {
            q.path_once(path, function() -> PathSet {
                let (pkg_mods, err) = r.query_packages(ld, ctx, path, q.version, r.initial_selected)
                if pkg_mods.length() != 1 or pkg_mods[0] != m {
                    version_ok = false
                }
                return PathSet { pkg_mods: pkg_mods, err: err }
            })
        }
        return version_ok
    }
    r.load_packages(ld, ctx, ["all"], find_package)
    for q in r.pattern_all_queries {
        sort::slice(q.candidates, function(i: integer, j: integer) -> boolean {
            return q.candidates[i].path < q.candidates[j].path
        })
    }
}

// Resolver.find_and_upgrade_imports returns a pathSet for each package that is not yet
// in the build list but is transitively imported by the packages matching the
// given queries (which must already have been resolved).
// If the getU flag ("-u") is set, findAndUpgradeImports also returns a
// pathSet for each module that is not constrained by any other
// command-line argument and has an available matching upgrade.
function (mutable r: &Resolver).find_and_upgrade_imports(ld: &modload::Loader, ctx: context::Context, queries: [&Query]) -> [PathSet] {
    let mutable upgrades: [PathSet] = nil
    let mutable patterns = ([string])::with_capacity(queries.length())
    for q in queries {
        if q.matches_packages {
            patterns = patterns.appending(q.pattern)
        }
    }
    if patterns.length() == 0 {
        return nil
    }
    let mutable mu = sync::Mutex {}
    let find_package = function(ctx: context::Context, path: string, m: module_val::Version) -> boolean {
        let mutable version = "latest"
        if m.path != "" {
            if get_u.version == "" {
                return true
            }
            {
                let (_, ok) = r.resolved_version[m.path]
                if ok {
                    return true
                }
            }
            version = get_u.version
        }
        let (pkg_mods, err) = r.query_packages(ld, ctx, path, version, r.selected)
        for u in pkg_mods {
            if u == m {
                return true
            }
        }
        if err != nil {
            if is_no_such_package_version(err) or (m.path == "" and module_val::check_path(path) != nil) {
                return true
            }
        }
        mu.lock()
        upgrades = upgrades.appending(PathSet { path: path, pkg_mods: pkg_mods, err: err })
        mu.unlock()
        return false
    }
    r.load_packages(ld, ctx, patterns, find_package)
    sort::slice(upgrades, function(i: integer, j: integer) -> boolean {
        return upgrades[i].path < upgrades[j].path
    })
    return upgrades
}

// Resolver.load_packages loads the packages matching the given patterns, invoking the
// findPackage function for each package that may require a change to the
// build list.
// loadPackages invokes the findPackage function for each package loaded from a
// module outside the main module. If the module or version that supplies that
// package needs to be changed due to a query, findPackage may return false
// and the imports of that package will not be loaded.
// loadPackages also invokes the findPackage function for each imported package
// that is neither present in the standard library nor in any module in the
// build list.
function (mutable r: &Resolver).load_packages(ld: &modload::Loader, ctx: context::Context, patterns: [string], find_package: (context::Context, string, module_val::Version) -> boolean) {
    let mutable opts = modload::PackageOpts {
        tags: imports::any_tags(),
        vendor_modules_in_goroot_src: true,
        load_tests: *get_t,
        assume_roots_imported: true,
        silence_package_errors: true,
        switcher: toolchain::new_switcher(ld),
    }
    opts.allow_package = function(ctx: context::Context, path: string, m: module_val::Version) -> Error {
        if m.path == "" or m.version == "" {
            return nil
        }
        {
            let ok = find_package(ctx, path, m)
            if not ok {
                return err_version_change
            }
        }
        return nil
    }
    let (_, pkgs) = modload::load_packages(ld, ctx, opts, patterns...)
    for pkg_path in pkgs {
        const PARENT_PATH = ""
        const PARENT_IS_STD = false
        let (_, _, err) = modload::lookup(ld, PARENT_PATH, PARENT_IS_STD, pkg_path)
        if err == nil {
            continue
        }
        if errors::is(err, err_version_change) {
            continue
        }
        if r.workspace != nil and r.workspace.has_package(pkg_path) {
            continue
        }
        {
            let (_, ok) = errors::as_type<&modload::ImportMissingError>(err)
            if not ok {
                {
                    let (_, ok) = errors::as_type<&modload::AmbiguousImportError>(err)
                    if not ok {
                        continue
                    }
                }
            }
        }
        let path = pkg_path
        r.work.add(function() {
            find_package(ctx, path, module_val::Version {})
        })
    }
    r.work.idle().receive()
}

// err_version_change is a sentinel error indicating that a module's version needs
// to be updated before its dependencies can be loaded.
let err_version_change = errors::new("version change needed")

// Resolver.resolve_queries resolves candidate sets that are attached to the given
// queries and/or needed to provide the given missing-package dependencies.
// resolveQueries starts by resolving one module version from each
// unambiguous pathSet attached to the given queries.
// If no unambiguous query results in a change to the build list,
// resolveQueries revisits the ambiguous query candidates and resolves them
// arbitrarily in order to guarantee forward progress.
// If all pathSets are resolved without any changes to the build list,
// resolveQueries returns with changed=false.
function (mutable r: &Resolver).resolve_queries(ld: &modload::Loader, ctx: context::Context, queries: [&Query]) -> boolean {
    let mutable changed: boolean = false
    defer base::exit_if_errors()
    let mutable resolved = 0
    loop {
        let prev_resolved = resolved
        let mutable sw = toolchain::new_switcher(ld)
        for q in queries {
            for cs in q.candidates {
                sw.error(cs.err)
            }
        }
        if sw.need_switch() {
            sw.switch(ctx)
            base::exit()
        }
        for q in queries {
            let mutable unresolved = q.candidates[..<0]
            for cs in q.candidates {
                if cs.err != nil {
                    report_error(q, cs.err)
                    resolved += 1
                    continue
                }
                let (filtered, mutable is_package, mutable m, unique) = r.disambiguate(ld, cs)
                if not unique {
                    unresolved = unresolved.appending(filtered)
                    continue
                }
                if m.path == "" {
                    (is_package, m) = r.choose_arbitrarily(cs)
                }
                if is_package {
                    q.matches_packages = true
                }
                r.resolve(ld, q, m)
                resolved += 1
            }
            q.candidates = unresolved
        }
        base::exit_if_errors()
        if resolved == prev_resolved {
            break
        }
    }
    if resolved > 0 {
        {
            changed = r.update_build_list(ld, ctx, nil)
            if changed {
                return true
            }
        }
    }
    let mutable resolved_arbitrarily = 0
    for q in queries {
        for cs in q.candidates {
            let (is_package, m) = r.choose_arbitrarily(cs)
            if is_package {
                q.matches_packages = true
            }
            r.resolve(ld, q, m)
            resolved_arbitrarily += 1
        }
    }
    if resolved_arbitrarily > 0 {
        changed = r.update_build_list(ld, ctx, nil)
    }
    return changed
}

// Resolver.apply_upgrades disambiguates candidate sets that are needed to upgrade (or
// provide) transitive dependencies imported by previously-resolved packages.
// applyUpgrades modifies the build list by adding one module version from each
// pathSet in upgrades, then downgrading (or further upgrading) those modules as
// needed to maintain any already-resolved versions of other modules.
// applyUpgrades does not mark the new versions as resolved, so they can still
// be further modified by other queries (such as wildcards).
// If all pathSets are resolved without any changes to the build list,
// applyUpgrades returns with changed=false.
function (mutable r: &Resolver).apply_upgrades(ld: &modload::Loader, ctx: context::Context, upgrades: [PathSet]) -> boolean {
    let mutable changed: boolean = false
    defer base::exit_if_errors()
    let mutable sw = toolchain::new_switcher(ld)
    let mutable tentative: [module_val::Version] = nil
    for cs in upgrades {
        if cs.err != nil {
            sw.error(cs.err)
            continue
        }
        let (filtered, _, mutable m, unique) = r.disambiguate(ld, cs)
        if not unique {
            (_, m) = r.choose_arbitrarily(filtered)
        }
        if m.path == "" {
            continue
        }
        tentative = tentative.appending(m)
    }
    sw.switch(ctx)
    base::exit_if_errors()
    changed = r.update_build_list(ld, ctx, tentative)
    return changed
}

// Resolver.disambiguate eliminates candidates from cs that conflict with other module
// versions that have already been resolved. If there is only one (unique)
// remaining candidate, disambiguate returns that candidate, along with
// an indication of whether that result interprets cs.path as a package
// Note: we're only doing very simple disambiguation here. The goal is to
// reproduce the user's intent, not to find a solution that a human couldn't.
// In the vast majority of cases, we expect only one module per pathSet,
// but we want to give some minimal additional tools so that users can add an
// extra argument or two on the command line to resolve simple ambiguities.
function (mutable r: &Resolver).disambiguate(mutable s: &modload::Loader, cs: PathSet) -> (PathSet, boolean, module_val::Version, boolean) {
    let mutable filtered = PathSet {}
    if cs.pkg_mods.length() == 0 and cs.mod.path == "" {
        panic("internal error: resolveIfUnambiguous called with empty pathSet")
    }
    for m in cs.pkg_mods {
        {
            let (_, ok) = r.none_for_path(m.path)
            if ok {
                continue
            }
        }
        if s.main_modules.contains(m.path) {
            if m.version == "" {
                return (PathSet {}, true, m, true)
            }
            continue
        }
        let (vr, ok) = r.resolved_version[m.path]
        if not ok {
            filtered.pkg_mods = filtered.pkg_mods.appending(m)
            continue
        }
        if vr.version != m.version {
            continue
        }
        return (PathSet {}, true, m, true)
    }
    if cs.mod.path != "" {
        let (vr, ok) = r.resolved_version[cs.mod.path]
        if not ok or vr.version == cs.mod.version {
            filtered.mod = cs.mod
        }
    }
    if filtered.pkg_mods.length() == 1 and (filtered.mod.path == "" or filtered.mod == filtered.pkg_mods[0]) {
        return (PathSet {}, true, filtered.pkg_mods[0], true)
    }
    if filtered.pkg_mods.length() == 0 {
        return (PathSet {}, false, filtered.mod, true)
    }
    return (filtered, false, module_val::Version {}, false)
}

// Resolver.choose_arbitrarily returns an arbitrary (but deterministic) module version
// from among those in the given set.
// chooseArbitrarily prefers module paths that were already in the build list at
// the start of 'go get', prefers modules that provide packages over those that
// do not, and chooses the first module meeting those criteria (so biases toward
// longer paths).
function (mutable r: &Resolver).choose_arbitrarily(cs: PathSet) -> (boolean, module_val::Version) {
    for m in cs.pkg_mods {
        if r.initial_selected(m.path) != "none" {
            return (true, m)
        }
    }
    if cs.pkg_mods.length() > 0 {
        return (true, cs.pkg_mods[0])
    }
    return (false, cs.mod)
}

// Resolver.check_package_problems reloads packages for the given patterns and reports
// missing and ambiguous package errors. It also reports retractions and
// deprecations for resolved modules and modules needed to build named packages.
// It also adds a sum for each updated module in the build list if we had one
// before and didn't get one while loading packages.
// We skip missing-package errors earlier in the process, since we want to
// resolve pathSets ourselves, but at that point, we don't have enough context
// to log the package-import chains leading to each error.
function (mutable r: &Resolver).check_package_problems(mutable ld: &modload::Loader, ctx: context::Context, pkg_patterns: [string]) {
    defer base::exit_if_errors()
    let mutable exit_workspace: () -> unit = nil
    if r.workspace != nil and r.workspace.has_module(ld.main_modules.versions()[0].path) {
        let mutable err: Error = nil
        (exit_workspace, err) = modload::enter_workspace(ld, ctx)
        if err != nil {
            toolchain::switch_or_fatal(ld, ctx, err)
        }
    }
    // Gather information about modules we might want to load retractions and
    // deprecations for. Loading this metadata requires at least one version
    // lookup per module, and we don't want to load information that's neither
    // relevant nor actionable.
    type ModFlags = integer
    const RESOLVED: ModFlags = 1
    const NAMED: ModFlags = 2
    const HAS_PKG: ModFlags = 4
    const DIRECT: ModFlags = 8
    let mutable relevant_mods = ({module_val::Version: ModFlags})::new()
    for (path, reason) in r.resolved_version {
        let m = module_val::Version { path: path, version: reason.version }
        relevant_mods[m] |= RESOLVED
    }
    if pkg_patterns.length() > 0 {
        let pkg_opts = modload::PackageOpts {
            vendor_modules_in_goroot_src: true,
            load_tests: *get_t,
            resolve_missing_imports: false,
            allow_errors: true,
            silence_no_go_errors: true,
        }
        let (matches, pkgs) = modload::load_packages(ld, ctx, pkg_opts, pkg_patterns...)
        for m in matches {
            if m.errs.length() > 0 {
                base::set_exit_status(1)
                break
            }
        }
        for pkg in pkgs {
            {
                let (dir, _, err) = modload::lookup(ld, "", false, pkg)
                if err != nil {
                    if dir != "" and errors::is(err, imports::err_no_go) {
                        continue
                    }
                    base::set_exit_status(1)
                    {
                        let (ambiguous_err, ok) = errors::as_type<&modload::AmbiguousImportError>(err)
                        if ok {
                            for m in ambiguous_err.modules {
                                relevant_mods[m] |= HAS_PKG
                            }
                        }
                    }
                }
            }
            {
                let m = ld.package_module(pkg)
                if m.path != "" {
                    relevant_mods[m] |= HAS_PKG
                }
            }
        }
        for match in matches {
            for pkg in match.pkgs {
                let m = ld.package_module(pkg)
                relevant_mods[m] |= NAMED
            }
        }
    }
    let mutable reqs = modload::load_mod_file(ld, ctx)
    for m in relevant_mods.keys() {
        if reqs.is_direct(m.path) {
            relevant_mods[m] |= DIRECT
        }
    }
    // Load retractions for modules mentioned on the command line and modules
    // needed to build named packages. We care about retractions of indirect
    // dependencies, since we might be able to upgrade away from them.
    struct ModMessage {
        m: module_val::Version,
        message: string,
    }
    let mutable retractions = ([ModMessage])::with_capacity(relevant_mods.length())
    for (m, flags) in relevant_mods {
        if flags & (RESOLVED | NAMED | HAS_PKG) != 0 {
            retractions = retractions.appending(ModMessage { m: m })
        }
    }
    sort::slice(retractions, function(i: integer, j: integer) -> boolean {
        return retractions[i].m.path < retractions[j].m.path
    })
    for i in 0..<retractions.length() {
        let i = i
        r.work.add(function() {
            let err = ld.check_retractions(ctx, retractions[i].m)
            {
                let (_, ok) = errors::as_type<&modload::ModuleRetractedError>(err)
                if ok {
                    retractions[i].message = err.error()
                }
            }
        })
    }
    let mutable deprecations = ([ModMessage])::with_capacity(relevant_mods.length())
    for (m, flags) in relevant_mods {
        if flags & (RESOLVED | NAMED) != 0 or flags & (HAS_PKG | DIRECT) == HAS_PKG | DIRECT {
            deprecations = deprecations.appending(ModMessage { m: m })
        }
    }
    sort::slice(deprecations, function(i: integer, j: integer) -> boolean {
        return deprecations[i].m.path < deprecations[j].m.path
    })
    for i in 0..<deprecations.length() {
        let i = i
        r.work.add(function() {
            let (deprecation, err) = modload::check_deprecation(ld, ctx, deprecations[i].m)
            if err != nil or deprecation == "" {
                return
            }
            deprecations[i].message = modload::short_message(deprecation, "")
        })
    }
    if exit_workspace != nil {
        r.work.idle().receive()
        exit_workspace()
    }
    let mutable sum_errs = ([Error])::with_length(r.build_list.length())
    for i in 0..<r.build_list.length() {
        let i = i
        let m = r.build_list[i]
        let mutable m_actual = m
        {
            let m_repl = modload::replacement(ld, m)
            if m_repl.path != "" {
                m_actual = m_repl
            }
        }
        let old = module_val::Version { path: m.path, version: r.initial_version[m.path] }
        if old.version == "" {
            continue
        }
        let mutable old_actual = old
        {
            let old_repl = modload::replacement(ld, old)
            if old_repl.path != "" {
                old_actual = old_repl
            }
        }
        if m_actual == old_actual or m_actual.version == "" or not modfetch::have_sum(ld.fetcher(), old_actual) {
            continue
        }
        r.work.add(function() {
            {
                let (_, mutable err) = ld.fetcher().download_zip(ctx, m_actual)
                if err != nil {
                    let mutable verb = "upgraded"
                    if gover::mod_compare(m.path, m.version, old.version) < 0 {
                        verb = "downgraded"
                    }
                    let mutable replaced = ""
                    if m_actual != m {
                        replaced = fmt::sprintf(" (replaced by %s)", m_actual)
                    }
                    err = fmt::errorf("%s %s %s => %s%s: error finding sum for %s: %v", verb, m.path, old.version, m.version, replaced, m_actual, err)
                    sum_errs[i] = err
                }
            }
        })
    }
    r.work.idle().receive()
    for mm in deprecations {
        if mm.message != "" {
            fmt::fprintf(os::stderr, "go: module %s is deprecated: %s\n", mm.m.path, mm.message)
        }
    }
    let mutable retract_path: string = ""
    for mm in retractions {
        if mm.message != "" {
            fmt::fprintf(os::stderr, "go: warning: %v\n", mm.message)
            if retract_path == "" {
                retract_path = mm.m.path
            } else {
                retract_path = "<module>"
            }
        }
    }
    if retract_path != "" {
        fmt::fprintf(os::stderr, "go: to switch to the latest unretracted version, run:\n\tgo get %s@latest\n", retract_path)
    }
    for err in sum_errs {
        if err != nil {
            base::error_val(err)
        }
    }
}

// Resolver.report_changes logs version changes to os.Stderr.
// reportChanges only logs changes to modules named on the command line and to
// explicitly required modules in go.mod. Most changes to indirect requirements
// are not relevant to the user and are not logged.
// reportChanges should be called after WriteGoMod.
function (r: &Resolver).report_changes(old_reqs: [module_val::Version], new_reqs: [module_val::Version]) {
    struct Change {
        path: string,
        old: string,
        new: string,
    }
    let mutable changes = ({string: Change})::new()
    for (path, reason) in r.resolved_version {
        if gover::is_toolchain(path) {
            continue
        }
        let old = r.initial_version[path]
        let new = reason.version
        if old != new and (old != "" or new != "none") {
            changes[path] = Change { path: path, old: old, new: new }
        }
    }
    for req in old_reqs {
        if gover::is_toolchain(req.path) {
            continue
        }
        let path = req.path
        let old = req.version
        let new = r.build_list_version[path]
        if old != new {
            changes[path] = Change { path: path, old: old, new: new }
        }
    }
    for req in new_reqs {
        if gover::is_toolchain(req.path) {
            continue
        }
        let path = req.path
        let old = r.initial_version[path]
        let new = req.version
        if old != new {
            changes[path] = Change { path: path, old: old, new: new }
        }
    }
    let toolchain_versions = function(reqs: [module_val::Version]) -> (string, string) {
        let mutable go_v: string = ""
        let mutable toolchain: string = ""
        for req in reqs {
            if req.path == "go" {
                go_v = req.version
            }
            if req.path == "toolchain" {
                toolchain = req.version
            }
        }
        return (go_v, toolchain)
    }
    let (old_go, old_toolchain) = toolchain_versions(old_reqs)
    let (new_go, new_toolchain) = toolchain_versions(new_reqs)
    if old_go != new_go {
        changes["go"] = Change { path: "go", old: old_go, new: new_go }
    }
    if old_toolchain != new_toolchain {
        changes["toolchain"] = Change { path: "toolchain", old: old_toolchain, new: new_toolchain }
    }
    let mutable sorted_changes = ([Change])::with_capacity(changes.length())
    for c in changes.values() {
        sorted_changes = sorted_changes.appending(c)
    }
    sort::slice(sorted_changes, function(i: integer, j: integer) -> boolean {
        let pi = sorted_changes[i].path
        let pj = sorted_changes[j].path
        if pi == pj {
            return false
        }
        when {
            pi == "go" => {
                return true
            }
            pj == "go" => {
                return false
            }
            pi == "toolchain" => {
                return true
            }
            pj == "toolchain" => {
                return false
            }
        }
        return pi < pj
    })
    for c in sorted_changes {
        if c.old == "" {
            fmt::fprintf(os::stderr, "go: added %s %s\n", c.path, c.new)
        } else if c.new == "none" or c.new == "" {
            fmt::fprintf(os::stderr, "go: removed %s %s\n", c.path, c.old)
        } else if gover::mod_compare(c.path, c.new, c.old) > 0 {
            fmt::fprintf(os::stderr, "go: upgraded %s %s => %s\n", c.path, c.old, c.new)
            if c.path == "go" and gover::compare(c.old, gover::EXPLICIT_INDIRECT_VERSION) < 0 and gover::compare(c.new, gover::EXPLICIT_INDIRECT_VERSION) >= 0 {
                fmt::fprintf(os::stderr, "\tnote: expanded dependencies to upgrade to go %s or higher; run 'go mod tidy' to clean up\n", gover::EXPLICIT_INDIRECT_VERSION)
            }
        } else {
            fmt::fprintf(os::stderr, "go: downgraded %s %s => %s\n", c.path, c.old, c.new)
        }
    }
}

// Resolver.resolve records that module m must be at its indicated version (which may be
// "none") due to query q. If some other query forces module m to be at a
// different version, resolve reports a conflict error.
function (mutable r: &Resolver).resolve(mutable s: &modload::Loader, mutable q: &Query, m: module_val::Version) {
    if m.path == "" {
        panic("internal error: resolving a module.Version with an empty path")
    }
    if s.main_modules.contains(m.path) and m.version != "" {
        report_error(q, &modload::QueryMatchesMainModulesError {
            main_modules: [module_val::Version { path: m.path }],
            pattern: q.pattern,
            query: q.version,
            pattern_is_module: s.main_modules.contains(q.pattern),
        })
        return
    }
    let (vr, ok) = r.resolved_version[m.path]
    if ok and vr.version != m.version {
        report_conflict(q, m, vr)
        return
    }
    r.resolved_version[m.path] = VersionReason { version: m.version, reason: q }
    q.resolved = q.resolved.appending(m)
}

// Resolver.update_build_list updates the module loader's global build list to be
// consistent with r.resolvedVersion, and to include additional modules
// provided that they do not conflict with the resolved versions.
// If the additional modules conflict with the resolved versions, they will be
// downgraded to a non-conflicting version (possibly "none").
// If the resulting build list is the same as the one resulting from the last
// call to updateBuildList, updateBuildList returns with changed=false.
function (mutable r: &Resolver).update_build_list(mutable ld: &modload::Loader, ctx: context::Context, additions: [module_val::Version]) -> boolean {
    let mutable changed: boolean = false
    defer base::exit_if_errors()
    let mutable resolved = ([module_val::Version])::with_capacity(r.resolved_version.length())
    for (m_path, rv) in r.resolved_version {
        if not ld.main_modules.contains(m_path) {
            resolved = resolved.appending(module_val::Version { path: m_path, version: rv.version })
        }
    }
    let mutable err: Error = nil
    (changed, err) = modload::edit_build_list(ld, ctx, additions, resolved)
    if err != nil {
        if errors::is(err, gover::err_too_new) {
            toolchain::switch_or_fatal(ld, ctx, err)
        }
        let (constraint, ok) = errors::as_type<&modload::ConstraintError>(err)
        if not ok {
            base::fatal(err)
        }
        if cfg::build_v {
            for c in constraint.conflicts {
                fmt::fprintf(os::stderr, "go: %v\n", c.string())
            }
        }
        let reason = function(m: module_val::Version) -> string {
            let (mutable rv, ok) = r.resolved_version[m.path]
            if not ok {
                return fmt::sprintf("(INTERNAL ERROR: no reason found for %v)", m)
            }
            return rv.reason.resolved_string(module_val::Version { path: m.path, version: rv.version })
        }
        for c in constraint.conflicts {
            let mutable adverb = ""
            if c.path.length() > 2 {
                adverb = "indirectly "
            }
            let first_reason = reason(c.path[0])
            let last = c.path[c.path.length() - 1]
            if c.err != nil {
                base::errorf("go: %v %srequires %v: %v", first_reason, adverb, last, c.unwrap_module_error())
            } else {
                base::errorf("go: %v %srequires %v, not %v", first_reason, adverb, last, reason(c.constraint))
            }
        }
        return false
    }
    if not changed {
        return false
    }
    let mutable mg: &modload::ModuleGraph = nil
    (mg, err) = modload::load_mod_graph(ld, ctx, "")
    if err != nil {
        toolchain::switch_or_fatal(ld, ctx, err)
    }
    r.build_list = mg.build_list()
    r.build_list_version = ({string: string})::with_capacity(r.build_list.length())
    for m in r.build_list {
        r.build_list_version[m.path] = m.version
    }
    return true
}

function reqs_from_go_mod(f: &modfile::File) -> [module_val::Version] {
    let mutable reqs = ([module_val::Version])::with_length_and_capacity(f.require.length(), 2 + f.require.length())
    for (i, r) in f.require {
        reqs[i] = r.mod
    }
    if f.go != nil {
        reqs = reqs.appending(module_val::Version { path: "go", version: f.go.version })
    }
    if f.toolchain != nil {
        reqs = reqs.appending(module_val::Version { path: "toolchain", version: f.toolchain.name })
    }
    return reqs
}

// is_no_such_module_version reports whether err indicates that the requested module
// does not exist at the requested version, either because the module does not
// exist at all or because it does not include that specific version.
function is_no_such_module_version(err: Error) -> boolean {
    if errors::is(err, os::err_not_exist) {
        return true
    }
    let (_, ok) = errors::as_type<&modload::NoMatchingVersionError>(err)
    return ok
}

// is_no_such_package_version reports whether err indicates that the requested
// package does not exist at the requested version, either because no module
// that could contain it exists at that version, or because every such module
// that does exist does not actually contain the package.
function is_no_such_package_version(err: Error) -> boolean {
    if is_no_such_module_version(err) {
        return true
    }
    let (_, ok) = errors::as_type<&modload::PackageNotInModuleError>(err)
    return ok
}

// Workspace represents the set of modules in a workspace.
// It can be used
struct Workspace {
    modules: {string: string},
}

// load_workspace loads infomation about a workspace using a go.work
// file path.
function load_workspace(work_file_path: string) -> &Workspace {
    if work_file_path == "" {
        return nil
    }
    let (_, mod_roots, err) = modload::load_work_file(work_file_path)
    if err != nil {
        return nil
    }
    let mutable w = &Workspace { modules: ({string: string})::new() }
    for mod_root in mod_roots {
        let mod_file = filepath::join(mod_root, "go.mod")
        let (_, f, err) = modload::read_mod_file(mod_file, nil)
        if err != nil {
            continue
        }
        w.modules[f.module.mod.path] = mod_root
    }
    return w
}

// Workspace.has_package reports whether there is a workspace module that could
// provide the package with the given path.
function (w: &Workspace).has_package(pkgpath: string) -> boolean {
    for (mod_path, modroot) in w.modules {
        if modload::pkg_is_in_local_module(pkgpath, mod_path, modroot) {
            return true
        }
    }
    return false
}

// Workspace.has_module reports whether there is a workspace module with the given
// path.
function (w: &Workspace).has_module(mod_path: string) -> boolean {
    let (_, ok) = w.modules[mod_path]
    return ok
}
