// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modfetch/codehost/git.go
module codehost

import bytes
import context
import crypto.sha256
import encoding.base64
import errors
import fmt
import io
import io.fs
import net.url
import os
import os.exec
import path.filepath
import regexp
import runtime
import slices
import sort
import strconv
import strings
import sync
import time
import cmd.go.internal.base
import cmd.go.internal.lockedfile
import cmd.go.internal.web
import cmd.internal.par
import "golang.org/x/mod/semver"

// A notExistError wraps another error to retain its original text
// but makes it opaquely equivalent to fs.ErrNotExist.
struct NotExistError {
    err: Error,
}

export function (e: NotExistError).error() -> string {
    return e.err.error()
}

export function (NotExistError).is(err: Error) -> boolean {
    return err == fs::err_not_exist
}

const GIT_WORK_DIR_TYPE = "git3"

function new_git_repo(ctx: context::Context, remote: string, local: boolean) -> (Repo, Error) {
    let mutable r = &GitRepo { remote: remote, local: local }
    if local {
        if strings::contains(remote, "://") {
            return (nil, fmt::errorf("git remote (%s) lookup disabled", remote))
        }
        let (info, err) = os::stat(remote)
        if err != nil {
            return (nil, err)
        }
        if not info.is_dir() {
            return (nil, fmt::errorf("%s exists but is not a directory", remote))
        }
        r.dir = remote
        r.mu.path = r.dir + ".lock"
        r.sha256_hashes = r.check_config_sha256(ctx)
        return (r, nil)
    }
    if not strings::contains(remote, "://") {
        if strings::contains(remote, ":") {
            return (nil, fmt::errorf("git remote (%s) must not be local directory (use URL syntax not host:path syntax)", remote))
        }
        return (nil, fmt::errorf("git remote (%s) must not be local directory", remote))
    }
    let mutable err: Error = nil
    (r.dir, r.mu.path, err) = work_dir(ctx, GIT_WORK_DIR_TYPE, r.remote)
    if err != nil {
        return (nil, err)
    }
    let mutable unlock: () -> unit = nil
    (unlock, err) = r.mu.lock()
    if err != nil {
        return (nil, err)
    }
    defer unlock()
    {
        let (_, err) = os::stat(filepath::join(r.dir, "objects"))
        if err != nil {
            let mutable repo_sha256_hash = false
            {
                let (refs, lr_err) = r.load_refs(ctx)
                if lr_err == nil {
                    for ref_hash in refs.values() {
                        repo_sha256_hash = ref_hash.length() == 256 / 4
                        break
                    }
                }
            }
            let (git_supports_sha256_1, git_vers_err) = git_supports_sha256()
            if git_vers_err != nil {
                return (nil, fmt::errorf("unable to resolve git version: %w", git_vers_err))
            }
            let mutable obj_format_flag: [string] = []
            if repo_sha256_hash {
                obj_format_flag = ["--object-format=sha256"]
            } else if git_supports_sha256_1 {
                obj_format_flag = ["--object-format=sha1"]
            }
            {
                let (_, err) = run(ctx, r.dir, "git", "init", "--bare", obj_format_flag)
                if err != nil {
                    os::remove_all(r.dir)
                    return (nil, err)
                }
            }
            {
                let (_, err) = r.run_git(ctx, "git", "remote", "add", "origin", "--", r.remote)
                if err != nil {
                    os::remove_all(r.dir)
                    return (nil, err)
                }
            }
            if runtime::GOOS == "windows" {
                {
                    let (_, err) = r.run_git(ctx, "git", "config", "core.longpaths", "true")
                    if err != nil {
                        os::remove_all(r.dir)
                        return (nil, err)
                    }
                }
            }
        }
    }
    r.sha256_hashes = r.check_config_sha256(ctx)
    r.remote_url = r.remote
    r.remote = "origin"
    return (r, nil)
}

struct GitRepo {
    ctx: context::Context,
    remote: string,
    remote_url: string,
    local: boolean,
    dir: string,
    sha256_hashes: boolean,
    mu: lockedfile::Mutex,
    fetch_level: integer,
    stat_cache: par::ErrCache<string, &RevInfo>,
    refs_once: sync::Once,
    refs: {string: string},
    refs_err: Error,
    local_tags_once: sync::Once,
    local_tags: sync::Map,
}

// How much have we fetched into the git repo (in this process)?
const FETCH_NONE = 0

const FETCH_SOME = 1

const FETCH_ALL = 2

// GitRepo.load_local_tags loads tag references from the local git cache
// into the map r.localTags.
function (mutable r: &GitRepo).load_local_tags(ctx: context::Context) {
    let (out, err) = r.run_git(ctx, "git", "tag", "-l")
    if err != nil {
        return
    }
    for line in strings::split_seq(out as string, "\n") {
        if line != "" {
            r.local_tags.store(line, true)
        }
    }
}

export function (mutable r: &GitRepo).check_reuse(ctx: context::Context, old: &Origin, subdir: string) -> Error {
    if old == nil {
        return fmt::errorf("missing origin")
    }
    if old.vcs != "git" or old.url != r.remote_url {
        return fmt::errorf("origin moved from %v %q to %v %q", old.vcs, old.url, "git", r.remote_url)
    }
    if old.subdir != subdir {
        return fmt::errorf("origin moved from %v %q %q to %v %q %q", old.vcs, old.url, old.subdir, "git", r.remote_url, subdir)
    }
    if old.hash == "" and old.tag_sum == "" and old.repo_sum == "" {
        return fmt::errorf("non-specific origin")
    }
    r.load_refs(ctx)
    if r.refs_err != nil {
        return r.refs_err
    }
    if old.ref != "" {
        let (hash, ok) = r.refs[old.ref]
        if not ok {
            return fmt::errorf("ref %q deleted", old.ref)
        }
        if hash != old.hash {
            return fmt::errorf("ref %q moved from %s to %s", old.ref, old.hash, hash)
        }
    }
    if old.tag_sum != "" {
        let (tags, err) = r.tags(ctx, old.tag_prefix)
        if err != nil {
            return err
        }
        if tags.origin.tag_sum != old.tag_sum {
            return fmt::errorf("tags changed")
        }
    }
    if old.repo_sum != "" {
        if r.repo_sum(r.refs) != old.repo_sum {
            return fmt::errorf("refs changed")
        }
    }
    return nil
}

// GitRepo.load_refs loads heads and tags references from the remote into the map r.refs.
// The result is cached in memory.
function (mutable r: &GitRepo).load_refs(ctx: context::Context) -> ({string: string}, Error) {
    if r.local {
        return (nil, nil)
    }
    r.refs_once.do(function() {
        let (release, err) = base::acquire_net()
        if err != nil {
            r.refs_err = err
            return
        }
        let (out, mutable git_err) = r.run_git(ctx, "git", "ls-remote", "-q", "--end-of-options", r.remote)
        release()
        if git_err != nil {
            {
                let (mutable rerr, ok) = try_as<&RunError>(git_err)
                if ok {
                    if bytes::contains(rerr.stderr, "fatal: could not read Username" as [byte]) {
                        rerr.help_text = "Confirm the import path was entered correctly.\nIf this is a private repository, see https://go.dev/doc/faq#git_https for additional information."
                    }
                }
            }
            {
                let (u, err) = url::parse(r.remote_url)
                if err == nil and (u.scheme == "http" or u.scheme == "https") {
                    {
                        let (_, err) = web::get_bytes(u)
                        if errors::is(err, fs::err_not_exist) {
                            git_err = NotExistError { err: git_err }
                        }
                    }
                }
            }
            r.refs_err = git_err
            return
        }
        let mutable refs = ({string: string})::new()
        for line in strings::split_seq(out as string, "\n") {
            let f = strings::fields(line)
            if f.length() != 2 {
                continue
            }
            if f[1] == "HEAD" or strings::has_prefix(f[1], "refs/heads/") or strings::has_prefix(f[1], "refs/tags/") {
                refs[f[1]] = f[0]
            }
        }
        for (ref, hash) in refs {
            {
                let (k, found) = strings::cut_suffix(ref, "^{}")
                if found {
                    refs[k] = hash
                    refs.remove(ref)
                }
            }
        }
        r.refs = refs
    })
    return (r.refs, r.refs_err)
}

export function (mutable r: &GitRepo).tags(ctx: context::Context, prefix: string) -> (&Tags, Error) {
    let (refs, err) = r.load_refs(ctx)
    if err != nil {
        return (nil, err)
    }
    let mutable tags = &Tags { origin: &Origin { vcs: "git", url: r.remote_url, tag_prefix: prefix }, list: [] }
    for (ref, hash) in refs {
        if not strings::has_prefix(ref, "refs/tags/") {
            continue
        }
        let tag = ref["refs/tags/".length()..]
        if not strings::has_prefix(tag, prefix) {
            continue
        }
        tags.list = tags.list.appending(Tag { name: tag, hash: hash })
    }
    sort::slice(tags.list, function(i: integer, j: integer) -> boolean {
        return tags.list[i].name < tags.list[j].name
    })
    let dir = prefix[..<strings::last_index(prefix, "/") + 1]
    let h = sha256::new()
    for tag in tags.list {
        if is_origin_tag(strings::trim_prefix(tag.name, dir)) {
            fmt::fprintf(h, "%q %s\n", tag.name, tag.hash)
        }
    }
    tags.origin.tag_sum = "t1:" + base64::std_encoding.encode_to_string(h.sum(nil))
    return (tags, nil)
}

// GitRepo.repo_sum returns a checksum of the entire repo state,
// which can be checked (as Origin.RepoSum) to cache
// the absence of a specific module version.
// The caller must supply refs, the result of a successful r.loadRefs.
function (r: &GitRepo).repo_sum(refs: {string: string}) -> string {
    let mutable list = ([string])::with_capacity(refs.length())
    for ref in refs.keys() {
        list = list.appending(ref)
    }
    sort::strings(list)
    let h = sha256::new()
    for ref in list {
        fmt::fprintf(h, "%q %s\n", ref, refs[ref])
    }
    return "r1:" + base64::std_encoding.encode_to_string(h.sum(nil))
}

// GitRepo.unknown_revision_info returns a RevInfo containing an Origin containing a RepoSum of refs,
// for use when returning an UnknownRevisionError.
function (mutable r: &GitRepo).unknown_revision_info(refs: {string: string}) -> &RevInfo {
    return &RevInfo { origin: &Origin { vcs: "git", url: r.remote_url, repo_sum: r.repo_sum(refs) } }
}

export function (mutable r: &GitRepo).latest(ctx: context::Context) -> (&RevInfo, Error) {
    let (refs, mutable err) = r.load_refs(ctx)
    if err != nil {
        return (nil, err)
    }
    if refs["HEAD"] == "" {
        return (nil, err_no_commits)
    }
    let mutable stat_info: &RevInfo = nil
    (stat_info, err) = r.stat(ctx, refs["HEAD"])
    if err != nil {
        return (nil, err)
    }
    let mutable info = &RevInfo {}
    *info = *stat_info
    info.origin = &Origin {}
    if stat_info.origin != nil {
        *info.origin = *stat_info.origin
    }
    info.origin.ref = "HEAD"
    info.origin.hash = refs["HEAD"]
    return (info, nil)
}

function (mutable r: &GitRepo).check_config_sha256(ctx: context::Context) -> boolean {
    {
        let (hash_type, sha256_cfg_err) = r.run_git(ctx, "git", "config", "extensions.objectformat")
        if sha256_cfg_err == nil {
            return strings::trim_space(hash_type as string) == "sha256"
        }
    }
    return false
}

function (r: &GitRepo).hex_hash_len() -> integer {
    if not r.sha256_hashes {
        return 160 / 4
    }
    return 256 / 4
}

// GitRepo.shorten_object_hash shortens a SHA1 or SHA256 hash (40 or 64 hex digits) to
// the canonical length used in pseudo-versions (12 hex digits).
function (r: &GitRepo).shorten_object_hash(rev: string) -> string {
    if not r.sha256_hashes {
        return shorten_sha1(rev)
    }
    if all_hex(rev) and rev.length() == 256 / 4 {
        return rev[..<12]
    }
    return rev
}

// MIN_HASH_DIGITS is the minimum number of digits to require
// before accepting a hex digit sequence as potentially identifying
// a specific commit in a git repo. (Of course, users can always
// specify more digits, and many will paste in all 40 digits,
// but many of git's commands default to printing short hashes
// as 7 digits.)
const MIN_HASH_DIGITS = 7

// GitRepo.stat_inner stats the given rev in the local repository,
// or else it fetches more info from the remote repository and tries again.
function (mutable r: &GitRepo).stat_inner(ctx: context::Context, mutable rev: string) -> (&RevInfo, Error) {
    let mutable info: &RevInfo = nil
    let mutable err: Error = nil
    let mutable did_stat_local = false
    if rev.length() >= MIN_HASH_DIGITS and rev.length() <= r.hex_hash_len() and all_hex(rev) {
        {
            let (info, err) = r.stat_local(ctx, rev, rev)
            if err == nil {
                return (info, nil)
            }
        }
        did_stat_local = true
    }
    r.local_tags_once.do(function() {
        r.load_local_tags(ctx)
    })
    {
        let (_, ok) = r.local_tags.load(rev)
        if ok {
            return r.stat_local(ctx, rev, "refs/tags/" + rev)
        }
    }
    let mutable refs: {string: string} = nil
    (refs, err) = r.load_refs(ctx)
    if err != nil {
        return (nil, err)
    }
    let mutable ref: string = ""
    let mutable hash: string = ""
    if refs["refs/tags/" + rev] != "" {
        ref = "refs/tags/" + rev
        hash = refs[ref]
    } else if refs["refs/heads/" + rev] != "" {
        ref = "refs/heads/" + rev
        hash = refs[ref]
        rev = hash
    } else if rev == "HEAD" and refs["HEAD"] != "" {
        ref = "HEAD"
        hash = refs[ref]
        rev = hash
    } else if rev.length() >= MIN_HASH_DIGITS and rev.length() <= r.hex_hash_len() and all_hex(rev) {
        let prefix = rev
        for (k, h) in refs {
            if strings::has_prefix(h, prefix) {
                if hash != "" and hash != h {
                    return (nil, fmt::errorf("ambiguous revision %s", rev))
                }
                if ref == "" or ref > k {
                    ref = k
                }
                rev = h
                hash = h
            }
        }
        if hash == "" and rev.length() == r.hex_hash_len() {
            hash = rev
        }
    } else {
        return (r.unknown_revision_info(refs), &UnknownRevisionError { rev: rev })
    }
    defer function() {
        if info != nil {
            info.origin.hash = info.name
            if ref != info.origin.hash {
                info.origin.ref = ref
            }
        }
    }()
    let mutable unlock: () -> unit = nil
    (unlock, err) = r.mu.lock()
    if err != nil {
        return (nil, err)
    }
    defer unlock()
    if not did_stat_local {
        {
            let (info, err) = r.stat_local(ctx, rev, hash)
            if err == nil {
                let (tag, from_tag) = strings::cut_prefix(ref, "refs/tags/")
                if from_tag and not slices::contains(info.tags, tag) {
                    let (_, err) = r.run_git(ctx, "git", "tag", "--end-of-options", tag, hash)
                    if err != nil {
                        return (nil, err)
                    }
                    r.local_tags.store(tag, true)
                    return r.stat_local(ctx, rev, ref)
                }
                return (info, err)
            }
        }
    }
    if r.local {
        return (nil, fmt::errorf("revision does not exist locally: %s", rev))
    }
    if r.fetch_level <= FETCH_SOME and ref != "" and hash != "" {
        r.fetch_level = FETCH_SOME
        let mutable refspec: string = ""
        if ref == "HEAD" {
            ref = hash
            refspec = hash + ":refs/dummy"
        } else {
            refspec = ref + ":" + ref
        }
        let (release, mutable err) = base::acquire_net()
        if err != nil {
            return (nil, err)
        }
        (_, err) = r.run_git(ctx, "git", "-c", "protocol.version=2", "fetch", "-f", "--depth=1", "--end-of-options", r.remote, refspec)
        release()
        if err == nil {
            return r.stat_local(ctx, rev, ref)
        }
    }
    {
        let err = r.fetch_refs_locked(ctx)
        if err != nil {
            return (nil, err)
        }
    }
    return r.stat_local(ctx, rev, rev)
}

// GitRepo.fetch_refs_locked fetches all heads and tags from the origin, along with the
// ancestors of those commits.
// We only fetch heads and tags, not arbitrary other commits: we don't want to
// pull in off-branch commits (such as rejected GitHub pull requests) that the
// server may be willing to provide. (See the comments within the stat method
// for more detail.)
// fetchRefsLocked requires that r.mu remain locked for the duration of the call.
function (mutable r: &GitRepo).fetch_refs_locked(ctx: context::Context) -> Error {
    if r.local {
        panic("go: fetchRefsLocked called in local only mode.")
    }
    if r.fetch_level < FETCH_ALL {
        let (release, err) = base::acquire_net()
        if err != nil {
            return err
        }
        defer release()
        {
            let (_, err) = r.run_git(ctx, "git", "fetch", "-f", "--end-of-options", r.remote, "refs/heads/*:refs/heads/*", "refs/tags/*:refs/tags/*")
            if err != nil {
                return err
            }
        }
        {
            let (_, err) = os::stat(filepath::join(r.dir, "shallow"))
            if err == nil {
                {
                    let (_, err) = r.run_git(ctx, "git", "fetch", "--unshallow", "-f", "--end-of-options", r.remote)
                    if err != nil {
                        return err
                    }
                }
            }
        }
        r.fetch_level = FETCH_ALL
    }
    return nil
}

// GitRepo.stat_local returns a new RevInfo describing rev in the local git repository.
// It uses version as info.Version.
function (mutable r: &GitRepo).stat_local(ctx: context::Context, mutable version: string, rev: string) -> (&RevInfo, Error) {
    let (out, mutable err) = r.run_git(ctx, "git", "-c", "log.showsignature=false", "log", "--no-decorate", "-n1", "--format=format:%H %ct %D", "--end-of-options", rev, "--")
    if err != nil {
        let mutable info: &RevInfo = nil
        {
            let (refs, err) = r.load_refs(ctx)
            if err == nil {
                info = r.unknown_revision_info(refs)
            }
        }
        return (info, &UnknownRevisionError { rev: rev })
    }
    let f = strings::fields(out as string)
    if f.length() < 2 {
        return (nil, fmt::errorf("unexpected response from git log: %q", out))
    }
    let hash = f[0]
    if strings::has_prefix(hash, version) {
        version = hash
    }
    let mutable t: int64 = 0
    (t, err) = strconv::parse_int(f[1], 10, 64)
    if err != nil {
        return (nil, fmt::errorf("invalid time from git log: %q", out))
    }
    let mutable info = &RevInfo {
        origin: &Origin { vcs: "git", url: r.remote_url, hash: hash },
        name: hash,
        short: r.shorten_object_hash(hash),
        time: time::unix(t, 0).utc(),
        version: hash,
    }
    if not strings::has_prefix(hash, rev) {
        info.origin.ref = rev
    }
    {
        let mutable i = 2
        while i < f.length() {
            if f[i] == "tag:" {
                i += 1
                if i < f.length() {
                    info.tags = info.tags.appending(strings::trim_suffix(f[i], ","))
                }
            }
            i += 1
        }
    }
    {
        let (refs, err) = r.load_refs(ctx)
        if err == nil {
            for (ref, h) in refs {
                if h == hash {
                    {
                        let (tag, found) = strings::cut_prefix(ref, "refs/tags/")
                        if found {
                            info.tags = info.tags.appending(tag)
                        }
                    }
                }
            }
        }
    }
    slices::sort(info.tags)
    info.tags = slices::compact(info.tags)
    for tag in info.tags {
        if version == tag {
            info.version = version
        }
    }
    return (info, nil)
}

export function (mutable r: &GitRepo).stat(ctx: context::Context, rev: string) -> (&RevInfo, Error) {
    if rev == "latest" {
        return r.latest(ctx)
    }
    return r.stat_cache.do(rev, function() -> (&RevInfo, Error) {
        return r.stat_inner(ctx, rev)
    })
}

export function (mutable r: &GitRepo).read_file(ctx: context::Context, rev: string, file: string, max_size: int64) -> ([byte], Error) {
    let (info, mutable err) = r.stat(ctx, rev)
    if err != nil {
        return (nil, err)
    }
    let mutable out: [byte] = nil
    (out, err) = r.run_git(ctx, "git", "cat-file", "--end-of-options", "blob", info.name + ":" + file)
    if err != nil {
        return (nil, fs::err_not_exist)
    }
    return (out, nil)
}

export function (mutable r: &GitRepo).recent_tag(ctx: context::Context, mutable rev: string, prefix: string, allowed: (string) -> boolean) -> (string, Error) {
    let mutable tag: string = ""
    let mutable err: Error = nil
    let mutable info: &RevInfo = nil
    (info, err) = r.stat(ctx, rev)
    if err != nil {
        return ("", err)
    }
    rev = info.name
    let describe = function() -> boolean {
        let mutable out: [byte] = nil
        (out, err) = r.run_git(ctx, "git", "for-each-ref", "--format=%(refname)", "--merged=" + rev)
        if err != nil {
            return true
        }
        let mutable highest: string = ""
        for line in strings::split_seq(out as string, "\n") {
            line = strings::trim_space(line)
            if not strings::has_prefix(line, "refs/tags/") {
                continue
            }
            line = line["refs/tags/".length()..]
            if not strings::has_prefix(line, prefix) {
                continue
            }
            if not allowed(line) {
                continue
            }
            let semtag = line[prefix.length()..]
            if semver::compare(semtag, highest) > 0 {
                highest = semtag
            }
        }
        if highest != "" {
            tag = prefix + highest
        }
        return tag != "" and not all_hex(tag)
    }
    if describe() {
        return (tag, err)
    }
    let mutable tags: &Tags = nil
    (tags, err) = r.tags(ctx, prefix + "v")
    if err != nil {
        return ("", err)
    }
    if tags.list.length() == 0 {
        return ("", nil)
    }
    if r.local {
        return ("", fmt::errorf("revision does not exist locally: %s", rev))
    }
    let mutable unlock: () -> unit = nil
    (unlock, err) = r.mu.lock()
    if err != nil {
        return ("", err)
    }
    {
        let err = r.fetch_refs_locked(ctx)
        if err != nil {
            unlock()
            return ("", err)
        }
    }
    unlock()
    describe()
    return (tag, err)
}

export function (mutable r: &GitRepo).descends_from(ctx: context::Context, rev: string, tag: string) -> (boolean, Error) {
    let (_, mutable err) = r.run_git(ctx, "git", "merge-base", "--is-ancestor", "--", tag, rev)
    if err == nil {
        return (true, nil)
    }
    let mutable tags: &Tags = nil
    (tags, err) = r.tags(ctx, tag)
    if err != nil {
        return (false, err)
    }
    if tags.list.length() == 0 {
        return (false, nil)
    }
    {
        (_, err) = r.stat_inner(ctx, rev)
        if err != nil {
            return (false, err)
        }
    }
    if r.local {
        return (false, fmt::errorf("revision does not exist locally: %s", rev))
    }
    let mutable unlock: () -> unit = nil
    (unlock, err) = r.mu.lock()
    if err != nil {
        return (false, err)
    }
    defer unlock()
    if r.fetch_level < FETCH_ALL {
        {
            let err = r.fetch_refs_locked(ctx)
            if err != nil {
                return (false, err)
            }
        }
    }
    (_, err) = r.run_git(ctx, "git", "merge-base", "--is-ancestor", "--", tag, rev)
    if err == nil {
        return (true, nil)
    }
    {
        let (mutable ee, ok) = try_as<&exec::ExitError>((assert_as<&RunError>(err)).err)
        if ok and ee.process_state.exit_code() == 1 {
            return (false, nil)
        }
    }
    return (false, err)
}

export function (mutable r: &GitRepo).read_zip(ctx: context::Context, rev: string, subdir: string, max_size: int64) -> (io::ReadCloser, Error) {
    let mutable err: Error = nil
    let mutable args: [string] = []
    if subdir != "" {
        args = args.appending(subdir)
    }
    let mutable info: &RevInfo = nil
    (info, err) = r.stat(ctx, rev)
    if err != nil {
        return (nil, err)
    }
    let mutable unlock: () -> unit = nil
    (unlock, err) = r.mu.lock()
    if err != nil {
        return (nil, err)
    }
    defer unlock()
    {
        let err = ensure_git_attributes(r.dir)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable archive: [byte] = nil
    (archive, err) = r.run_git(ctx, "git", "-c", "core.autocrlf=input", "-c", "core.eol=lf", "archive", "--format=zip", "--prefix=prefix/", "--end-of-options", info.name, args)
    if err != nil {
        if bytes::contains((assert_as<&RunError>(err)).stderr, "did not match any files" as [byte]) {
            return (nil, fs::err_not_exist)
        }
        return (nil, err)
    }
    return (io::nop_closer(bytes::new_reader(archive)), nil)
}

// ensure_git_attributes makes sure export-subst and export-ignore features are
// disabled for this repo. This is intended to be run prior to running git
// archive so that zip files are generated that produce consistent ziphashes
// for a given revision, independent of variables such as git version and the
// size of the repo.
// See: https://github.com/golang/go/issues/27153
function ensure_git_attributes(repo_dir: string) -> Error {
    let mutable err: Error = nil
    const ATTR = "\n* -export-subst -export-ignore\n"
    let d = repo_dir + "/info"
    let p = d + "/attributes"
    {
        let err = os::mkdir_all(d, 0o755)
        if err != nil {
            return err
        }
    }
    let mutable f: &os::File = nil
    (f, err) = os::open_file(p, os::O_CREATE | os::O_APPEND | os::O_RDWR, 0o666)
    if err != nil {
        return err
    }
    defer function() {
        let close_err = f.close()
        if close_err != nil {
            err = close_err
        }
    }()
    let mutable b: [byte] = nil
    (b, err) = io::read_all(f)
    if err != nil {
        return err
    }
    if not bytes::has_suffix(b, ATTR as [byte]) {
        let (_, err) = f.write_string(ATTR)
        return err
    }
    return nil
}

function (r: &GitRepo).run_git(ctx: context::Context, cmdline: [any]...) -> ([byte], Error) {
    let mutable args = RunArgs { cmdline: cmdline, dir: r.dir, local: r.local }
    if not r.local {
        args.env = ["GIT_DIR=" + r.dir]
    }
    return run_with_args(ctx, args)
}

// Capture the major, minor and (optionally) patch version, but ignore anything later
let mutable git_vers_line_extract = regexp::must_compile("git version\\s+(\\d+\\.\\d+(?:\\.\\d+)?)")

function git_version() -> (string, Error) {
    let (git_out, run_err) = exec::command("git", "version").combined_output()
    if run_err != nil {
        return ("v0", fmt::errorf("failed to execute git version: %w", run_err))
    }
    return extract_git_version(git_out)
}

function extract_git_version(git_out: [byte]) -> (string, Error) {
    let matches = git_vers_line_extract.find_submatch(git_out)
    if matches.length() < 2 {
        return ("v0", fmt::errorf("git version extraction regexp did not match version line: %q", git_out))
    }
    return ("v" + (matches[1] as string), nil)
}

function has_at_least_git_version(min_vers: string) -> (boolean, Error) {
    let (git_vers, git_vers_err) = git_version()
    if git_vers_err != nil {
        return (false, git_vers_err)
    }
    return (semver::compare(min_vers, git_vers) <= 0, nil)
}

const MIN_GIT_SHA256_VERS = "v2.29"

function git_supports_sha256() -> (boolean, Error) {
    return has_at_least_git_version(MIN_GIT_SHA256_VERS)
}
