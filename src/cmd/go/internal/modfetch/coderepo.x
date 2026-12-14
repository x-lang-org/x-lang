// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modfetch/coderepo.go
module modfetch

import archive.zip
import bytes
import context
import errors
import fmt
import io
import io.fs
import os
import path
import path.filepath
import sort
import strings
import time
import cmd.go.internal.gover
import cmd.go.internal.modfetch.codehost
import "golang.org/x/mod/modfile"
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/semver"
import "golang.org/x/mod/zip" as modzip

// A codeRepo implements modfetch.Repo using an underlying codehost.Repo.
struct CodeRepo {
    mod_path: string,
    code: codehost::Repo,
    code_root: string,
    code_dir: string,
    path_major: string,
    path_prefix: string,
    pseudo_major: string,
}

// new_code_repo returns a Repo that reads the source code for the module with the
// given path, from the repo stored in code.
// codeRoot gives the import path corresponding to the root of the repository,
// and subdir gives the subdirectory within the repo containing the module.
// If subdir is empty, the module is at the root of the repo.
function new_code_repo(code: codehost::Repo, code_root: string, subdir: string, path: string) -> (Repo, Error) {
    if not has_path_prefix(path, code_root) {
        return (nil, fmt::errorf("mismatched repo: found %s for %s", code_root, path))
    }
    let (mutable path_prefix, path_major, ok) = module_val::split_path_version(path)
    if not ok {
        return (nil, fmt::errorf("invalid module path %q", path))
    }
    if code_root == path {
        path_prefix = path
    }
    let pseudo_major = module_val::path_major_prefix(path_major)
    let mutable code_dir = ""
    if code_root != path {
        if not has_path_prefix(path_prefix, code_root) {
            return (nil, fmt::errorf("repository rooted at %s cannot contain module %s", code_root, path))
        }
        code_dir = strings::trim(path_prefix[code_root.length()..], "/")
    }
    if subdir != "" {
        code_dir = filepath::to_slash(filepath::join(code_dir, subdir))
    }
    let r = &CodeRepo {
        mod_path: path,
        code: code,
        code_root: code_root,
        code_dir: code_dir,
        path_prefix: path_prefix,
        path_major: path_major,
        pseudo_major: pseudo_major,
    }
    return (r, nil)
}

export function (r: &CodeRepo).module_path() -> string {
    return r.mod_path
}

export function (r: &CodeRepo).check_reuse(ctx: context::Context, old: &codehost::Origin) -> Error {
    return r.code.check_reuse(ctx, old, r.code_dir)
}

export function (mutable r: &CodeRepo).versions(ctx: context::Context, prefix: string) -> (&Versions, Error) {
    if strings::has_prefix(r.mod_path, "gopkg.in/") and strings::has_suffix(r.mod_path, "-unstable") {
        return (&Versions {}, nil)
    }
    let mutable p = prefix
    if r.code_dir != "" {
        p = r.code_dir + "/" + p
    }
    let (mutable tags, err) = r.code.tags(ctx, p)
    if err != nil {
        return (nil, &module_val::ModuleError { path: r.mod_path, err: err })
    }
    if tags.origin != nil {
        tags.origin.subdir = r.code_dir
    }
    let mutable list: [string] = nil
    let mutable incompatible: [string] = nil
    for tag in tags.list {
        if not strings::has_prefix(tag.name, p) {
            continue
        }
        let mutable v = tag.name
        if r.code_dir != "" {
            v = v[r.code_dir.length() + 1..]
        }
        if v == "" or v != semver::canonical(v) {
            continue
        }
        if module_val::is_pseudo_version(v) {
            continue
        }
        {
            let err = module_val::check_path_major(v, r.path_major)
            if err != nil {
                if r.code_dir == "" and r.path_major == "" and semver::major(v) > "v1" {
                    incompatible = incompatible.appending(v)
                }
                continue
            }
        }
        list = list.appending(v)
    }
    semver::sort(list)
    semver::sort(incompatible)
    return r.append_incompatible_versions(ctx, tags.origin, list, incompatible)
}

// CodeRepo.append_incompatible_versions appends "+incompatible" versions to list if
// appropriate, returning the final list.
// The incompatible list contains candidate versions without the '+incompatible'
// prefix.
// Both list and incompatible must be sorted in semantic order.
function (r: &CodeRepo).append_incompatible_versions(ctx: context::Context, origin: &codehost::Origin, list: [string], incompatible: [string]) -> (&Versions, Error) {
    let mutable versions = &Versions { origin: origin, list: list }
    if incompatible.length() == 0 or r.path_major != "" {
        return (versions, nil)
    }
    let version_has_go_mod = function(v: string) -> (boolean, Error) {
        let (_, err) = r.code.read_file(ctx, v, "go.mod", codehost::MAX_GO_MOD)
        if err == nil {
            return (true, nil)
        }
        if not os::is_not_exist(err) {
            return (false, &module_val::ModuleError { path: r.mod_path, err: err })
        }
        return (false, nil)
    }
    if list.length() > 0 {
        let (ok, err) = version_has_go_mod(list[list.length() - 1])
        if err != nil {
            return (nil, err)
        }
        if ok {
            return (versions, nil)
        }
    }
    let mutable last_major: string = ""
    let mutable last_major_has_go_mod: boolean = false
    for (i, v) in incompatible {
        let major = semver::major(v)
        if major != last_major {
            let rem = incompatible[i..]
            let j = sort::search(rem.length(), function(j: integer) -> boolean {
                return semver::major(rem[j]) != major
            })
            let latest_at_major = rem[j - 1]
            let mutable err: Error = nil
            last_major = major
            (last_major_has_go_mod, err) = version_has_go_mod(latest_at_major)
            if err != nil {
                return (nil, err)
            }
        }
        if last_major_has_go_mod {
            continue
        }
        versions.list = versions.list.appending(v + "+incompatible")
    }
    return (versions, nil)
}

export function (mutable r: &CodeRepo).stat(ctx: context::Context, rev: string) -> (&RevInfo, Error) {
    if rev == "latest" {
        return r.latest(ctx)
    }
    let code_rev = r.rev_to_rev(rev)
    let (info, err) = r.code.stat(ctx, code_rev)
    if err != nil {
        let mutable rev_info: &RevInfo = nil
        if info != nil {
            rev_info = &RevInfo { origin: info.origin, version: rev }
        }
        return (rev_info, &module_val::ModuleError { path: r.mod_path, err: &module_val::InvalidVersionError { version: rev, err: err } })
    }
    return r.convert(ctx, info, rev)
}

export function (mutable r: &CodeRepo).latest(ctx: context::Context) -> (&RevInfo, Error) {
    let (info, err) = r.code.latest(ctx)
    if err != nil {
        if info != nil {
            return (&RevInfo { origin: info.origin }, err)
        }
        return (nil, err)
    }
    return r.convert(ctx, info, "")
}

// CodeRepo.convert converts a version as reported by the code host to a version as
// interpreted by the module system.
// If statVers is a valid module version, it is used for the Version field.
// Otherwise, the Version is derived from the passed-in info and recent tags.
function (mutable r: &CodeRepo).convert(ctx: context::Context, info: &codehost::RevInfo, stat_vers: string) -> (&RevInfo, Error) {
    let mutable rev_info: &RevInfo = nil
    let mutable err: Error = nil
    defer function() {
        if info.origin == nil {
            return
        }
        if rev_info == nil {
            rev_info = &RevInfo {}
        } else if rev_info.origin != nil {
            panic("internal error: RevInfo Origin unexpectedly already populated")
        }
        let mutable origin = *info.origin
        rev_info.origin = &origin
        origin.subdir = r.code_dir
        let v = rev_info.version
        if module_val::is_pseudo_version(v) and (v != stat_vers or not strings::has_prefix(v, "v0.0.0-")) {
            let mutable prefix = r.code_dir
            if prefix != "" {
                prefix += "/"
            }
            if r.path_major != "" {
                prefix += r.path_major[1..] + "."
            }
            let (tags, tags_err) = r.code.tags(ctx, prefix)
            if tags_err != nil {
                rev_info.origin = nil
                if err == nil {
                    err = tags_err
                }
            } else {
                origin.tag_prefix = tags.origin.tag_prefix
                origin.tag_sum = tags.origin.tag_sum
                if tags.origin.repo_sum != "" {
                    origin.repo_sum = tags.origin.repo_sum
                }
            }
        }
    }()
    let mutable incompatible_ok = ({string: boolean})::new()
    let can_use_incompatible = function(v: string) -> boolean {
        if r.code_dir != "" or r.path_major != "" {
            return false
        }
        let (mutable ok, mutable seen) = incompatible_ok[""]
        if not seen {
            let (_, err_go_mod) = r.code.read_file(ctx, info.name, "go.mod", codehost::MAX_GO_MOD)
            ok = err_go_mod != nil
            incompatible_ok[""] = ok
        }
        if not ok {
            return false
        }
        if v != "" and not strings::has_suffix(stat_vers, "+incompatible") {
            let major = semver::major(v)
            (ok, seen) = incompatible_ok[major]
            if not seen {
                let (_, err_go_mod_sub) = r.code.read_file(ctx, info.name, path::join(major, "go.mod"), codehost::MAX_GO_MOD)
                ok = err_go_mod_sub != nil
                incompatible_ok[major] = ok
            }
            if not ok {
                return false
            }
        }
        return true
    }
    let check_canonical = function(mutable v: string) -> (&RevInfo, Error) {
        let (_, _, _, err) = r.find_dir(ctx, v)
        if err != nil {
            return (nil, &module_val::ModuleError { path: r.mod_path, err: &module_val::InvalidVersionError { version: v, err: NotExistError { err: err } } })
        }
        let invalidf = function(format: string, args: [any]...) -> Error {
            return &module_val::ModuleError { path: r.mod_path, err: &module_val::InvalidVersionError { version: v, err: fmt::errorf(format, args...) } }
        }
        if v == strings::trim_suffix(stat_vers, "+incompatible") {
            v = stat_vers
        }
        let base = strings::trim_suffix(v, "+incompatible")
        let mutable err_incompatible: Error = nil
        if not module_val::match_path_major(base, r.path_major) {
            if can_use_incompatible(base) {
                v = base + "+incompatible"
            } else {
                if r.path_major != "" {
                    err_incompatible = invalidf("module path includes a major version suffix, so major version must match")
                } else {
                    err_incompatible = invalidf("module contains a go.mod file, so module path must match major version (%q)", path::join(r.path_prefix, semver::major(v)))
                }
            }
        } else if strings::has_suffix(v, "+incompatible") {
            err_incompatible = invalidf("+incompatible suffix not allowed: major version %s is compatible", semver::major(v))
        }
        if stat_vers != "" and stat_vers == module_val::canonical_version(stat_vers) {
            {
                let stat_base = strings::trim_suffix(stat_vers, "+incompatible")
                if stat_base != base {
                    return (nil, &module_val::ModuleError { path: r.mod_path, err: &module_val::InvalidVersionError { version: stat_vers, err: fmt::errorf("resolves to version %v (%s is not a tag)", v, stat_base) } })
                }
            }
        }
        if err_incompatible != nil {
            return (nil, err_incompatible)
        }
        return (&RevInfo { name: info.name, short: info.short, time: info.time, version: v }, nil)
    }
    if module_val::is_pseudo_version(stat_vers) {
        (rev_info, err) = check_canonical(stat_vers)
        if err != nil {
            return (rev_info, err)
        }
        {
            let err = r.validate_pseudo_version(ctx, info, stat_vers)
            if err != nil {
                return (nil, err)
            }
        }
        return (rev_info, nil)
    }
    let mutable tag_prefix = ""
    if r.code_dir != "" {
        tag_prefix = r.code_dir + "/"
    }
    let mutable is_retracted: (string) -> boolean = nil
    (is_retracted, err) = r.retracted_versions(ctx)
    if err != nil {
        is_retracted = function(_: string) -> boolean {
            return false
        }
    }
    let tag_to_version = function(tag: string) -> (string, boolean) {
        let mutable v: string = ""
        let mutable tag_is_canonical: boolean = false
        if not strings::has_prefix(tag, tag_prefix) {
            return ("", false)
        }
        let trimmed = tag[tag_prefix.length()..]
        if module_val::is_pseudo_version(tag) {
            return ("", false)
        }
        v = semver::canonical(trimmed)
        if v == "" or not strings::has_prefix(trimmed, v) {
            return ("", false)
        }
        if v == trimmed {
            tag_is_canonical = true
        }
        return (v, tag_is_canonical)
    }
    {
        let (v, tag_is_canonical) = tag_to_version(info.version)
        if tag_is_canonical {
            {
                let (info, err) = check_canonical(v)
                if err == nil {
                    return (info, err)
                }
            }
        }
    }
    let mutable highest_canonical: string = ""
    let mutable pseudo_base: string = ""
    for path_tag in info.tags {
        let (v, tag_is_canonical) = tag_to_version(path_tag)
        if stat_vers != "" and semver::compare(v, stat_vers) == 0 {
            if tag_is_canonical {
                return check_canonical(v)
            } else {
                pseudo_base = v
            }
        }
        if tag_is_canonical and semver::compare(highest_canonical, v) < 0 and not is_retracted(v) {
            if module_val::match_path_major(v, r.path_major) or can_use_incompatible(v) {
                highest_canonical = v
            }
        }
    }
    if highest_canonical != "" {
        return check_canonical(highest_canonical)
    }
    let tag_allowed = function(tag: string) -> boolean {
        let (v, _) = tag_to_version(tag)
        if v == "" {
            return false
        }
        if not module_val::match_path_major(v, r.path_major) and not can_use_incompatible(v) {
            return false
        }
        return not is_retracted(v)
    }
    if pseudo_base == "" {
        let (tag, err) = r.code.recent_tag(ctx, info.name, tag_prefix, tag_allowed)
        if err != nil and not errors::is(err, errors::err_unsupported) {
            return (nil, err)
        }
        if tag != "" {
            (pseudo_base, _) = tag_to_version(tag)
        }
    }
    return check_canonical(module_val::pseudo_version(r.pseudo_major, pseudo_base, info.time, info.short))
}

// CodeRepo.validate_pseudo_version checks that version has a major version compatible with
// r.modPath and encodes a base version and commit metadata that agrees with
// info.
// Note that verifying a nontrivial base version in particular may be somewhat
// expensive: in order to do so, r.code.DescendsFrom will need to fetch at least
// enough of the commit history to find a path between version and its base.
// Fortunately, many pseudo-versions — such as those for untagged repositories —
// have trivial bases!
function (r: &CodeRepo).validate_pseudo_version(ctx: context::Context, info: &codehost::RevInfo, version: string) -> Error {
    let mutable err: Error = nil
    defer function() {
        if err != nil {
            {
                let (_, ok) = try_as<&module_val::ModuleError>(err)
                if not ok {
                    {
                        let (_, ok) = try_as<&module_val::InvalidVersionError>(err)
                        if not ok {
                            err = &module_val::InvalidVersionError { version: version, pseudo: true, err: err }
                        }
                    }
                    err = &module_val::ModuleError { path: r.mod_path, err: err }
                }
            }
        }
    }()
    let mutable rev: string = ""
    (rev, err) = module_val::pseudo_version_rev(version)
    if err != nil {
        return err
    }
    if rev != info.short {
        when {
            strings::has_prefix(rev, info.short) => {
                return fmt::errorf("revision is longer than canonical (expected %s)", info.short)
            }
            strings::has_prefix(info.short, rev) => {
                return fmt::errorf("revision is shorter than canonical (expected %s)", info.short)
            }
            _ => {
                return fmt::errorf("does not match short name of revision (expected %s)", info.short)
            }
        }
    }
    let mutable t = time::Time {}
    (t, err) = module_val::pseudo_version_time(version)
    if err != nil {
        return err
    }
    if not t.equal(info.time.truncate(time::SECOND)) {
        return fmt::errorf("does not match version-control timestamp (expected %s)", info.time.utc().format(module_val::PSEUDO_VERSION_TIMESTAMP_FORMAT))
    }
    let mutable tag_prefix = ""
    if r.code_dir != "" {
        tag_prefix = r.code_dir + "/"
    }
    let mutable base: string = ""
    (base, err) = module_val::pseudo_version_base(strings::trim_suffix(version, "+incompatible"))
    if err != nil {
        return err
    }
    if base == "" {
        if r.pseudo_major == "" and semver::major(version) == "v1" {
            return fmt::errorf("major version without preceding tag must be v0, not v1")
        }
        return nil
    } else {
        for tag in info.tags {
            let version_only = strings::trim_prefix(tag, tag_prefix)
            if version_only == base {
                return fmt::errorf("tag (%s) found on revision %s is already canonical, so should not be replaced with a pseudo-version derived from that tag", tag, rev)
            }
        }
    }
    let mutable tags: &codehost::Tags = nil
    (tags, err) = r.code.tags(ctx, tag_prefix + base)
    if err != nil {
        return err
    }
    let mutable last_tag: string = ""
    let mutable ancestor_found = false
    for tag in tags.list {
        let version_only = strings::trim_prefix(tag.name, tag_prefix)
        if semver::compare(version_only, base) == 0 {
            last_tag = tag.name
            (ancestor_found, err) = r.code.descends_from(ctx, info.name, tag.name)
            if ancestor_found {
                break
            }
        }
    }
    if last_tag == "" {
        return fmt::errorf("preceding tag (%s) not found", base)
    }
    if not ancestor_found {
        if err != nil {
            return err
        }
        let (rev, err) = module_val::pseudo_version_rev(version)
        if err != nil {
            return fmt::errorf("not a descendent of preceding tag (%s)", last_tag)
        }
        return fmt::errorf("revision %s is not a descendent of preceding tag (%s)", rev, last_tag)
    }
    return nil
}

function (r: &CodeRepo).rev_to_rev(mutable rev: string) -> string {
    if semver::is_valid(rev) {
        if module_val::is_pseudo_version(rev) {
            let (r, _) = module_val::pseudo_version_rev(rev)
            return r
        }
        if semver::build(rev) == "+incompatible" {
            rev = rev[..<rev.length() - "+incompatible".length()]
        }
        if r.code_dir == "" {
            return rev
        }
        return r.code_dir + "/" + rev
    }
    return rev
}

function (mutable r: &CodeRepo).version_to_rev(version: string) -> (string, Error) {
    if not semver::is_valid(version) {
        return ("", &module_val::ModuleError { path: r.mod_path, err: &module_val::InvalidVersionError { version: version, err: errors::new("syntax error") } })
    }
    return (r.rev_to_rev(version), nil)
}

// CodeRepo.find_dir locates the directory within the repo containing the module.
// If r.pathMajor is non-empty, this can be either r.codeDir or — if a go.mod
// file exists — r.codeDir/r.pathMajor[1:].
function (mutable r: &CodeRepo).find_dir(ctx: context::Context, version: string) -> (string, string, [byte], Error) {
    let mutable rev: string = ""
    let mutable err: Error = nil
    (rev, err) = r.version_to_rev(version)
    if err != nil {
        return ("", "", nil, err)
    }
    let file1 = path::join(r.code_dir, "go.mod")
    let (gomod1, err1) = r.code.read_file(ctx, rev, file1, codehost::MAX_GO_MOD)
    if err1 != nil and not os::is_not_exist(err1) {
        return ("", "", nil, fmt::errorf("reading %s/%s at revision %s: %v", r.code_root, file1, rev, err1))
    }
    let mpath1 = modfile::module_path(gomod1)
    let found1 = err1 == nil and (is_major(mpath1, r.path_major) or r.can_replace_mismatched_version_due_to_bug(mpath1))
    let mutable file2: string = ""
    if r.path_major != "" and r.code_root != r.mod_path and not strings::has_prefix(r.path_major, ".") {
        let dir2 = path::join(r.code_dir, r.path_major[1..])
        file2 = path::join(dir2, "go.mod")
        let (gomod2, err2) = r.code.read_file(ctx, rev, file2, codehost::MAX_GO_MOD)
        if err2 != nil and not os::is_not_exist(err2) {
            return ("", "", nil, fmt::errorf("reading %s/%s at revision %s: %v", r.code_root, file2, rev, err2))
        }
        let mpath2 = modfile::module_path(gomod2)
        let found2 = err2 == nil and is_major(mpath2, r.path_major)
        if found1 and found2 {
            return ("", "", nil, fmt::errorf("%s/%s and ...%s/go.mod both have ...%s module paths at revision %s", r.path_prefix, file1, r.path_major, r.path_major, rev))
        }
        if found2 {
            return (rev, dir2, gomod2, nil)
        }
        if err2 == nil {
            if mpath2 == "" {
                return ("", "", nil, fmt::errorf("%s/%s is missing module path at revision %s", r.code_root, file2, rev))
            }
            return ("", "", nil, fmt::errorf("%s/%s has non-...%s module path %q at revision %s", r.code_root, file2, r.path_major, mpath2, rev))
        }
    }
    if found1 {
        return (rev, r.code_dir, gomod1, nil)
    }
    if err1 == nil {
        let mutable suffix = ""
        if file2 != "" {
            suffix = fmt::sprintf(" (and ...%s/go.mod does not exist)", r.path_major)
        }
        if mpath1 == "" {
            return ("", "", nil, fmt::errorf("%s is missing module path%s at revision %s", file1, suffix, rev))
        }
        if r.path_major != "" {
            return ("", "", nil, fmt::errorf("%s has non-...%s module path %q%s at revision %s", file1, r.path_major, mpath1, suffix, rev))
        }
        {
            let (_, _, ok) = module_val::split_path_version(mpath1)
            if not ok {
                return ("", "", nil, fmt::errorf("%s has malformed module path %q%s at revision %s", file1, mpath1, suffix, rev))
            }
        }
        return ("", "", nil, fmt::errorf("%s has post-%s module path %q%s at revision %s", file1, semver::major(version), mpath1, suffix, rev))
    }
    if r.code_dir == "" and (r.path_major == "" or strings::has_prefix(r.path_major, ".")) {
        return (rev, "", nil, nil)
    }
    if file2 != "" {
        return ("", "", nil, fmt::errorf("missing %s/go.mod and ...%s/go.mod at revision %s", r.path_prefix, r.path_major, rev))
    }
    return ("", "", nil, fmt::errorf("missing %s/go.mod at revision %s", r.path_prefix, rev))
}

// is_major reports whether the versions allowed for mpath are compatible with
// the major version(s) implied by pathMajor, or false if mpath has an invalid
// version suffix.
function is_major(mpath: string, path_major: string) -> boolean {
    if mpath == "" {
        return false
    }
    let (_, mpath_major, ok) = module_val::split_path_version(mpath)
    if not ok {
        return false
    }
    if path_major == "" {
        when module_val::path_major_prefix(mpath_major) is {
            "" | "v0" | "v1" => {
                return true
            }
            _ => {
                return false
            }
        }
    }
    if mpath_major == "" {
        return false
    }
    return path_major[1..] == mpath_major[1..]
}

// CodeRepo.can_replace_mismatched_version_due_to_bug reports whether versions of r
// could replace versions of mpath with otherwise-mismatched major versions
// due to a historical bug in the Go command (golang.org/issue/34254).
function (r: &CodeRepo).can_replace_mismatched_version_due_to_bug(mpath: string) -> boolean {
    let unversioned = r.path_major == ""
    let replacing_gopkg_in = strings::has_prefix(mpath, "gopkg.in/")
    return unversioned and replacing_gopkg_in
}

export function (mutable r: &CodeRepo).go_mod(ctx: context::Context, version: string) -> ([byte], Error) {
    let mutable data: [byte] = nil
    let mutable err: Error = nil
    if version != module_val::canonical_version(version) {
        return (nil, fmt::errorf("version %s is not canonical", version))
    }
    if module_val::is_pseudo_version(version) {
        let (_, err) = r.stat(ctx, version)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable rev: string = ""
    let mutable dir: string = ""
    let mutable gomod: [byte] = nil
    (rev, dir, gomod, err) = r.find_dir(ctx, version)
    if err != nil {
        return (nil, err)
    }
    if gomod != nil {
        return (gomod, nil)
    }
    (data, err) = r.code.read_file(ctx, rev, path::join(dir, "go.mod"), codehost::MAX_GO_MOD)
    if err != nil {
        if os::is_not_exist(err) {
            return (legacy_go_mod(r.mod_path), nil)
        }
        return (nil, err)
    }
    return (data, nil)
}

// legacy_go_mod generates a fake go.mod file for a module that doesn't have one.
// The go.mod file contains a module directive and nothing else: no go version,
// no requirements.
// We used to try to build a go.mod reflecting pre-existing
// package management metadata files, but the conversion
// was inherently imperfect (because those files don't have
// exactly the same semantics as go.mod) and, when done
// for dependencies in the middle of a build, impossible to
// correct. So we stopped.
export function legacy_go_mod(mod_path: string) -> [byte] {
    return fmt::appendf(nil, "module %s\n", modfile::auto_quote(mod_path))
}

function (mutable r: &CodeRepo).retracted_versions(ctx: context::Context) -> ((string) -> boolean, Error) {
    let (vs, mutable err) = r.versions(ctx, "")
    if err != nil {
        return (nil, err)
    }
    let mutable versions = vs.list
    for (i, v) in versions {
        if strings::has_suffix(v, "+incompatible") {
            versions = versions[..<i]
            break
        }
    }
    if versions.length() == 0 {
        return (function(_: string) -> boolean {
            return false
        }, nil)
    }
    let mutable highest: string = ""
    {
        let mutable i = versions.length() - 1
        while i >= 0 {
            let v = versions[i]
            if semver::prerelease(v) == "" {
                highest = v
                break
            }
            i -= 1
        }
    }
    if highest == "" {
        highest = versions[versions.length() - 1]
    }
    let mutable data: [byte] = nil
    (data, err) = r.go_mod(ctx, highest)
    if err != nil {
        return (nil, err)
    }
    let mutable f: &modfile::File = nil
    (f, err) = modfile::parse_lax("go.mod", data, nil)
    if err != nil {
        return (nil, err)
    }
    let mutable retractions = ([modfile::VersionInterval])::with_capacity(f.retract.length())
    for r in f.retract {
        retractions = retractions.appending(r.version_interval)
    }
    return (function(v: string) -> boolean {
        for r in retractions {
            if semver::compare(r.low, v) <= 0 and semver::compare(v, r.high) <= 0 {
                return true
            }
        }
        return false
    }, nil)
}

export function (mutable r: &CodeRepo).zip(ctx: context::Context, dst: io::Writer, version: string) -> Error {
    if version != module_val::canonical_version(version) {
        return fmt::errorf("version %s is not canonical", version)
    }
    if module_val::is_pseudo_version(version) {
        let (_, err) = r.stat(ctx, version)
        if err != nil {
            return err
        }
    }
    let (rev, mutable subdir, _, mutable err) = r.find_dir(ctx, version)
    if err != nil {
        return err
    }
    {
        let (gomod, err) = r.code.read_file(ctx, rev, filepath::join(subdir, "go.mod"), codehost::MAX_GO_MOD)
        if err == nil {
            let go_vers = gover::go_mod_lookup(gomod, "go")
            if gover::compare(go_vers, gover::local()) > 0 {
                return &gover::TooNewError { what: r.module_path() + "@" + version, go_version: go_vers }
            }
        } else if not errors::is(err, fs::err_not_exist) {
            return err
        }
    }
    let mutable dl: io::ReadCloser = nil
    (dl, err) = r.code.read_zip(ctx, rev, subdir, codehost::MAX_ZIP_FILE)
    if err != nil {
        return err
    }
    defer dl.close()
    subdir = strings::trim(subdir, "/")
    let mutable f: &os::File = nil
    (f, err) = os::create_temp("", "go-codehost-")
    if err != nil {
        dl.close()
        return err
    }
    defer os::remove(f.name())
    defer f.close()
    let max_size = codehost::MAX_ZIP_FILE as int64
    let lr = &io::LimitedReader { r: dl, n: max_size + 1 }
    {
        let (_, err) = io::copy(f, lr)
        if err != nil {
            dl.close()
            return err
        }
    }
    dl.close()
    if lr.n <= 0 {
        return fmt::errorf("downloaded zip file too large")
    }
    let size = max_size + 1 - lr.n
    {
        let (_, err) = f.seek(0, 0)
        if err != nil {
            return err
        }
    }
    let mutable zr: &zip::Reader = nil
    (zr, err) = zip::new_reader(f, size)
    if err != nil {
        return err
    }
    let mutable files: [modzip::File] = nil
    if subdir != "" {
        subdir += "/"
    }
    let mutable have_license = false
    let mutable top_prefix = ""
    for zf in zr.file {
        if top_prefix == "" {
            let i = strings::index(zf.file_header.name, "/")
            if i < 0 {
                return fmt::errorf("missing top-level directory prefix")
            }
            top_prefix = zf.file_header.name[..<i + 1]
        }
        let mutable name: string = ""
        let mutable found: boolean = false
        {
            (name, found) = strings::cut_prefix(zf.file_header.name, top_prefix)
            if not found {
                return fmt::errorf("zip file contains more than one top-level directory")
            }
        }
        {
            (name, found) = strings::cut_prefix(name, subdir)
            if not found {
                continue
            }
        }
        if name == "" or strings::has_suffix(name, "/") {
            continue
        }
        files = files.appending(ZipFile { name: name, f: zf })
        if name == "LICENSE" {
            have_license = true
        }
    }
    if not have_license and subdir != "" {
        let (data, err) = r.code.read_file(ctx, rev, "LICENSE", codehost::MAX_LICENSE)
        if err == nil {
            files = files.appending(DataFile { name: "LICENSE", data: data })
        }
    }
    return modzip::create(dst, module_val::Version { path: r.mod_path, version: version }, files)
}

struct ZipFile {
    name: string,
    f: &zip::File,
}

export function (f: ZipFile).path() -> string {
    return f.name
}

export function (mutable f: ZipFile).lstat() -> (fs::FileInfo, Error) {
    return (f.f.file_header.file_info(), nil)
}

export function (mutable f: ZipFile).open() -> (io::ReadCloser, Error) {
    return f.f.open()
}

struct DataFile {
    name: string,
    data: [byte],
}

export function (f: DataFile).path() -> string {
    return f.name
}

export function (f: DataFile).lstat() -> (fs::FileInfo, Error) {
    return (DataFileInfo { f: f }, nil)
}

export function (f: DataFile).open() -> (io::ReadCloser, Error) {
    return (io::nop_closer(bytes::new_reader(f.data)), nil)
}

struct DataFileInfo {
    f: DataFile,
}

export function (fi: DataFileInfo).name() -> string {
    return path::base(fi.f.name)
}

export function (fi: DataFileInfo).size() -> int64 {
    return fi.f.data.length() as int64
}

export function (fi: DataFileInfo).mode() -> fs::FileMode {
    return 0o644
}

export function (fi: DataFileInfo).mod_time() -> time::Time {
    return time::Time {}
}

export function (fi: DataFileInfo).is_dir() -> boolean {
    return false
}

export function (fi: DataFileInfo).sys() -> any {
    return nil
}

export function (fi: DataFileInfo).string() -> string {
    return fs::format_file_info(fi)
}

// has_path_prefix reports whether the path s begins with the
// elements in prefix.
function has_path_prefix(s: string, prefix: string) -> boolean {
    when {
        s.length() == prefix.length() => {
            return s == prefix
        }
        s.length() > prefix.length() => {
            if prefix != "" and prefix[prefix.length() - 1] == '/' {
                return strings::has_prefix(s, prefix)
            }
            return s[prefix.length()] == '/' and s[..<prefix.length()] == prefix
        }
        _ => {
            return false
        }
    }
}
