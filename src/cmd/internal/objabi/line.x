// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/objabi/line.go
module objabi

import internal.buildcfg
import os
import path.filepath
import runtime
import strings

// working_dir returns the current working directory
// (or "/???" if the directory cannot be identified),
// with "/" as separator.
export function working_dir() -> string {
    let mutable path: string = ""
    (path, _) = os::getwd()
    if path == "" {
        path = "/???"
    }
    return filepath::to_slash(path)
}

// abs_file returns the absolute filename for file in the given directory,
// as rewritten by the rewrites argument.
// For unrewritten paths, AbsFile rewrites a leading $GOROOT prefix to the literal "$GOROOT".
// If the resulting path is the empty string, the result is "??".
// The rewrites argument is a ;-separated list of rewrites.
// Each rewrite is of the form "prefix" or "prefix=>replace",
// where prefix must match a leading sequence of path elements
// and is either removed entirely or replaced by the replacement.
export function abs_file(dir: string, file: string, rewrites: string) -> string {
    let mutable abs = file
    if dir != "" and not filepath::is_abs(file) {
        abs = filepath::join(dir, file)
    }
    let mutable rewritten: boolean = false
    (abs, rewritten) = apply_rewrites(abs, rewrites)
    if not rewritten and buildcfg::goroot != "" and has_path_prefix(abs, buildcfg::goroot) {
        abs = "$GOROOT" + abs[buildcfg::goroot.length()..]
    }
    if runtime::GOOS == "windows" {
        abs = strings::replace_all(abs, "\\", "/")
    }
    if abs == "" {
        abs = "??"
    }
    return abs
}

// apply_rewrites returns the filename for file in the given directory,
// as rewritten by the rewrites argument.
// The rewrites argument is a ;-separated list of rewrites.
// Each rewrite is of the form "prefix" or "prefix=>replace",
// where prefix must match a leading sequence of path elements
// and is either removed entirely or replaced by the replacement.
export function apply_rewrites(file: string, rewrites: string) -> (string, boolean) {
    let mutable start = 0
    {
        let mutable i = 0
        while i <= rewrites.length() {
            if i == rewrites.length() or rewrites[i] == ';' {
                {
                    let (new, ok) = apply_rewrite(file, rewrites[start..<i])
                    if ok {
                        return (new, true)
                    }
                }
                start = i + 1
            }
            i += 1
        }
    }
    return (file, false)
}

// apply_rewrite applies the rewrite to the path,
// returning the rewritten path and a boolean
// indicating whether the rewrite applied at all.
function apply_rewrite(path: string, rewrite: string) -> (string, boolean) {
    let mutable prefix = rewrite
    let mutable replace = ""
    {
        let j = strings::last_index(rewrite, "=>")
        if j >= 0 {
            (prefix, replace) = (rewrite[..<j], rewrite[j + "=>".length()..])
        }
    }
    if prefix == "" or not has_path_prefix(path, prefix) {
        return (path, false)
    }
    if path.length() == prefix.length() {
        return (replace, true)
    }
    if replace == "" {
        return (path[prefix.length() + 1..], true)
    }
    return (replace + path[prefix.length()..], true)
}

// Does s have t as a path prefix?
// That is, does s == t or does s begin with t followed by a slash?
// For portability, we allow ASCII case folding, so that hasPathPrefix("a/b/c", "A/B") is true.
// Similarly, we allow slash folding, so that hasPathPrefix("a/b/c", "a\\b") is true.
// We do not allow full Unicode case folding, for fear of causing more confusion
// or harm than good. (For an example of the kinds of things that can go wrong,
// see http://article.gmane.org/gmane.linux.kernel/1853266.)
function has_path_prefix(s: string, t: string) -> boolean {
    if t.length() > s.length() {
        return false
    }
    let mutable i: integer = 0
    {
        i = 0
        while i < t.length() {
            let mutable cs = s[i] as integer
            let mutable ct = t[i] as integer
            if 'A' <= cs and cs <= 'Z' {
                cs += 'a' - 'A'
            }
            if 'A' <= ct and ct <= 'Z' {
                ct += 'a' - 'A'
            }
            if cs == '\\' {
                cs = '/'
            }
            if ct == '\\' {
                ct = '/'
            }
            if cs != ct {
                return false
            }
            i += 1
        }
    }
    return i >= s.length() or s[i] == '/' or s[i] == '\\'
}
