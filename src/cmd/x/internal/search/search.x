// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/search/search.x
module search

import cmd.x.internal.base
import cmd.x.internal.cfg
import cmd.x.internal.fsys
import cmd.x.internal.str
import cmd.internal.pkgpattern
import fmt
import go.build
import io.fs
import os
import path
import path.filepath
import strings
import "golang.org/x/mod/modfile"

// A Match represents the result of matching a single package pattern.
export struct Match {
    pattern_field: string,
    export dirs: [string],
    export pkgs: [string],
    export errs: [Error],
}

// new_match returns a Match describing the given pattern,
// without resolving its packages or errors.
export function new_match(pattern: string) -> &Match {
    return &Match { pattern_field: pattern }
}

// Match.pattern returns the pattern to be matched.
export function (m: &Match).pattern() -> string {
    return m.pattern_field
}

// Match.add_error appends a MatchError wrapping err to m.Errs.
export function (mutable m: &Match).add_error(err: Error) {
    m.errs = m.errs.appending(&MatchError { match: m, err: err })
}

// Match.is_literal reports whether the pattern is free of wildcards and meta-patterns.
// A literal pattern must match at most one package.
export function (mutable m: &Match).is_literal() -> boolean {
    return not strings::contains(m.pattern_field, "...") and not m.is_meta()
}

// Match.is_local reports whether the pattern must be resolved from a specific root or
// directory, such as a filesystem path or a single module.
export function (m: &Match).is_local() -> boolean {
    return build::is_local_import(m.pattern_field) or filepath::is_abs(m.pattern_field)
}

// Match.is_meta reports whether the pattern is a “meta-package” keyword that represents
// multiple packages, such as "std", "cmd", "tool", "work", or "all".
export function (m: &Match).is_meta() -> boolean {
    return is_meta_package(m.pattern_field)
}

// is_meta_package checks if name is a reserved package name that expands to multiple packages.
export function is_meta_package(name: string) -> boolean {
    return name == "std" or name == "cmd" or name == "tool" or name == "work" or name == "all"
}

// A MatchError indicates an error that occurred while attempting to match a
// pattern.
export struct MatchError {
    export match: &Match,
    export err: Error,
}

export function (mutable e: &MatchError).error() -> string {
    if e.match.is_literal() {
        return fmt::sprintf("%s: %v", e.match.pattern(), e.err)
    }
    return fmt::sprintf("pattern %s: %v", e.match.pattern(), e.err)
}

export function (e: &MatchError).unwrap() -> Error {
    return e.err
}

// Match.match_packages sets m.Pkgs to a non-nil slice containing all the packages that
// can be found under the $GOPATH directories and $GOROOT that match the
// pattern. The pattern must be either "all" (all packages), "std" (standard
// packages), "cmd" (standard commands), or a path including "...".
// If any errors may have caused the set of packages to be incomplete,
// MatchPackages appends those errors to m.Errs.
export function (mutable m: &Match).match_packages() {
    m.pkgs = []
    if m.is_local() {
        m.add_error(fmt::errorf("internal error: MatchPackages: %s is not a valid package pattern", m.pattern_field))
        return
    }
    if m.is_literal() {
        m.pkgs = [m.pattern_field]
        return
    }
    let mutable match = function(_: string) -> boolean {
        return true
    }
    let mutable tree_can_match = function(_: string) -> boolean {
        return true
    }
    if not m.is_meta() {
        match = pkgpattern::match_pattern(m.pattern_field)
        tree_can_match = pkgpattern::tree_can_match_pattern(m.pattern_field)
    }
    let mutable have: {string: boolean} = { "builtin": true }
    if not cfg::build_context.cgo_enabled {
        have["runtime/cgo"] = true
    }
    for src in cfg::build_context.src_dirs() {
        if (m.pattern_field == "std" or m.pattern_field == "cmd") and src != cfg::goroo_tsrc {
            continue
        }
        src = str::with_file_path_separator(filepath::clean(src))
        let mutable root = src
        if m.pattern_field == "cmd" {
            root += "cmd" + (filepath::SEPARATOR as string)
        }
        let err = fsys::walk_dir(root, function(path: string, d: fs::DirEntry, mutable err: Error) -> Error {
            if err != nil {
                return err
            }
            if path == src {
                return nil
            }
            let mutable want = true
            let (_, elem) = filepath::split(path)
            if strings::has_prefix(elem, ".") or strings::has_prefix(elem, "_") or elem == "testdata" {
                want = false
            }
            let name = filepath::to_slash(path[src.length()..])
            if m.pattern_field == "std" and (not is_standard_import_path(name) or name == "cmd") {
                want = false
            }
            if not tree_can_match(name) {
                want = false
            }
            if not d.is_dir() {
                if d.type() & fs::MODE_SYMLINK != 0 and want and strings::contains(m.pattern_field, "...") {
                    {
                        let (target, err) = fsys::stat(path)
                        if err == nil and target.is_dir() {
                            fmt::fprintf(os::stderr, "warning: ignoring symlink %s\n", path)
                        }
                    }
                }
                return nil
            }
            if not want {
                return filepath::skip_dir
            }
            if have[name] {
                return nil
            }
            have[name] = true
            if not match(name) {
                return nil
            }
            let mutable pkg: &build::Package = nil
            (pkg, err) = cfg::build_context.import_dir(path, 0)
            if err != nil {
                {
                    let (_, no_go) = try_as<&build::NoGoError>(err)
                    if no_go {
                        return nil
                    }
                }
            }
            if m.pattern_field == "cmd" and pkg != nil and strings::has_prefix(pkg.import_path, "cmd/vendor") and pkg.name == "main" {
                return nil
            }
            m.pkgs = m.pkgs.appending(name)
            return nil
        })
        if err != nil {
            m.add_error(err)
        }
    }
}

// IgnorePatterns is normalized with normalizePath.
export struct IgnorePatterns {
    relative_patterns: [string],
    any_patterns: [string],
}

// IgnorePatterns.should_ignore returns true if the given directory should be ignored
// based on the ignore patterns.
// An ignore pattern "x" will cause any file or directory named "x"
// (and its entire subtree) to be ignored, regardless of its location
// within the module.
// An ignore pattern "./x" will only cause the specific file or directory
// named "x" at the root of the module to be ignored.
// Wildcards in ignore patterns are not supported.
export function (ignore_patterns: &IgnorePatterns).should_ignore(mutable dir: string) -> boolean {
    if dir == "" {
        return false
    }
    dir = normalize_path(dir)
    for pattern in ignore_patterns.relative_patterns {
        if strings::has_prefix(dir, pattern) {
            return true
        }
    }
    for pattern in ignore_patterns.any_patterns {
        if strings::contains(dir, pattern) {
            return true
        }
    }
    return false
}

export function new_ignore_patterns(patterns: [string]) -> &IgnorePatterns {
    let mutable relative_patterns: [string] = nil
    let mutable any_patterns: [string] = nil
    for pattern in patterns {
        let (mutable ignore_pattern_path, is_relative) = strings::cut_prefix(pattern, "./")
        ignore_pattern_path = normalize_path(ignore_pattern_path)
        if is_relative {
            relative_patterns = relative_patterns.appending(ignore_pattern_path)
        } else {
            any_patterns = any_patterns.appending(ignore_pattern_path)
        }
    }
    return &IgnorePatterns { relative_patterns: relative_patterns, any_patterns: any_patterns }
}

// normalize_path adds slashes to the front and end of the given path.
function normalize_path(mutable path: string) -> string {
    path = filepath::to_slash(path)
    if not strings::has_prefix(path, "/") {
        path = "/" + path
    }
    if not strings::has_suffix(path, "/") {
        path += "/"
    }
    return path
}

// Match.match_dirs sets m.Dirs to a non-nil slice containing all directories that
// potentially match a local pattern. The pattern must begin with an absolute
// path, or "./", or "../". On Windows, the pattern may use slash or backslash
// separators or a mix of both.
// If any errors may have caused the set of directories to be incomplete,
// MatchDirs appends those errors to m.Errs.
export function (mutable m: &Match).match_dirs(mod_roots: [string]) {
    m.dirs = []
    if not m.is_local() {
        m.add_error(fmt::errorf("internal error: MatchDirs: %s is not a valid filesystem pattern", m.pattern_field))
        return
    }
    if m.is_literal() {
        m.dirs = [m.pattern_field]
        return
    }
    let mutable clean_pattern = filepath::clean(m.pattern_field)
    let is_local = strings::has_prefix(m.pattern_field, "./") or (os::PATH_SEPARATOR == '\\' and strings::has_prefix(m.pattern_field, ".\\"))
    let mutable prefix = ""
    if clean_pattern != "." and is_local {
        prefix = "./"
        clean_pattern = "." + (os::PATH_SEPARATOR as string) + clean_pattern
    }
    let slash_pattern = filepath::to_slash(clean_pattern)
    let match = pkgpattern::match_pattern(slash_pattern)
    let i = strings::index(clean_pattern, "...")
    let (mutable dir, _) = filepath::split(clean_pattern[..<i])
    let mutable mod_root: string = ""
    if mod_roots.length() > 0 {
        let (abs, err) = filepath::abs(dir)
        if err != nil {
            m.add_error(err)
            return
        }
        let mutable found: boolean = false
        for mr in mod_roots {
            if mr != "" and str::has_file_path_prefix(abs, mr) {
                found = true
                mod_root = mr
            }
        }
        if not found {
            let mutable plural = ""
            if mod_roots.length() > 1 {
                plural = "s"
            }
            m.add_error(fmt::errorf("directory %s is outside module root%s (%s)", abs, plural, strings::join(mod_roots, ", ")))
        }
    }
    let mutable ignore_patterns = parse_ignore_patterns(mod_root)
    dir = str::with_file_path_separator(dir)
    let err = fsys::walk_dir(dir, function(mutable path: string, d: fs::DirEntry, mutable err: Error) -> Error {
        if err != nil {
            return err
        }
        if not d.is_dir() {
            return nil
        }
        let mutable top = false
        if path == dir {
            top = true
            path = filepath::clean(path)
        }
        let (_, elem) = filepath::split(path)
        let dot = strings::has_prefix(elem, ".") and elem != "." and elem != ".."
        if dot or strings::has_prefix(elem, "_") or elem == "testdata" {
            return filepath::skip_dir
        }
        let mutable abs_path: string = ""
        (abs_path, err) = filepath::abs(path)
        if err != nil {
            return err
        }
        if ignore_patterns != nil and ignore_patterns.should_ignore(in_dir(abs_path, mod_root)) {
            if cfg::build_x {
                fmt::fprintf(os::stderr, "# ignoring directory %s\n", abs_path)
            }
            return filepath::skip_dir
        }
        if not top and cfg::modules_enabled {
            {
                let (info, err) = fsys::stat(filepath::join(path, "x.mod"))
                if err == nil and not info.is_dir() {
                    return filepath::skip_dir
                }
            }
            {
                let (info, err) = fsys::stat(filepath::join(path, "go.mod"))
                if err == nil and not info.is_dir() {
                    return filepath::skip_dir
                }
            }
        }
        let name = prefix + filepath::to_slash(path)
        if not match(name) {
            return nil
        }
        {
            let (p, err) = cfg::build_context.import_dir(path, 0)
            if err != nil and (p == nil or p.invalid_go_files.length() == 0) {
                {
                    let (_, no_go) = try_as<&build::NoGoError>(err)
                    if no_go {
                        return nil
                    }
                }
            }
        }
        m.dirs = m.dirs.appending(name)
        return nil
    })
    if err != nil {
        m.add_error(err)
    }
}

// warn_unmatched warns about patterns that didn't match any packages.
export function warn_unmatched(matches: [&Match]) {
    for m in matches {
        if m.pkgs.length() == 0 and m.errs.length() == 0 {
            fmt::fprintf(os::stderr, "go: warning: %q matched no packages\n", m.pattern_field)
        }
    }
}

// import_paths returns the matching paths to use for the given command line.
// It calls ImportPathsQuiet and then WarnUnmatched.
export function import_paths(patterns: [string]) -> [&Match] {
    let matches = import_paths_quiet(patterns)
    warn_unmatched(matches)
    return matches
}

// import_paths_quiet is like ImportPaths but does not warn about patterns with no matches.
export function import_paths_quiet(mutable patterns: [string]) -> [&Match] {
    patterns = clean_patterns(patterns)
    let mutable out = ([&Match])::with_capacity(patterns.length())
    for a in patterns {
        let mutable m = new_match(a)
        if m.is_local() {
            m.match_dirs(nil)
            m.pkgs = ([string])::with_length(m.dirs.length())
            for (i, dir) in m.dirs {
                let mutable abs_dir = dir
                if not filepath::is_abs(dir) {
                    abs_dir = filepath::join(base::cwd(), dir)
                }
                {
                    let (bp, _) = cfg::build_context.import_dir(abs_dir, build::FIND_ONLY)
                    if bp.import_path != "" and bp.import_path != "." {
                        m.pkgs[i] = bp.import_path
                    } else {
                        m.pkgs[i] = dir
                    }
                }
            }
        } else {
            m.match_packages()
        }
        out = out.appending(m)
    }
    return out
}

// clean_patterns returns the patterns to use for the given command line. It
// canonicalizes the patterns but does not evaluate any matches. For patterns
// that are not local or absolute paths, it preserves text after '@' to avoid
// modifying version queries.
export function clean_patterns(patterns: [string]) -> [string] {
    if patterns.length() == 0 {
        return ["."]
    }
    let mutable out = ([string])::with_capacity(patterns.length())
    for a in patterns {
        let mutable p: string = ""
        let mutable v: string = ""
        if build::is_local_import(a) or filepath::is_abs(a) {
            p = a
        } else {
            {
                let i = strings::index_byte(a, '@')
                if i < 0 {
                    p = a
                } else {
                    p = a[..<i]
                    v = a[i..]
                }
            }
        }
        if filepath::is_abs(p) {
            p = filepath::clean(p)
        } else {
            p = strings::replace_all(p, "\\", "/")
            if strings::has_prefix(p, "./") {
                p = "./" + path::clean(p)
                if p == "./." {
                    p = "."
                }
            } else {
                p = path::clean(p)
            }
        }
        out = out.appending(p + v)
    }
    return out
}

// is_standard_import_path reports whether $GOROOT/src/path should be considered
// part of the standard distribution. For historical reasons we allow people to add
// their own code to $GOROOT instead of using $GOPATH, but we assume that
// code will start with a domain name (dot in the first element).
// Note that this function is meant to evaluate whether a directory found in GOROOT
// should be treated as part of the standard library. It should not be used to decide
// that a directory found in GOPATH should be rejected: directories in GOPATH
// need not have dots in the first element, and they just take their chances
// with future collisions in the standard library.
export function is_standard_import_path(path: string) -> boolean {
    let mutable i = strings::index(path, "/")
    if i < 0 {
        i = path.length()
    }
    let elem = path[..<i]
    return not strings::contains(elem, ".")
}

// is_relative_path reports whether pattern should be interpreted as a directory
// path relative to the current directory, as opposed to a pattern matching
// import paths.
export function is_relative_path(pattern: string) -> boolean {
    return strings::has_prefix(pattern, "./") or strings::has_prefix(pattern, "../") or pattern == "." or pattern == ".."
}

// in_dir checks whether path is in the file tree rooted at dir.
// If so, InDir returns an equivalent path relative to dir.
// If not, InDir returns an empty string.
// InDir makes some effort to succeed even in the presence of symbolic links.
export function in_dir(path: string, dir: string) -> string {
    let in_dir_lex = function(path: string, dir: string) -> (string, boolean) {
        if dir == "" {
            return (path, true)
        }
        let rel = str::trim_file_path_prefix(path, dir)
        if rel == path {
            return ("", false)
        }
        if rel == "" {
            return (".", true)
        }
        return (rel, true)
    }
    {
        let (rel, ok) = in_dir_lex(path, dir)
        if ok {
            return rel
        }
    }
    let (mutable xpath, mutable err) = filepath::eval_symlinks(path)
    if err != nil or xpath == path {
        xpath = ""
    } else {
        {
            let (rel, ok) = in_dir_lex(xpath, dir)
            if ok {
                return rel
            }
        }
    }
    let mutable xdir: string = ""
    (xdir, err) = filepath::eval_symlinks(dir)
    if err == nil and xdir != dir {
        {
            let (rel, ok) = in_dir_lex(path, xdir)
            if ok {
                return rel
            }
        }
        if xpath != "" {
            {
                let (rel, ok) = in_dir_lex(xpath, xdir)
                if ok {
                    return rel
                }
            }
        }
    }
    return ""
}

// parse_ignore_patterns reads the go.mod file at the given module root
// and extracts the ignore patterns defined within it.
// If modRoot is empty, it returns nil.
function parse_ignore_patterns(mod_root: string) -> &IgnorePatterns {
    if mod_root == "" {
        return nil
    }
    let (data, mutable err) = os::read_file(filepath::join(mod_root, "go.mod"))
    if err != nil {
        return nil
    }
    let mutable mod_file: &modfile::File = nil
    (mod_file, err) = modfile::parse("go.mod", data, nil)
    if err != nil {
        return nil
    }
    let mutable patterns: [string] = nil
    for i in mod_file.ignore {
        patterns = patterns.appending(i.path)
    }
    return new_ignore_patterns(patterns)
}
