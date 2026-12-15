// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/go/internal/vcs/vcs.x
module vcs

import bytes
import errors
import fmt
import internal.godebug
import internal.lazyregexp
import internal.singleflight
import log
import net.url as urlpkg
import os
import os.exec
import path.filepath
import strconv
import strings
import sync
import time
import cmd.x.internal.base
import cmd.x.internal.cfg
import cmd.x.internal.search
import cmd.x.internal.str
import cmd.x.internal.web
import cmd.internal.pathcache
import cmd.internal.telemetry.counter
import "golang.org/x/mod/module" as module_val

// A Cmd describes how to use a version control system
// like Mercurial, Git, or Subversion.
export struct Cmd {
    export name: string,
    export cmd: string,
    export env: [string],
    export roots: [IsVCSRoot],
    export scheme: [string],
    export ping_cmd: string,
    export status: (&Cmd, string) -> (Status, Error),
}

// Status is the current state of a local repository.
export struct Status {
    export revision: string,
    export commit_time: time::Time,
    export uncommitted: boolean,
}

// vcs_test_repo_url is the URL of the HTTP server that serves the repos for
// vcs-test.golang.org.
// In tests, this is set to the URL of an httptest.Server hosting a
// cmd/go/internal/vcweb.Server.
export let mutable vcs_test_repo_url: string

// vcs_test_hosts is the set of hosts supported by the vcs-test server.
export let mutable vcs_test_hosts: [string]

// vcs_test_is_local_host reports whether the given URL refers to a local
// (loopback) host, such as "localhost" or "127.0.0.1:8080".
export let mutable vcs_test_is_local_host: (&urlpkg::URL) -> boolean

let default_secure_scheme: {string: boolean} = { "https": true, "git+ssh": true, "svn+ssh": true, "ssh": true }

export function (mutable v: &Cmd).is_secure(repo: string) -> boolean {
    let (u, err) = urlpkg::parse(repo)
    if err != nil {
        return false
    }
    if vcs_test_repo_url != "" and web::is_local_host(u) {
        return true
    }
    return v.is_secure_scheme(u.scheme)
}

function (v: &Cmd).is_secure_scheme(scheme: string) -> boolean {
    when v.cmd is {
        "git" => {
            {
                let allow = os::getenv("GIT_ALLOW_PROTOCOL")
                if allow != "" {
                    for s in strings::split_seq(allow, ":") {
                        if s == scheme {
                            return true
                        }
                    }
                    return false
                }
            }
        }
    }
    return default_secure_scheme[scheme]
}

// A tagCmd describes a command to list available tags
// that can be passed to tagSyncCmd.
struct TagCmd {
    cmd: string,
    pattern: string,
}

// vcs_list lists the known version control systems
let vcs_list: [&Cmd] = [vcs_hg, vcs_git, vcs_svn, vcs_fossil]

// vcs_mod is a stub for the "mod" scheme. It's returned by
// repoRootForImportDynamic, but is otherwise not treated as a VCS command.
let vcs_mod = &Cmd { name: "mod" }

// vcs_by_cmd returns the version control system for the given
// command name (hg, git, svn).
function vcs_by_cmd(cmd: string) -> &Cmd {
    for vcs in vcs_list {
        if vcs.cmd == cmd {
            return vcs
        }
    }
    return nil
}

// vcs_hg describes how to use Mercurial.
let vcs_hg = &Cmd {
    name: "Mercurial",
    cmd: "hg",
    env: ["HGPLAIN=+strictflags"],
    roots: [".hg" as VcsDirRoot],
    scheme: ["https", "http", "ssh"],
    ping_cmd: "identify -- {scheme}://{repo}",
    status: hg_status,
}

function hg_status(mutable vcs_hg: &Cmd, root_dir: string) -> (Status, Error) {
    let (mutable out, mutable err) = vcs_hg.run_output_verbose_only(root_dir, "log -r. -T {node}:{date|hgdate}")
    if err != nil {
        return (Status {}, err)
    }
    let mutable rev: string = ""
    let mutable commit_time = time::Time {}
    if out.length() > 0 {
        {
            let i = bytes::index_byte(out, ' ')
            if i > 0 {
                out = out[..<i]
            }
        }
        (rev, commit_time, err) = parse_rev_time(out)
        if err != nil {
            return (Status {}, err)
        }
    }
    (out, err) = vcs_hg.run_output_verbose_only(root_dir, "status -S")
    if err != nil {
        return (Status {}, err)
    }
    let uncommitted = out.length() > 0
    return (Status { revision: rev, commit_time: commit_time, uncommitted: uncommitted }, nil)
}

// parse_rev_time parses commit details in "revision:seconds" format.
function parse_rev_time(out: [byte]) -> (string, time::Time, Error) {
    let buf = bytes::trim_space(out) as string
    let i = strings::index_byte(buf, ':')
    if i < 1 {
        return ("", time::Time {}, errors::new("unrecognized VCS tool output"))
    }
    let rev = buf[..<i]
    let (secs, err) = strconv::parse_int(buf[i + 1..], 10, 64)
    if err != nil {
        return ("", time::Time {}, fmt::errorf("unrecognized VCS tool output: %v", err))
    }
    return (rev, time::unix(secs, 0), nil)
}

// vcs_git describes how to use Git.
let vcs_git = &Cmd {
    name: "Git",
    cmd: "git",
    roots: [VcsGitRoot {}],
    scheme: ["git", "https", "http", "git+ssh", "ssh"],
    ping_cmd: "ls-remote {scheme}://{repo}",
    status: git_status,
}

function git_status(mutable vcs_git: &Cmd, root_dir: string) -> (Status, Error) {
    let (mutable out, mutable err) = vcs_git.run_output_verbose_only(root_dir, "status --porcelain")
    if err != nil {
        return (Status {}, err)
    }
    let uncommitted = out.length() > 0
    let mutable rev: string = ""
    let mutable commit_time = time::Time {}
    (out, err) = vcs_git.run_output_verbose_only(root_dir, "-c log.showsignature=false log -1 --format=%H:%ct")
    if err != nil and not uncommitted {
        return (Status {}, err)
    } else if err == nil {
        (rev, commit_time, err) = parse_rev_time(out)
        if err != nil {
            return (Status {}, err)
        }
    }
    return (Status { revision: rev, commit_time: commit_time, uncommitted: uncommitted }, nil)
}

// vcs_svn describes how to use Subversion.
let vcs_svn = &Cmd {
    name: "Subversion",
    cmd: "svn",
    roots: [".svn" as VcsDirRoot],
    scheme: ["https", "http", "svn", "svn+ssh"],
    ping_cmd: "info -- {scheme}://{repo}",
    status: svn_status,
}

function svn_status(mutable vcs_svn: &Cmd, root_dir: string) -> (Status, Error) {
    let (mutable out, mutable err) = vcs_svn.run_output_verbose_only(root_dir, "info --show-item last-changed-revision")
    if err != nil {
        return (Status {}, err)
    }
    let rev = strings::trim_space(out as string)
    (out, err) = vcs_svn.run_output_verbose_only(root_dir, "info --show-item last-changed-date")
    if err != nil {
        return (Status {}, err)
    }
    let mutable commit_time = time::Time {}
    (commit_time, err) = time::parse(time::RFC3339, strings::trim_space(out as string))
    if err != nil {
        return (Status {}, fmt::errorf("unable to parse output of svn info: %v", err))
    }
    (out, err) = vcs_svn.run_output_verbose_only(root_dir, "status")
    if err != nil {
        return (Status {}, err)
    }
    let uncommitted = out.length() > 0
    return (Status { revision: rev, commit_time: commit_time, uncommitted: uncommitted }, nil)
}

// FOSSIL_REPO_NAME is the name go get associates with a fossil repository. In the
// real world the file can be named anything.
const FOSSIL_REPO_NAME = ".fossil"

// vcs_fossil describes how to use Fossil (fossil-scm.org)
let vcs_fossil = &Cmd {
    name: "Fossil",
    cmd: "fossil",
    roots: [".fslckout" as VcsFileRoot, "_FOSSIL_" as VcsFileRoot],
    scheme: ["https", "http"],
    status: fossil_status,
}

let err_fossil_info = errors::new("unable to parse output of fossil info")

function fossil_status(mutable vcs_fossil: &Cmd, root_dir: string) -> (Status, Error) {
    let (mutable outb, mutable err) = vcs_fossil.run_output_verbose_only(root_dir, "info")
    if err != nil {
        return (Status {}, err)
    }
    let out = outb as string
    // Extract revision and commit time.
    // Ensure line ends with UTC (known timezone offset).
    const PREFIX = "\ncheckout:"
    const SUFFIX = " UTC"
    let mutable i = strings::index(out, PREFIX)
    if i < 0 {
        return (Status {}, err_fossil_info)
    }
    let mutable checkout = out[i + PREFIX.length()..]
    i = strings::index(checkout, SUFFIX)
    if i < 0 {
        return (Status {}, err_fossil_info)
    }
    checkout = strings::trim_space(checkout[..<i])
    i = strings::index_byte(checkout, ' ')
    if i < 0 {
        return (Status {}, err_fossil_info)
    }
    let rev = checkout[..<i]
    let mutable commit_time = time::Time {}
    (commit_time, err) = time::parse_in_location(time::DATE_TIME, checkout[i + 1..], time::utc)
    if err != nil {
        return (Status {}, fmt::errorf("%v: %v", err_fossil_info, err))
    }
    (outb, err) = vcs_fossil.run_output_verbose_only(root_dir, "changes --differ")
    if err != nil {
        return (Status {}, err)
    }
    let uncommitted = outb.length() > 0
    return (Status { revision: rev, commit_time: commit_time, uncommitted: uncommitted }, nil)
}

export function (v: &Cmd).string() -> string {
    return v.name
}

// Cmd.run runs the command line cmd in the given directory.
// keyval is a list of key, value pairs. run expands
// instances of {key} in cmd into value, but only after
// splitting cmd into individual arguments.
// If an error occurs, run prints the command line and the
// command's combined stdout+stderr to standard error.
// Otherwise run discards the command's output.
function (mutable v: &Cmd).run(dir: string, cmd: string, keyval: [string]...) -> Error {
    let (_, err) = v.run1(dir, cmd, keyval, true)
    return err
}

// Cmd.run_verbose_only is like run but only generates error output to standard error in verbose mode.
function (mutable v: &Cmd).run_verbose_only(dir: string, cmd: string, keyval: [string]...) -> Error {
    let (_, err) = v.run1(dir, cmd, keyval, false)
    return err
}

// Cmd.run_output is like run but returns the output of the command.
function (mutable v: &Cmd).run_output(dir: string, cmd: string, keyval: [string]...) -> ([byte], Error) {
    return v.run1(dir, cmd, keyval, true)
}

// Cmd.run_output_verbose_only is like runOutput but only generates error output to
// standard error in verbose mode.
function (mutable v: &Cmd).run_output_verbose_only(dir: string, cmd: string, keyval: [string]...) -> ([byte], Error) {
    return v.run1(dir, cmd, keyval, false)
}

// Cmd.run1 is the generalized implementation of run and runOutput.
function (v: &Cmd).run1(dir: string, cmdline: string, keyval: [string], verbose: boolean) -> ([byte], Error) {
    let mutable m = ({string: string})::new()
    {
        let mutable i = 0
        while i < keyval.length() {
            m[keyval[i]] = keyval[i + 1]
            i += 2
        }
    }
    let mutable args = strings::fields(cmdline)
    for (i, arg) in args {
        args[i] = expand(m, arg)
    }
    let (_, mutable err) = pathcache::look_path(v.cmd)
    if err != nil {
        fmt::fprintf(os::stderr, "go: missing %s command. See https://go.dev/s/gogetcmd\n", v.name)
        return (nil, err)
    }
    let mutable cmd = exec::command(v.cmd, args...)
    cmd.dir = dir
    if v.env != nil {
        cmd.env = cmd.environ().extend(v.env)
    }
    if cfg::build_x {
        fmt::fprintf(os::stderr, "cd %s\n", dir)
        fmt::fprintf(os::stderr, "%s %s\n", v.cmd, strings::join(args, " "))
    }
    let mutable out: [byte] = nil
    (out, err) = cmd.output()
    if err != nil {
        if verbose or cfg::build_v {
            fmt::fprintf(os::stderr, "# cd %s; %s %s\n", dir, v.cmd, strings::join(args, " "))
            {
                let (ee, ok) = try_as<&exec::ExitError>(err)
                if ok and ee.stderr.length() > 0 {
                    os::stderr.write(ee.stderr)
                } else {
                    fmt::fprintln(os::stderr, err.error())
                }
            }
        }
    }
    return (out, err)
}

// Cmd.ping pings to determine scheme to use.
export function (mutable v: &Cmd).ping(scheme: string, repo: string) -> Error {
    let mutable dir = cfg::gomodcache
    if not cfg::modules_enabled {
        dir = filepath::join(cfg::build_context.gopath, "src")
    }
    os::mkdir_all(dir, 0o777)
    let (release, err) = base::acquire_net()
    if err != nil {
        return err
    }
    defer release()
    return v.run_verbose_only(dir, v.ping_cmd, "scheme", scheme, "repo", repo)
}

// A vcsPath describes how to convert an import path into a
// version control system and repository name.
struct VcsPath {
    path_prefix: string,
    regexp: &lazyregexp::Regexp,
    repo: string,
    vcs: string,
    check: ({string: string}) -> Error,
    schemeless_repo: boolean,
}

let mutable allowmultiplevcs = godebug::new("allowmultiplevcs")

// from_dir inspects dir and its parents to determine the
// version control system and code repository to use.
// If no repository is found, FromDir returns an error
// equivalent to os.ErrNotExist.
export function from_dir(mutable dir: string, mutable src_root: string) -> (string, &Cmd, Error) {
    let mutable repo_dir: string = ""
    let mutable vcs_cmd: &Cmd = nil
    dir = filepath::clean(dir)
    if src_root != "" {
        src_root = filepath::clean(src_root)
        if dir.length() <= src_root.length() or dir[src_root.length()] != filepath::SEPARATOR {
            return ("", nil, fmt::errorf("directory %q is outside source root %q", dir, src_root))
        }
    }
    let orig_dir = dir
    while dir.length() > src_root.length() {
        for vcs in vcs_list {
            if is_vcs_root_dir(dir, vcs.roots) {
                if vcs_cmd == nil {
                    vcs_cmd = vcs
                    repo_dir = dir
                    if allowmultiplevcs.value() == "1" {
                        allowmultiplevcs.inc_non_default()
                        return (repo_dir, vcs_cmd, nil)
                    }
                    continue
                }
                if vcs_cmd == vcs_git and vcs == vcs_git {
                    continue
                }
                return ("", nil, fmt::errorf("multiple VCS detected: %s in %q, and %s in %q", vcs_cmd.cmd, repo_dir, vcs.cmd, dir))
            }
        }
        let ndir = filepath::dir(dir)
        if ndir.length() >= dir.length() {
            break
        }
        dir = ndir
    }
    if vcs_cmd == nil {
        return ("", nil, &VcsNotFoundError { dir: orig_dir })
    }
    return (repo_dir, vcs_cmd, nil)
}

// is_vcs_root_dir reports whether dir is a VCS root according to roots.
function is_vcs_root_dir(dir: string, roots: [IsVCSRoot]) -> boolean {
    for root in roots {
        if root.is_root(dir) {
            return true
        }
    }
    return false
}

interface IsVCSRoot {
    private function is_root(dir: string) -> boolean
}

// VcsFileRoot identifies a VCS root by the presence of a regular file.
type VcsFileRoot = string

function (vfr: VcsFileRoot).is_root(dir: string) -> boolean {
    let (fi, err) = os::stat(filepath::join(dir, vfr as string))
    return err == nil and fi.mode().is_regular()
}

// VcsDirRoot identifies a VCS root by the presence of a directory.
type VcsDirRoot = string

function (vdr: VcsDirRoot).is_root(dir: string) -> boolean {
    let (fi, err) = os::stat(filepath::join(dir, vdr as string))
    return err == nil and fi.is_dir()
}

// VcsGitRoot identifies a Git root by the presence of a .git directory or a .git worktree file.
// See https://go.dev/issue/58218.
struct VcsGitRoot {}

function (VcsGitRoot).is_root(dir: string) -> boolean {
    let path = filepath::join(dir, ".git")
    let (mutable fi, mutable err) = os::stat(path)
    if err != nil {
        return false
    }
    if fi.is_dir() {
        return true
    }
    if not fi.mode().is_regular() or fi.size() == 0 or fi.size() > 4096 {
        return false
    }
    let mutable raw: [byte] = nil
    (raw, err) = os::read_file(path)
    if err != nil {
        return false
    }
    let (rest, ok) = strings::cut_prefix(raw as string, "gitdir:")
    if not ok {
        return false
    }
    let mutable gitdir = strings::trim_space(rest)
    if gitdir == "" {
        return false
    }
    if not filepath::is_abs(gitdir) {
        gitdir = filepath::join(dir, gitdir)
    }
    (fi, err) = os::stat(gitdir)
    return err == nil and fi.is_dir()
}

struct VcsNotFoundError {
    dir: string,
}

export function (e: &VcsNotFoundError).error() -> string {
    return fmt::sprintf("directory %q is not using a known version control system", e.dir)
}

export function (e: &VcsNotFoundError).is(err: Error) -> boolean {
    return err == os::err_not_exist
}

// A govcsRule is a single GOVCS rule like private:hg|svn.
struct GovcsRule {
    pattern: string,
    allowed: [string],
}

// A govcsConfig is a full GOVCS configuration.
type GovcsConfig = [GovcsRule]

function parse_govcs(mutable s: string) -> (GovcsConfig, Error) {
    s = strings::trim_space(s)
    if s == "" {
        return (nil, nil)
    }
    let mutable cfg: GovcsConfig = nil
    let mutable have = ({string: string})::new()
    for item in strings::split_seq(s, ",") {
        item = strings::trim_space(item)
        if item == "" {
            return (nil, fmt::errorf("empty entry in GOVCS"))
        }
        let (mutable pattern, mutable list, found) = strings::cut(item, ":")
        if not found {
            return (nil, fmt::errorf("malformed entry in GOVCS (missing colon): %q", item))
        }
        (pattern, list) = (strings::trim_space(pattern), strings::trim_space(list))
        if pattern == "" {
            return (nil, fmt::errorf("empty pattern in GOVCS: %q", item))
        }
        if list == "" {
            return (nil, fmt::errorf("empty VCS list in GOVCS: %q", item))
        }
        if search::is_relative_path(pattern) {
            return (nil, fmt::errorf("relative pattern not allowed in GOVCS: %q", pattern))
        }
        {
            let old = have[pattern]
            if old != "" {
                return (nil, fmt::errorf("unreachable pattern in GOVCS: %q after %q", item, old))
            }
        }
        have[pattern] = item
        let mutable allowed = strings::split(list, "|")
        for (i, a) in allowed {
            a = strings::trim_space(a)
            if a == "" {
                return (nil, fmt::errorf("empty VCS name in GOVCS: %q", item))
            }
            allowed[i] = a
        }
        cfg = cfg.appending(GovcsRule { pattern: pattern, allowed: allowed })
    }
    return (cfg, nil)
}

function (c: &GovcsConfig).allow(path: string, private: boolean, vcs: string) -> boolean {
    for rule in *c {
        let mutable match = false
        when rule.pattern is {
            "private" => {
                match = private
            }
            "public" => {
                match = not private
            }
            _ => {
                match = module_val::match_prefix_patterns(rule.pattern, path)
            }
        }
        if not match {
            continue
        }
        for allow in rule.allowed {
            if allow == vcs or allow == "all" {
                return true
            }
        }
        return false
    }
    return false
}

let mutable govcs: GovcsConfig

let mutable govcs_err: Error

let mutable govcs_once: sync::Once

// default_govcs is the default setting for GOVCS.
// Setting GOVCS adds entries ahead of these but does not remove them.
// (They are appended to the parsed GOVCS setting.)
// The rationale behind allowing only Git and Mercurial is that
// these two systems have had the most attention to issues
// of being run as clients of untrusted servers. In contrast,
// Bazaar, Fossil, and Subversion have primarily been used
// in trusted, authenticated environments and are not as well
// scrutinized as attack surfaces.
// See golang.org/issue/41730 for details.
let default_govcs: GovcsConfig = [GovcsRule { pattern: "private", allowed: ["all"] }, GovcsRule { pattern: "public", allowed: ["git", "hg"] }]

// check_govcs checks whether the policy defined by the environment variable
// GOVCS allows the given vcs command to be used with the given repository
// root path. Note that root may not be a real package or module path; it's
// the same as the root path in the go-import meta tag.
function check_govcs(vcs: &Cmd, root: string) -> Error {
    if vcs == vcs_mod {
        return nil
    }
    govcs_once.do(function() {
        (govcs, govcs_err) = parse_govcs(os::getenv("GOVCS"))
        govcs = govcs.extend(default_govcs)
    })
    if govcs_err != nil {
        return govcs_err
    }
    let private = module_val::match_prefix_patterns(cfg::goprivate, root)
    if not govcs.allow(root, private, vcs.cmd) {
        let mutable what = "public"
        if private {
            what = "private"
        }
        return fmt::errorf("GOVCS disallows using %s for %s %s; see 'go help vcs'", vcs.cmd, what, root)
    }
    return nil
}

// RepoRoot describes the repository root for a tree of source code.
export struct RepoRoot {
    export repo: string,
    export root: string,
    export sub_dir: string,
    export is_custom: boolean,
    export vcs: &Cmd,
}

function http_prefix(s: string) -> string {
    for prefix in ([string; 2]) { "http:", "https:" } {
        if strings::has_prefix(s, prefix) {
            return prefix
        }
    }
    return ""
}

// ModuleMode specifies whether to prefer modules when looking up code sources.
export type ModuleMode = integer

export const IGNORE_MOD: ModuleMode = 0

export const PREFER_MOD: ModuleMode = 1

// repo_root_for_import_path analyzes importPath to determine the
// version control system, and code repository to use.
export function repo_root_for_import_path(import_path: string, mod: ModuleMode, security: web::SecurityMode) -> (&RepoRoot, Error) {
    let (mutable rr, mutable err) = repo_root_from_vcs_paths(import_path, security, vcs_paths)
    if err == err_unknown_site {
        (rr, err) = repo_root_for_import_dynamic(import_path, mod, security)
        if err != nil {
            err = import_errorf(import_path, "unrecognized import path %q: %v", import_path, err)
        }
    }
    if err == nil and strings::contains(import_path, "...") and strings::contains(rr.root, "...") {
        rr = nil
        err = import_errorf(import_path, "cannot expand ... in %q", import_path)
    }
    if err == nil {
        if rr.vcs == vcs_mod {
            counter::inc("go/vcs:mod")
        } else {
            counter::inc("go/vcs:" + rr.vcs.cmd)
        }
    }
    return (rr, err)
}

let err_unknown_site = errors::new("dynamic lookup required to find mapping")

// repo_root_from_vcs_paths attempts to map importPath to a repoRoot
// using the mappings defined in vcsPaths.
function repo_root_from_vcs_paths(import_path: string, security: web::SecurityMode, vcs_paths: [&VcsPath]) -> (&RepoRoot, Error) {
    if str::has_path_prefix(import_path, "example.net") {
        return (nil, fmt::errorf("no modules on example.net"))
    }
    if import_path == "rsc.io" {
        return (nil, fmt::errorf("rsc.io is not a module"))
    }
    {
        let prefix = http_prefix(import_path)
        if prefix != "" {
            return (nil, fmt::errorf("%q not allowed in import path", prefix + "//"))
        }
    }
    for srv in vcs_paths {
        if not str::has_path_prefix(import_path, srv.path_prefix) {
            continue
        }
        let m = srv.regexp.find_string_submatch(import_path)
        if m == nil {
            if srv.path_prefix != "" {
                return (nil, import_errorf(import_path, "invalid %s import path %q", srv.path_prefix, import_path))
            }
            continue
        }
        let mutable match: {string: string} = { "prefix": srv.path_prefix + "/", "import": import_path }
        for (i, name) in srv.regexp.subexp_names() {
            if name != "" and match[name] == "" {
                match[name] = m[i]
            }
        }
        if srv.vcs != "" {
            match["vcs"] = expand(match, srv.vcs)
        }
        if srv.repo != "" {
            match["repo"] = expand(match, srv.repo)
        }
        if srv.check != nil {
            {
                let err = srv.check(match)
                if err != nil {
                    return (nil, err)
                }
            }
        }
        let mutable vcs = vcs_by_cmd(match["vcs"])
        if vcs == nil {
            return (nil, fmt::errorf("unknown version control system %q", match["vcs"]))
        }
        {
            let err = check_govcs(vcs, match["root"])
            if err != nil {
                return (nil, err)
            }
        }
        let mutable repo_url: string = ""
        if not srv.schemeless_repo {
            repo_url = match["repo"]
        } else {
            let repo = match["repo"]
            let mutable ok: boolean = false
            (repo_url, ok) = intercept_vcs_test(repo, vcs, security)
            if not ok {
                let (scheme, err) = function() -> (string, Error) {
                    for s in vcs.scheme {
                        if security == web::SECURE_ONLY and not vcs.is_secure_scheme(s) {
                            continue
                        }
                        if vcs.ping_cmd == "" {
                            return (s, nil)
                        }
                        {
                            let err = vcs.ping(s, repo)
                            if err == nil {
                                return (s, nil)
                            }
                        }
                    }
                    let mutable security_frag = ""
                    if security == web::SECURE_ONLY {
                        security_frag = "secure "
                    }
                    return ("", fmt::errorf("no %sprotocol found for repository", security_frag))
                }()
                if err != nil {
                    return (nil, err)
                }
                repo_url = scheme + "://" + repo
            }
        }
        let rr = &RepoRoot { repo: repo_url, root: match["root"], vcs: vcs }
        return (rr, nil)
    }
    return (nil, err_unknown_site)
}

function intercept_vcs_test(mutable repo: string, mutable vcs: &Cmd, security: web::SecurityMode) -> (string, boolean) {
    if vcs_test_repo_url == "" {
        return ("", false)
    }
    if vcs == vcs_mod {
        return ("", false)
    }
    {
        let (scheme, path, ok) = strings::cut(repo, "://")
        if ok {
            if security == web::SECURE_ONLY and not vcs.is_secure_scheme(scheme) {
                return ("", false)
            }
            repo = path
        }
    }
    for host in vcs_test_hosts {
        if not str::has_path_prefix(repo, host) {
            continue
        }
        let http_url = vcs_test_repo_url + strings::trim_prefix(repo, host)
        if vcs == vcs_svn {
            let (u, mutable err) = urlpkg::parse(http_url + "?vcwebsvn=1")
            if err != nil {
                panic(fmt::sprintf("invalid vcs-test repo URL: %v", err))
            }
            let mutable svn_url: [byte] = nil
            (svn_url, err) = web::get_bytes(u)
            svn_url = bytes::trim_space(svn_url)
            if err == nil and svn_url.length() > 0 {
                return ((svn_url as string) + strings::trim_prefix(repo, host), true)
            }
        }
        return (http_url, true)
    }
    return ("", false)
}

// url_for_import_path returns a partially-populated URL for the given Go import path.
// The URL leaves the Scheme field blank so that web.Get will try any scheme
// allowed by the selected security mode.
function url_for_import_path(import_path: string) -> (&urlpkg::URL, Error) {
    let mutable slash = strings::index(import_path, "/")
    if slash < 0 {
        slash = import_path.length()
    }
    let host = import_path[..<slash]
    let mutable path = import_path[slash..]
    if not strings::contains(host, ".") {
        return (nil, errors::new("import path does not begin with hostname"))
    }
    if path.length() == 0 {
        path = "/"
    }
    return (&urlpkg::URL { host: host, path: path, raw_query: "go-get=1" }, nil)
}

// repo_root_for_import_dynamic finds a *RepoRoot for a custom domain that's not
// statically known by repoRootFromVCSPaths.
// This handles custom import paths like "name.tld/pkg/foo" or just "name.tld".
function repo_root_for_import_dynamic(import_path: string, mod: ModuleMode, security: web::SecurityMode) -> (&RepoRoot, Error) {
    let (mutable url, mutable err) = url_for_import_path(import_path)
    if err != nil {
        return (nil, err)
    }
    let mutable resp: &web::Response = nil
    (resp, err) = web::get(security, url)
    if err != nil {
        let mutable msg = "https fetch: %v"
        if security == web::INSECURE {
            msg = "http/" + msg
        }
        return (nil, fmt::errorf(msg, err))
    }
    let body = resp.body
    defer body.close()
    let mutable imports: [MetaImport] = nil
    (imports, err) = parse_meta_go_imports(body, mod)
    if imports.length() == 0 {
        {
            let resp_err = resp.err()
            if resp_err != nil {
                return (nil, resp_err)
            }
        }
    }
    if err != nil {
        return (nil, fmt::errorf("parsing %s: %v", import_path, err))
    }
    let mutable mmi = MetaImport {}
    (mmi, err) = match_go_import(imports, import_path)
    if err != nil {
        {
            let (_, ok) = try_as<ImportMismatchError>(err)
            if not ok {
                return (nil, fmt::errorf("parse %s: %v", url, err))
            }
        }
        return (nil, fmt::errorf("parse %s: no go-import meta tags (%s)", resp.url, err))
    }
    if cfg::build_v {
        log::printf("get %q: found meta tag %#v at %s", import_path, mmi, url)
    }
    if mmi.prefix != import_path {
        if cfg::build_v {
            log::printf("get %q: verifying non-authoritative meta tag", import_path)
        }
        let mutable imports: [MetaImport] = nil
        (url, imports, err) = meta_imports_for_prefix(mmi.prefix, mod, security)
        if err != nil {
            return (nil, err)
        }
        let (meta_import2, err) = match_go_import(imports, import_path)
        if err != nil or mmi != meta_import2 {
            return (nil, fmt::errorf("%s and %s disagree about go-import for %s", resp.url, url, mmi.prefix))
        }
    }
    {
        let err = validate_repo_sub_dir(mmi.sub_dir)
        if err != nil {
            return (nil, fmt::errorf("%s: invalid subdirectory %q: %v", resp.url, mmi.sub_dir, err))
        }
    }
    {
        let err = validate_repo_root(mmi.repo_root)
        if err != nil {
            return (nil, fmt::errorf("%s: invalid repo root %q: %v", resp.url, mmi.repo_root, err))
        }
    }
    let mutable vcs: &Cmd = nil
    if mmi.vcs == "mod" {
        vcs = vcs_mod
    } else {
        vcs = vcs_by_cmd(mmi.vcs)
        if vcs == nil {
            return (nil, fmt::errorf("%s: unknown vcs %q", resp.url, mmi.vcs))
        }
    }
    {
        let err = check_govcs(vcs, mmi.prefix)
        if err != nil {
            return (nil, err)
        }
    }
    let (mutable repo_url, ok) = intercept_vcs_test(mmi.repo_root, vcs, security)
    if not ok {
        repo_url = mmi.repo_root
    }
    let rr = &RepoRoot { repo: repo_url, root: mmi.prefix, sub_dir: mmi.sub_dir, is_custom: true, vcs: vcs }
    return (rr, nil)
}

// validate_repo_sub_dir returns an error if subdir is not a valid subdirectory path.
// We consider a subdirectory path to be valid as long as it doesn't have a leading
// slash (/) or hyphen (-).
function validate_repo_sub_dir(subdir: string) -> Error {
    if subdir == "" {
        return nil
    }
    if subdir[0] == '/' {
        return errors::new("leading slash")
    }
    if subdir[0] == '-' {
        return errors::new("leading hyphen")
    }
    return nil
}

// validate_repo_root returns an error if repoRoot does not seem to be
// a valid URL with scheme.
function validate_repo_root(repo_root: string) -> Error {
    let (url, err) = urlpkg::parse(repo_root)
    if err != nil {
        return err
    }
    if url.scheme == "" {
        return errors::new("no scheme")
    }
    if url.scheme == "file" {
        return errors::new("file scheme disallowed")
    }
    return nil
}

let mutable fetch_group: singleflight::Group

let mutable fetch_cache_mu: sync::Mutex

let mutable fetch_cache = ({string: FetchResult})::new()

// meta_imports_for_prefix takes a package's root import path as declared in a <meta> tag
// and returns its HTML discovery URL and the parsed metaImport lines
// found on the page.
// The importPath is of the form "golang.org/x/tools".
// It is an error if no imports are found.
// url will still be valid if err != nil.
// The returned url will be of the form "https://golang.org/x/tools?go-get=1"
function meta_imports_for_prefix(import_prefix: string, mod: ModuleMode, security: web::SecurityMode) -> (&urlpkg::URL, [MetaImport], Error) {
    let set_cache = function(res: FetchResult) -> (FetchResult, Error) {
        fetch_cache_mu.lock()
        defer fetch_cache_mu.unlock()
        fetch_cache[import_prefix] = res
        return (res, nil)
    }
    let (resi, _, _) = fetch_group.do(import_prefix, function() -> (any, Error) {
        let mutable err: Error = nil
        fetch_cache_mu.lock()
        {
            let (res, ok) = fetch_cache[import_prefix]
            if ok {
                fetch_cache_mu.unlock()
                return (res, nil)
            }
        }
        fetch_cache_mu.unlock()
        let mutable url: &urlpkg::URL = nil
        (url, err) = url_for_import_path(import_prefix)
        if err != nil {
            return set_cache(FetchResult { err: err })
        }
        let mutable resp: &web::Response = nil
        (resp, err) = web::get(security, url)
        if err != nil {
            return set_cache(FetchResult { url: url, err: fmt::errorf("fetching %s: %v", import_prefix, err) })
        }
        let body = resp.body
        defer body.close()
        let mutable imports: [MetaImport] = nil
        (imports, err) = parse_meta_go_imports(body, mod)
        if imports.length() == 0 {
            {
                let resp_err = resp.err()
                if resp_err != nil {
                    return set_cache(FetchResult { url: url, err: resp_err })
                }
            }
        }
        if err != nil {
            return set_cache(FetchResult { url: url, err: fmt::errorf("parsing %s: %v", resp.url, err) })
        }
        if imports.length() == 0 {
            err = fmt::errorf("fetching %s: no go-import meta tag found in %s", import_prefix, resp.url)
        }
        return set_cache(FetchResult { url: url, imports: imports, err: err })
    })
    let res = assert_as<FetchResult>(resi)
    return (res.url, res.imports, res.err)
}

struct FetchResult {
    url: &urlpkg::URL,
    imports: [MetaImport],
    err: Error,
}

// MetaImport represents the parsed <meta name="go-import"
// content="prefix vcs reporoot subdir" /> tags from HTML files.
struct MetaImport {
    export prefix: string,
    export vcs: string,
    export repo_root: string,
    export sub_dir: string,
}

// An ImportMismatchError is returned where metaImport/s are present
// but none match our import path.
export struct ImportMismatchError {
    import_path: string,
    mismatches: [string],
}

export function (m: ImportMismatchError).error() -> string {
    let mutable formatted_strings = ([string])::with_length(m.mismatches.length())
    for (i, pre) in m.mismatches {
        formatted_strings[i] = fmt::sprintf("meta tag %s did not match import path %s", pre, m.import_path)
    }
    return strings::join(formatted_strings, ", ")
}

// match_go_import returns the metaImport from imports matching importPath.
// An error is returned if there are multiple matches.
// An ImportMismatchError is returned if none match.
function match_go_import(imports: [MetaImport], import_path: string) -> (MetaImport, Error) {
    let mutable match = -1
    let mutable err_import_mismatch = ImportMismatchError { import_path: import_path }
    for (i, im) in imports {
        if not str::has_path_prefix(import_path, im.prefix) {
            err_import_mismatch.mismatches = err_import_mismatch.mismatches.appending(im.prefix)
            continue
        }
        if match >= 0 {
            if imports[match].vcs == "mod" and im.vcs != "mod" {
                break
            }
            return (MetaImport {}, fmt::errorf("multiple meta tags match import path %q", import_path))
        }
        match = i
    }
    if match == -1 {
        return (MetaImport {}, err_import_mismatch)
    }
    return (imports[match], nil)
}

// expand rewrites s to replace {k} with match[k] for each key k in match.
function expand(match: {string: string}, s: string) -> string {
    let mutable old_new = ([string])::with_capacity(2 * match.length())
    for (k, v) in match {
        old_new = old_new.appending_all(["{" + k + "}", v])
    }
    return strings::new_replacer(old_new...).replace(s)
}

// vcs_paths defines the meaning of import paths referring to
// commonly-used VCS hosting sites (github.com/user/dir)
// and import paths referring to a fully-qualified importPath
// containing a VCS type (foo.com/repo.git/dir)
let vcs_paths: [&VcsPath] = [&VcsPath {
    path_prefix: "github.com",
    regexp: lazyregexp::new("^(?P<root>github\\.com/[\\w.\\-]+/[\\w.\\-]+)(/[\\w.\\-]+)*$"),
    vcs: "git",
    repo: "https://{root}",
    check: no_vcs_suffix,
}, &VcsPath {
    path_prefix: "bitbucket.org",
    regexp: lazyregexp::new("^(?P<root>bitbucket\\.org/(?P<bitname>[\\w.\\-]+/[\\w.\\-]+))(/[\\w.\\-]+)*$"),
    vcs: "git",
    repo: "https://{root}",
    check: no_vcs_suffix,
}, &VcsPath {
    path_prefix: "hub.jazz.net/git",
    regexp: lazyregexp::new("^(?P<root>hub\\.jazz\\.net/git/[a-z0-9]+/[\\w.\\-]+)(/[\\w.\\-]+)*$"),
    vcs: "git",
    repo: "https://{root}",
    check: no_vcs_suffix,
}, &VcsPath {
    path_prefix: "git.apache.org",
    regexp: lazyregexp::new("^(?P<root>git\\.apache\\.org/[a-z0-9_.\\-]+\\.git)(/[\\w.\\-]+)*$"),
    vcs: "git",
    repo: "https://{root}",
}, &VcsPath {
    path_prefix: "git.openstack.org",
    regexp: lazyregexp::new("^(?P<root>git\\.openstack\\.org/[\\w.\\-]+/[\\w.\\-]+)(\\.git)?(/[\\w.\\-]+)*$"),
    vcs: "git",
    repo: "https://{root}",
}, &VcsPath {
    path_prefix: "chiselapp.com",
    regexp: lazyregexp::new("^(?P<root>chiselapp\\.com/user/[A-Za-z0-9]+/repository/[\\w.\\-]+)$"),
    vcs: "fossil",
    repo: "https://{root}",
}, &VcsPath { regexp: lazyregexp::new("(?P<root>(?P<repo>([a-z0-9.\\-]+\\.)+[a-z0-9.\\-]+(:[0-9]+)?(/~?[\\w.\\-]+)+?)\\.(?P<vcs>fossil|git|hg|svn))(/~?[\\w.\\-]+)*$"), schemeless_repo: true }]

// no_vcs_suffix checks that the repository name does not
// end in .foo for any version control system foo.
// The usual culprit is ".git".
function no_vcs_suffix(match: {string: string}) -> Error {
    let repo = match["repo"]
    for vcs in vcs_list {
        if strings::has_suffix(repo, "." + vcs.cmd) {
            return fmt::errorf("invalid version control suffix in %s path", match["prefix"])
        }
    }
    return nil
}

// ImportError is a copy of load.importError, made to avoid a dependency cycle
// on cmd/go/internal/load. It just needs to satisfy load.ImportPathError.
struct ImportError {
    import_path_field: string,
    err: Error,
}

function import_errorf(path: string, format: string, args: [any]...) -> Error {
    let mutable err = &ImportError { import_path_field: path, err: fmt::errorf(format, args...) }
    {
        let err_str = err.error()
        if not strings::contains(err_str, path) {
            panic(fmt::sprintf("path %q not in error %q", path, err_str))
        }
    }
    return err
}

export function (e: &ImportError).error() -> string {
    return e.err.error()
}

export function (e: &ImportError).unwrap() -> Error {
    return errors::unwrap(e.err)
}

export function (e: &ImportError).import_path() -> string {
    return e.import_path_field
}
