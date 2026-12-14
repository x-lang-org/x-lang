// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modfetch/codehost/vcs.go
module codehost

import context
import errors
import fmt
import internal.lazyregexp
import io
import io.fs
import os
import path.filepath
import sort
import strconv
import strings
import sync
import sync.atomic
import time
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.lockedfile
import cmd.go.internal.str
import cmd.internal.par
import "golang.org/x/mod/semver"
import syscall

// A VCSError indicates an error using a version control system.
// The implication of a VCSError is that we know definitively where
// to get the code, but we can't access it due to the error.
// The caller should report this error instead of continuing to probe
// other possible module paths.
// TODO(golang.org/issue/31730): See if we can invert this. (Return a
// distinguished error for “repo not found” and treat everything else
// as terminal.)
export struct VCSError {
    export err: Error,
}

export function (e: &VCSError).error() -> string {
    return e.err.error()
}

export function (e: &VCSError).unwrap() -> Error {
    return e.err
}

function vcs_errorf(format: string, a: [any]...) -> Error {
    return &VCSError { err: fmt::errorf(format, a...) }
}

struct VcsCacheKey {
    vcs: string,
    remote: string,
    local: boolean,
}

export function new_repo(ctx: context::Context, vcs: string, remote: string, local: boolean) -> (Repo, Error) {
    return vcs_repo_cache.do(VcsCacheKey { vcs: vcs, remote: remote, local: local }, function() -> (Repo, Error) {
        let (repo, err) = new_vcs_repo(ctx, vcs, remote, local)
        if err != nil {
            return (nil, &VCSError { err: err })
        }
        return (repo, nil)
    })
}

let mutable vcs_repo_cache: par::ErrCache<VcsCacheKey, Repo>

struct VcsRepo {
    mu: lockedfile::Mutex,
    remote: string,
    cmd: &VcsCmd,
    dir: string,
    local: boolean,
    tags_once: sync::Once,
    tags_field: {string: boolean},
    branches_once: sync::Once,
    branches: {string: boolean},
    fetch_once: sync::Once,
    fetch_err: Error,
    fetched: atomic::Bool,
    repo_sum_once: sync::Once,
    repo_sum: string,
    stat_cache: par::ErrCache<string, &RevInfo>,
    read_file_cache: par::ErrCache<[string; 2], [byte]>,
}

function new_vcs_repo(ctx: context::Context, vcs: string, remote: string, local: boolean) -> (Repo, Error) {
    if vcs == "git" {
        return new_git_repo(ctx, remote, local)
    }
    let mutable r = &VcsRepo { remote: remote, local: local }
    let cmd = vcs_cmds[vcs]
    if cmd == nil {
        return (nil, fmt::errorf("unknown vcs: %s %s", vcs, remote))
    }
    r.cmd = cmd
    if local {
        let (info, err) = os::stat(remote)
        if err != nil {
            return (nil, err)
        }
        if not info.is_dir() {
            return (nil, fmt::errorf("%s exists but is not a directory", remote))
        }
        r.dir = remote
        r.mu.path = r.dir + ".lock"
        return (r, nil)
    }
    if not strings::contains(remote, "://") {
        return (nil, fmt::errorf("invalid vcs remote: %s %s", vcs, remote))
    }
    let mutable err: Error = nil
    (r.dir, r.mu.path, err) = work_dir(ctx, VCS_WORK_DIR_TYPE + vcs, r.remote)
    if err != nil {
        return (nil, err)
    }
    if cmd.init == nil {
        return (r, nil)
    }
    let mutable unlock: () -> unit = nil
    (unlock, err) = r.mu.lock()
    if err != nil {
        return (nil, err)
    }
    defer unlock()
    {
        let (_, err) = os::stat(filepath::join(r.dir, "." + vcs))
        if err != nil {
            let (release, mutable err) = base::acquire_net()
            if err != nil {
                return (nil, err)
            }
            (_, err) = run(ctx, r.dir, cmd.init(r.remote))
            if err == nil and cmd.post_init != nil {
                err = cmd.post_init(ctx, r)
            }
            release()
            if err != nil {
                os::remove_all(r.dir)
                return (nil, err)
            }
        }
    }
    return (r, nil)
}

const VCS_WORK_DIR_TYPE = "vcs1."

struct VcsCmd {
    vcs: string,
    init: (string) -> [string],
    post_init: (context::Context, &VcsRepo) -> Error,
    repo_sum: (string) -> [string],
    lookup_ref: (string, string) -> [string],
    tags: (string) -> [string],
    tags_needs_fetch: boolean,
    tag_re: &lazyregexp::Regexp,
    branches: (string) -> [string],
    branches_needs_fetch: boolean,
    branch_re: &lazyregexp::Regexp,
    bad_local_rev_re: &lazyregexp::Regexp,
    stat_local: (string, string) -> [string],
    parse_stat: (string, string) -> (&RevInfo, Error),
    fetch: [string],
    latest: string,
    descends_from: (string, string) -> [string],
    recent_tags: (string) -> [string],
    read_file: (string, string, string) -> [string],
    read_zip: (string, string, string, string) -> [string],
    do_read_zip: (context::Context, io::Writer, string, string, string, string) -> Error,
}

let re = lazyregexp::new

let vcs_cmds = {
    "hg": &VcsCmd {
        vcs: "hg",
        repo_sum: function(remote: string) -> [string] {
            return [
                "hg",
                "--config=extensions.goreposum=" + filepath::join(cfg::goroot, "lib/hg/goreposum.py"),
                "goreposum", "--", remote
            ]
        },
        lookup_ref: function(remote: string, ref: string) -> [string] {
            return [
                "hg",
                "--config=extensions.goreposum=" + filepath::join(cfg::goroot, "lib/hg/goreposum.py"),
                "golookup", "--", remote, ref
            ]
        },
        init: function(remote: string) -> [string] {
            return ["hg", "init", "."]
        },
        post_init: hg_add_remote,
        tags: function(remote: string) -> [string] {
            return ["hg", "tags", "-q"]
        },
        tags_needs_fetch: true,
        tag_re: re("(?m)^[^\\n]+$"),
        branches: function(remote: string) -> [string] {
            return ["hg", "branches", "-c", "-q"]
        },
        branches_needs_fetch: true,
        branch_re: re("(?m)^[^\\n]+$"),
        bad_local_rev_re: re("(?m)^(tip)$"),
        stat_local: function(rev: string, remote: string) -> [string] {
            return ["hg", "log", "-l1", fmt::sprintf("--rev=%s", rev), "--template", "{node} {date|hgdate} {tags}"]
        },
        parse_stat: hg_parse_stat,
        fetch: ["hg", "pull", "-f"],
        latest: "tip",
        descends_from: function(rev: string, tag: string) -> [string] {
            return ["hg", "log", "--rev=ancestors(" + rev + ") and " + tag]
        },
        recent_tags: function(rev: string) -> [string] {
            return ["hg", "log", "--rev=ancestors(" + rev + ") and tag()", "--template", "{tags}\n"]
        },
        read_file: function(rev: string, file: string, remote: string) -> [string] {
            return ["hg", "cat", fmt::sprintf("--rev=%s", rev), "--", file]
        },
        read_zip: function(rev: string, subdir: string, remote: string, target: string) -> [string] {
            let mutable pattern: [string] = []
            if subdir != "" {
                pattern = [fmt::sprintf("--include=%s", subdir + "/**")]
            }
            return str::string_list("hg", "archive", "-t", "zip", "--no-decode", fmt::sprintf("--rev=%s", rev), "--prefix=prefix/", pattern, "--", target)
        },
    },
    "svn": &VcsCmd {
        vcs: "svn",
        init: nil,
        tags: function(remote: string) -> [string] {
            return ["svn", "list", "--", strings::trim_suffix(remote, "/trunk") + "/tags"]
        },
        tag_re: re("(?m)^(.*?)/?$"),
        stat_local: function(rev: string, remote: string) -> [string] {
            let mutable suffix = "@" + rev
            if rev == "latest" {
                suffix = ""
            }
            return ["svn", "log", "-l1", "--xml", "--", remote + suffix]
        },
        parse_stat: svn_parse_stat,
        latest: "latest",
        read_file: function(rev: string, file: string, remote: string) -> [string] {
            return ["svn", "cat", "--", remote + "/" + file + "@" + rev]
        },
        do_read_zip: svn_read_zip,
    },
    "fossil": &VcsCmd {
        vcs: "fossil",
        init: function(remote: string) -> [string] {
            return ["fossil", "clone", "--", remote, ".fossil"]
        },
        fetch: ["fossil", "pull", "-R", ".fossil"],
        tags: function(remote: string) -> [string] {
            return ["fossil", "tag", "-R", ".fossil", "list"]
        },
        tag_re: re("XXXTODO"),
        stat_local: function(rev: string, remote: string) -> [string] {
            return ["fossil", "info", "-R", ".fossil", "--", rev]
        },
        parse_stat: fossil_parse_stat,
        latest: "trunk",
        read_file: function(rev: string, file: string, remote: string) -> [string] {
            return ["fossil", "cat", "-R", ".fossil", fmt::sprintf("-r=%s", rev), "--", file]
        },
        read_zip: function(rev: string, subdir: string, remote: string, target: string) -> [string] {
            let mutable extra: [string] = []
            if subdir != "" and not strings::contains_any(subdir, "*?[],") {
                extra = [fmt::sprintf("--include=%s", subdir)]
            }
            return str::string_list("fossil", "zip", "-R", ".fossil", "--name", "prefix", extra, "--", rev, target)
        },
    },
}

function (mutable r: &VcsRepo).load_tags(ctx: context::Context) {
    if r.cmd.tags_needs_fetch {
        r.fetch_once.do(function() {
            r.fetch(ctx)
        })
    }
    let (out, err) = run(ctx, r.dir, r.cmd.tags(r.remote))
    if err != nil {
        return
    }
    r.tags_field = ({string: boolean})::new()
    for tag in r.cmd.tag_re.find_all_string(out as string, -1) {
        if r.cmd.bad_local_rev_re != nil and r.cmd.bad_local_rev_re.match_string(tag) {
            continue
        }
        r.tags_field[tag] = true
    }
}

function (mutable r: &VcsRepo).load_branches(ctx: context::Context) {
    if r.cmd.branches == nil {
        return
    }
    if r.cmd.branches_needs_fetch {
        r.fetch_once.do(function() {
            r.fetch(ctx)
        })
    }
    let (out, err) = run(ctx, r.dir, r.cmd.branches(r.remote))
    if err != nil {
        return
    }
    r.branches = ({string: boolean})::new()
    for branch in r.cmd.branch_re.find_all_string(out as string, -1) {
        if r.cmd.bad_local_rev_re != nil and r.cmd.bad_local_rev_re.match_string(branch) {
            continue
        }
        r.branches[branch] = true
    }
}

function (mutable r: &VcsRepo).load_repo_sum(ctx: context::Context) {
    if r.cmd.repo_sum == nil {
        return
    }
    let mutable where = r.remote
    if r.fetched.load() {
        where = "."
    }
    let (out, err) = run(ctx, r.dir, r.cmd.repo_sum(where))
    if err != nil {
        return
    }
    r.repo_sum = strings::trim_space(out as string)
}

function (r: &VcsRepo).lookup_ref(ctx: context::Context, ref: string) -> (string, Error) {
    if r.cmd.lookup_ref == nil {
        return ("", fmt::errorf("no lookupRef"))
    }
    let (out, err) = run(ctx, r.dir, r.cmd.lookup_ref(r.remote, ref))
    if err != nil {
        return ("", err)
    }
    return (strings::trim_space(out as string), nil)
}

// VcsRepo.repo_sum_origin returns an Origin containing a RepoSum.
function (mutable r: &VcsRepo).repo_sum_origin(ctx: context::Context) -> &Origin {
    let mutable origin = &Origin { vcs: r.cmd.vcs, url: r.remote, repo_sum: r.repo_sum }
    r.repo_sum_once.do(function() {
        r.load_repo_sum(ctx)
    })
    origin.repo_sum = r.repo_sum
    return origin
}

export function (mutable r: &VcsRepo).check_reuse(ctx: context::Context, old: &Origin, subdir: string) -> Error {
    if old == nil {
        return fmt::errorf("missing origin")
    }
    if old.vcs != r.cmd.vcs or old.url != r.remote {
        return fmt::errorf("origin moved from %v %q to %v %q", old.vcs, old.url, r.cmd.vcs, r.remote)
    }
    if old.subdir != subdir {
        return fmt::errorf("origin moved from %v %q %q to %v %q %q", old.vcs, old.url, old.subdir, r.cmd.vcs, r.remote, subdir)
    }
    if old.ref == "" and old.repo_sum == "" and old.hash != "" {
        let (hash, err) = r.lookup_ref(ctx, old.hash)
        if err == nil and hash == old.hash {
            return nil
        }
        if err != nil {
            return fmt::errorf("looking up hash: %v", err)
        }
        return fmt::errorf("hash changed")
    }
    if old.ref != "" and old.repo_sum == "" {
        let (hash, err) = r.lookup_ref(ctx, old.ref)
        if err == nil and hash != "" and hash == old.hash {
            return nil
        }
    }
    r.repo_sum_once.do(function() {
        r.load_repo_sum(ctx)
    })
    if r.repo_sum != "" {
        if old.repo_sum == "" {
            return fmt::errorf("non-specific origin")
        }
        if old.repo_sum != r.repo_sum {
            return fmt::errorf("repo changed")
        }
        return nil
    }
    return fmt::errorf("vcs %s: CheckReuse: %w", r.cmd.vcs, errors::err_unsupported)
}

export function (mutable r: &VcsRepo).tags(ctx: context::Context, prefix: string) -> (&Tags, Error) {
    let (unlock, err) = r.mu.lock()
    if err != nil {
        return (nil, err)
    }
    defer unlock()
    r.tags_once.do(function() {
        r.load_tags(ctx)
    })
    let mutable tags = &Tags { origin: r.repo_sum_origin(ctx), list: [] }
    for tag in r.tags_field.keys() {
        if strings::has_prefix(tag, prefix) {
            tags.list = tags.list.appending(Tag { name: tag, hash: "" })
        }
    }
    sort::slice(tags.list, function(i: integer, j: integer) -> boolean {
        return tags.list[i].name < tags.list[j].name
    })
    return (tags, nil)
}

export function (mutable r: &VcsRepo).stat(ctx: context::Context, mutable rev: string) -> (&RevInfo, Error) {
    return r.stat_cache.do(rev, function() -> (&RevInfo, Error) {
        let (unlock, mutable err) = r.mu.lock()
        if err != nil {
            return (nil, err)
        }
        defer unlock()
        if rev == "latest" {
            rev = r.cmd.latest
        }
        r.branches_once.do(function() {
            r.load_branches(ctx)
        })
        if r.local {
            return r.stat_local(ctx, rev)
        }
        let rev_ok = (r.cmd.bad_local_rev_re == nil or not r.cmd.bad_local_rev_re.match_string(rev)) and not r.branches[rev]
        if rev_ok {
            {
                let (info, err) = r.stat_local(ctx, rev)
                if err == nil {
                    return (info, nil)
                }
            }
        }
        r.fetch_once.do(function() {
            r.fetch(ctx)
        })
        if r.fetch_err != nil {
            return (nil, r.fetch_err)
        }
        let mutable info: &RevInfo = nil
        (info, err) = r.stat_local(ctx, rev)
        if err != nil {
            return (info, err)
        }
        if not rev_ok {
            info.version = info.name
        }
        return (info, nil)
    })
}

function (mutable r: &VcsRepo).fetch(ctx: context::Context) {
    if r.cmd.fetch.length() > 0 {
        let (release, err) = base::acquire_net()
        if err != nil {
            r.fetch_err = err
            return
        }
        (_, r.fetch_err) = run(ctx, r.dir, r.cmd.fetch)
        release()
        r.fetched.store(true)
    }
}

function (mutable r: &VcsRepo).stat_local(ctx: context::Context, rev: string) -> (&RevInfo, Error) {
    let (out, mutable err) = run(ctx, r.dir, r.cmd.stat_local(rev, r.remote))
    if err != nil {
        let info = &RevInfo { origin: r.repo_sum_origin(ctx) }
        return (info, &UnknownRevisionError { rev: rev })
    }
    let mutable info: &RevInfo = nil
    (info, err) = r.cmd.parse_stat(rev, out as string)
    if err != nil {
        return (nil, err)
    }
    if info.origin == nil {
        info.origin = &Origin {}
    }
    info.origin.vcs = r.cmd.vcs
    info.origin.url = r.remote
    info.origin.ref = rev
    if strings::has_prefix(info.name, rev) and rev.length() >= 12 {
        info.origin.ref = ""
    }
    return (info, nil)
}

export function (mutable r: &VcsRepo).latest(ctx: context::Context) -> (&RevInfo, Error) {
    return r.stat(ctx, "latest")
}

export function (mutable r: &VcsRepo).read_file(ctx: context::Context, mutable rev: string, file: string, max_size: int64) -> ([byte], Error) {
    return r.read_file_cache.do(([string; 2]) { rev, file }, function() -> ([byte], Error) {
        if rev == "latest" {
            rev = r.cmd.latest
        }
        let (_, mutable err) = r.stat(ctx, rev)
        if err != nil {
            return (nil, err)
        }
        let mutable unlock: () -> unit = nil
        (unlock, err) = r.mu.lock()
        if err != nil {
            return (nil, err)
        }
        defer unlock()
        let mutable out: [byte] = nil
        (out, err) = run(ctx, r.dir, r.cmd.read_file(rev, file, r.remote))
        if err != nil {
            return (nil, fs::err_not_exist)
        }
        return (out, nil)
    })
}

export function (mutable r: &VcsRepo).recent_tag(ctx: context::Context, rev: string, prefix: string, allowed: (string) -> boolean) -> (string, Error) {
    let mutable err: Error = nil
    let mutable unlock: () -> unit = nil
    (unlock, err) = r.mu.lock()
    if err != nil {
        return ("", err)
    }
    if r.cmd.recent_tags == nil {
        unlock()
        return ("", vcs_errorf("vcs %s: RecentTag: %w", r.cmd.vcs, errors::err_unsupported))
    }
    let mutable out: [byte] = nil
    (out, err) = run(ctx, r.dir, r.cmd.recent_tags(rev))
    unlock()
    if err != nil {
        return ("", err)
    }
    let mutable highest = ""
    for tag in strings::fields(out as string) {
        if not strings::has_prefix(tag, prefix) or not allowed(tag) {
            continue
        }
        let semtag = tag[prefix.length()..]
        if semver::compare(semtag, highest) > 0 {
            highest = semtag
        }
    }
    if highest != "" {
        return (prefix + highest, nil)
    }
    return ("", nil)
}

export function (mutable r: &VcsRepo).descends_from(ctx: context::Context, rev: string, tag: string) -> (boolean, Error) {
    let (unlock, mutable err) = r.mu.lock()
    if err != nil {
        return (false, err)
    }
    defer unlock()
    if r.cmd.descends_from == nil {
        return (false, vcs_errorf("vcs %s: DescendsFrom: %w", r.cmd.vcs, errors::err_unsupported))
    }
    let mutable out: [byte] = nil
    (out, err) = run(ctx, r.dir, r.cmd.descends_from(rev, tag))
    if err != nil {
        return (false, err)
    }
    return (strings::trim_space(out as string) != "", nil)
}

export function (mutable r: &VcsRepo).read_zip(ctx: context::Context, mutable rev: string, subdir: string, max_size: int64) -> (io::ReadCloser, Error) {
    let mutable err: Error = nil
    if r.cmd.read_zip == nil and r.cmd.do_read_zip == nil {
        return (nil, vcs_errorf("vcs %s: ReadZip: %w", r.cmd.vcs, errors::err_unsupported))
    }
    if rev == "latest" {
        rev = r.cmd.latest
    }
    (_, err) = r.stat(ctx, rev)
    if err != nil {
        return (nil, err)
    }
    let mutable unlock: () -> unit = nil
    (unlock, err) = r.mu.lock()
    if err != nil {
        return (nil, err)
    }
    defer unlock()
    let mutable f: &os::File = nil
    (f, err) = os::create_temp("", "go-readzip-*.zip")
    if err != nil {
        return (nil, err)
    }
    if r.cmd.do_read_zip != nil {
        let lw = &LimitedWriter { w: f, n: max_size, err_limit_reached: errors::new("ReadZip: encoded file exceeds allowed size") }
        err = r.cmd.do_read_zip(ctx, lw, r.dir, rev, subdir, r.remote)
        if err == nil {
            (_, err) = f.seek(0, io::SEEK_START)
        }
    } else if r.cmd.vcs == "fossil" {
        let mutable args = r.cmd.read_zip(rev, subdir, r.remote, filepath::base(f.name()))
        for i in 0..<args.length() {
            if args[i] == ".fossil" {
                args[i] = filepath::join(r.dir, ".fossil")
            }
        }
        (_, err) = run(ctx, filepath::dir(f.name()), args)
    } else {
        (_, err) = run(ctx, r.dir, r.cmd.read_zip(rev, subdir, r.remote, f.name()))
    }
    if err != nil {
        f.close()
        os::remove(f.name())
        return (nil, err)
    }
    return (&DeleteCloser { file: f }, nil)
}

// DeleteCloser is a file that gets deleted on Close.
struct DeleteCloser {
    export file: &os::File,
}

export function (self_recv: DeleteCloser).chdir() -> Error {
    return self_recv.file.chdir()
}

export function (self_recv: DeleteCloser).chmod(mode: os::FileMode) -> Error {
    return self_recv.file.chmod(mode)
}

export function (self_recv: DeleteCloser).chown(uid: integer, gid: integer) -> Error {
    return self_recv.file.chown(uid, gid)
}

export function (self_recv: DeleteCloser).fd() -> uintptr {
    return self_recv.file.fd()
}

export function (self_recv: DeleteCloser).name() -> string {
    return self_recv.file.name()
}

export function (self_recv: DeleteCloser).read(b: [byte]) -> (integer, Error) {
    return self_recv.file.read(b)
}

export function (self_recv: DeleteCloser).read_at(b: [byte], off: int64) -> (integer, Error) {
    return self_recv.file.read_at(b, off)
}

export function (self_recv: DeleteCloser).read_dir(n: integer) -> ([os::DirEntry], Error) {
    return self_recv.file.read_dir(n)
}

export function (self_recv: DeleteCloser).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.file.read_from(r)
}

export function (self_recv: DeleteCloser).readdir(n: integer) -> ([os::FileInfo], Error) {
    return self_recv.file.readdir(n)
}

export function (self_recv: DeleteCloser).readdirnames(n: integer) -> ([string], Error) {
    return self_recv.file.readdirnames(n)
}

export function (self_recv: DeleteCloser).seek(offset: int64, whence: integer) -> (int64, Error) {
    return self_recv.file.seek(offset, whence)
}

export function (self_recv: DeleteCloser).set_deadline(t: time::Time) -> Error {
    return self_recv.file.set_deadline(t)
}

export function (self_recv: DeleteCloser).set_read_deadline(t: time::Time) -> Error {
    return self_recv.file.set_read_deadline(t)
}

export function (self_recv: DeleteCloser).set_write_deadline(t: time::Time) -> Error {
    return self_recv.file.set_write_deadline(t)
}

export function (self_recv: DeleteCloser).stat() -> (os::FileInfo, Error) {
    return self_recv.file.stat()
}

export function (self_recv: DeleteCloser).sync() -> Error {
    return self_recv.file.sync()
}

export function (self_recv: DeleteCloser).syscall_conn() -> (syscall::RawConn, Error) {
    return self_recv.file.syscall_conn()
}

export function (self_recv: DeleteCloser).truncate(size: int64) -> Error {
    return self_recv.file.truncate(size)
}

export function (self_recv: DeleteCloser).write(b: [byte]) -> (integer, Error) {
    return self_recv.file.write(b)
}

export function (self_recv: DeleteCloser).write_at(b: [byte], off: int64) -> (integer, Error) {
    return self_recv.file.write_at(b, off)
}

export function (self_recv: DeleteCloser).write_string(s: string) -> (integer, Error) {
    return self_recv.file.write_string(s)
}

export function (self_recv: DeleteCloser).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.file.write_to(w)
}

export function (mutable d: &DeleteCloser).close() -> Error {
    defer os::remove(d.file.name())
    return d.file.close()
}

function hg_add_remote(ctx: context::Context, r: &VcsRepo) -> Error {
    return os::write_file(filepath::join(r.dir, ".hg/hgrc"), fmt::sprintf("[paths]\ndefault = %s\n", r.remote) as [byte], 0o666)
}

function hg_parse_stat(rev: string, out: string) -> (&RevInfo, Error) {
    let f = strings::fields(out)
    if f.length() < 3 {
        return (nil, vcs_errorf("unexpected response from hg log: %q", out))
    }
    let hash = f[0]
    let mutable version = rev
    if strings::has_prefix(hash, version) {
        version = hash
    }
    let (t, err) = strconv::parse_int(f[1], 10, 64)
    if err != nil {
        return (nil, vcs_errorf("invalid time from hg log: %q", out))
    }
    let mutable tags: [string] = nil
    for tag in f[3..] {
        if tag != "tip" {
            tags = tags.appending(tag)
        }
    }
    sort::strings(tags)
    let info = &RevInfo {
        origin: &Origin { hash: hash },
        name: hash,
        short: shorten_sha1(hash),
        time: time::unix(t, 0).utc(),
        version: version,
        tags: tags,
    }
    return (info, nil)
}

function fossil_parse_stat(rev: string, out: string) -> (&RevInfo, Error) {
    for line in strings::split_seq(out, "\n") {
        if strings::has_prefix(line, "uuid:") or strings::has_prefix(line, "hash:") {
            let f = strings::fields(line)
            if f.length() != 5 or f[1].length() != 40 or f[4] != "UTC" {
                return (nil, vcs_errorf("unexpected response from fossil info: %q", line))
            }
            let (t, err) = time::parse(time::DATE_TIME, f[2] + " " + f[3])
            if err != nil {
                return (nil, vcs_errorf("unexpected response from fossil info: %q", line))
            }
            let hash = f[1]
            let mutable version = rev
            if strings::has_prefix(hash, version) {
                version = hash
            }
            let info = &RevInfo { origin: &Origin { hash: hash }, name: hash, short: shorten_sha1(hash), time: t, version: version }
            return (info, nil)
        }
    }
    return (nil, vcs_errorf("unexpected response from fossil info: %q", out))
}

struct LimitedWriter {
    export w: io::Writer,
    export n: int64,
    export err_limit_reached: Error,
}

export function (mutable l: &LimitedWriter).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if l.n > 0 {
        let mutable max = p.length()
        if l.n < max as int64 {
            max = l.n as integer
        }
        (n, err) = l.w.write(p[..<max])
        l.n -= n as int64
        if err != nil or n >= p.length() {
            return (n, err)
        }
    }
    return (n, l.err_limit_reached)
}
