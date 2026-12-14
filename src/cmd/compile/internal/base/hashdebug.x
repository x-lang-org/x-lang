// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/base/hashdebug.go
module base

import bytes
import cmd.internal.obj
import cmd.internal.src
import fmt
import internal.bisect
import io
import os
import path.filepath
import strconv
import strings
import sync

struct HashAndMask {
    hash: uint64,
    mask: uint64,
    name: string,
}

export struct HashDebug {
    mu: sync::Mutex,
    name: string,
    logfile: io::Writer,
    pos_tmp: [src::Pos],
    bytes_tmp: bytes::Buffer,
    matches: [HashAndMask],
    excludes: [HashAndMask],
    bisect: &bisect::Matcher,
    file_suffix_only: boolean,
    inline_suffix_only: boolean,
}

// HashDebug.set_inline_suffix_only controls whether hashing and reporting use the entire
// inline position, or just the most-inline suffix.  Compiler debugging tends
// to want the whole inlining, debugging user problems (loopvarhash, e.g.)
// typically does not need to see the entire inline tree, there is just one
// copy of the source code.
export function (mutable d: &HashDebug).set_inline_suffix_only(b: boolean) -> &HashDebug {
    d.inline_suffix_only = b
    return d
}

// The default compiler-debugging HashDebug, for "-d=gossahash=..."
let mutable hash_debug: &HashDebug = nil

export let mutable convert_hash: &HashDebug = nil

export let mutable fma_hash: &HashDebug = nil

export let mutable loop_var_hash: &HashDebug = nil

export let mutable pgo_hash: &HashDebug = nil

export let mutable literal_alloc_hash: &HashDebug = nil

export let mutable merge_locals_hash: &HashDebug = nil

export let mutable variable_make_hash: &HashDebug = nil

// debug_hash_match_pkg_func reports whether debug variable Gossahash
// 1. is empty (returns true; this is a special more-quickly implemented case of 4 below)
// 2. is "y" or "Y" (returns true)
// 3. is "n" or "N" (returns false)
// 4. does not explicitly exclude the sha1 hash of pkgAndName (see step 6)
// 5. is a suffix of the sha1 hash of pkgAndName (returns true)
// 6. OR
// if the (non-empty) value is in the regular language
// "(-[01]+/)+?([01]+(/[01]+)+?"
// (exclude..)(....include...)
// test the [01]+ exclude substrings, if any suffix-match, return false (4 above)
// test the [01]+ include substrings, if any suffix-match, return true
// The include substrings AFTER the first slash are numbered 0,1, etc and
// are named fmt.Sprintf("%s%d", varname, number)
// As an extra-special case for multiple failure search,
// an excludes-only string ending in a slash (terminated, not separated)
// implicitly specifies the include string "0/1", that is, match everything.
// (Exclude strings are used for automated search for multiple failures.)
// Clause 6 is not really intended for human use and only
// matters for failures that require multiple triggers.
// Otherwise it returns false.
// Unless Flags.Gossahash is empty, when DebugHashMatchPkgFunc returns true the message
// "%s triggered %s\n", varname, pkgAndName
// is printed on the file named in environment variable GSHS_LOGFILE,
// or standard out if that is empty.  "Varname" is either the name of
// the variable or the name of the substring, depending on which matched.
// Typical use:
// 1. you make a change to the compiler, say, adding a new phase
// 2. it is broken in some mystifying way, for example, make.bash builds a broken
// compiler that almost works, but crashes compiling a test in run.bash.
// 3. add this guard to the code, which by default leaves it broken, but does not
// run the broken new code if Flags.Gossahash is non-empty and non-matching:
// if !base.DebugHashMatch(ir.PkgFuncName(fn)) {
// return nil // early exit, do nothing
// }
// 4. rebuild w/o the bad code,
// GOCOMPILEDEBUG=gossahash=n ./all.bash
// to verify that you put the guard in the right place with the right sense of the test.
// 5. use github.com/dr2chase/gossahash to search for the error:
// go install github.com/dr2chase/gossahash@latest
// gossahash -- <the thing that fails>
// for example: GOMAXPROCS=1 gossahash -- ./all.bash
// 6. gossahash should return a single function whose miscompilation
// causes the problem, and you can focus on that.
export function debug_hash_match_pkg_func(pkg: string, fn: string) -> boolean {
    return hash_debug.match_pkg_func(pkg, fn, nil)
}

export function debug_hash_match_pos(pos: src::XPos) -> boolean {
    return hash_debug.match_pos(pos, nil)
}

// has_debug_hash returns true if Flags.Gossahash is non-empty, which
// results in hashDebug being not-nil.  I.e., if !HasDebugHash(),
// there is no need to create the string for hashing and testing.
export function has_debug_hash() -> boolean {
    return hash_debug != nil
}

// TODO: Delete when we switch to bisect-only.
function to_hash_and_mask(mutable s: string, varname: string) -> HashAndMask {
    let mutable l = s.length()
    if l > 64 {
        s = s[l - 64..]
        l = 64
    }
    let m = ~(~(0 as uint64) << l)
    let (h, err) = strconv::parse_uint(s, 2, 64)
    if err != nil {
        fatalf("Could not parse %s (=%s) as a binary number", varname, s)
    }
    return HashAndMask { name: varname, hash: h, mask: m }
}

// new_hash_debug returns a new hash-debug tester for the
// environment variable ev.  If ev is not set, it returns
// nil, allowing a lightweight check for normal-case behavior.
export function new_hash_debug(ev: string, s: string, file: io::Writer) -> &HashDebug {
    if s == "" {
        return nil
    }
    let mutable hd = &HashDebug { name: ev, logfile: file }
    if not strings::contains(s, "/") {
        let (m, err) = bisect::new(s)
        if err != nil {
            fatalf("%s: %v", ev, err)
        }
        hd.bisect = m
        return hd
    }
    let mutable ss = strings::split(s, "/")
    let mutable i = 0
    while ss.length() > 0 {
        let s = ss[0]
        if s.length() == 0 or (s.length() > 0 and s[0] != '-') {
            break
        }
        ss = ss[1..]
        hd.excludes = hd.excludes.appending(to_hash_and_mask(s[1..], fmt::sprintf("%s%d", "HASH_EXCLUDE", i)))
        i += 1
    }
    i = 0
    for s in ss {
        if s == "" {
            if i != 0 or (ss.length() > 1 and ss[1] != "") or ss.length() > 2 {
                fatalf("Empty hash match string for %s should be first (and only) one", ev)
            }
            hd.matches = hd.matches.appending(to_hash_and_mask("0", fmt::sprintf("%s0", ev)))
            hd.matches = hd.matches.appending(to_hash_and_mask("1", fmt::sprintf("%s1", ev)))
            break
        }
        if i == 0 {
            hd.matches = hd.matches.appending(to_hash_and_mask(s, ev))
        } else {
            hd.matches = hd.matches.appending(to_hash_and_mask(s, fmt::sprintf("%s%d", ev, i - 1)))
        }
        i += 1
    }
    return hd
}

// TODO: Delete when we switch to bisect-only.
function (d: &HashDebug).excluded(hash: uint64) -> boolean {
    for m in d.excludes {
        if (m.hash ^ hash) & m.mask == 0 {
            return true
        }
    }
    return false
}

// TODO: Delete when we switch to bisect-only.
function hash_string(mutable hash: uint64) -> string {
    let mutable hstr = ""
    if hash == 0 {
        hstr = "0"
    } else {
        while hash != 0 {
            hstr = (('0' + ((hash & 1) as byte)) as string) + hstr
            hash = hash >> 1
        }
    }
    if hstr.length() > 24 {
        hstr = hstr[hstr.length() - 24..]
    }
    return hstr
}

// TODO: Delete when we switch to bisect-only.
function (mutable d: &HashDebug).match(hash: uint64) -> &HashAndMask {
    for (i, m) in d.matches {
        if (m.hash ^ hash) & m.mask == 0 {
            return &d.matches[i]
        }
    }
    return nil
}

// HashDebug.match_pkg_func returns true if either the variable used to create d is
// unset, or if its value is y, or if it is a suffix of the base-two
// representation of the hash of pkg and fn.  If the variable is not nil,
// then a true result is accompanied by stylized output to d.logfile, which
// is used for automated bug search.
export function (mutable d: &HashDebug).match_pkg_func(pkg: string, fn: string, note: () -> string) -> boolean {
    if d == nil {
        return true
    }
    return d.match_pkg_func_inner(pkg, fn, note)
}

function (mutable d: &HashDebug).match_pkg_func_inner(pkg: string, fn: string, note: () -> string) -> boolean {
    let hash = bisect::hash(pkg, fn)
    return d.match_and_log(hash, function() -> string {
        return pkg + "." + fn
    }, note)
}

// HashDebug.match_pos is similar to MatchPkgFunc, but for hash computation
// it uses the source position including all inlining information instead of
// package name and path.
// Note that the default answer for no environment variable (d == nil)
// is "yes", do the thing.
export function (mutable d: &HashDebug).match_pos(pos: src::XPos, desc: () -> string) -> boolean {
    if d == nil {
        return true
    }
    return d.match_pos_inner(ctxt, pos, desc)
}

function (mutable d: &HashDebug).match_pos_inner(ctxt: &obj::Link, pos: src::XPos, note: () -> string) -> boolean {
    return d.match_pos_with_info_inner(ctxt, pos, nil, note)
}

function (mutable d: &HashDebug).match_pos_with_info_inner(ctxt: &obj::Link, pos: src::XPos, info: any, note: () -> string) -> boolean {
    let mutable hash = d.hash_pos(ctxt, pos)
    if info != nil {
        hash = bisect::hash(hash, info)
    }
    return d.match_and_log(hash, function() -> string {
        let mutable r = d.fmt_pos(ctxt, pos)
        if info != nil {
            r += fmt::sprintf(" (%v)", info)
        }
        return r
    }, note)
}

// HashDebug.match_pos_with_info is similar to MatchPos, but with additional information
// that is included for hash computation, so it can distinguish multiple
// matches on the same source location.
// Note that the default answer for no environment variable (d == nil)
// is "yes", do the thing.
export function (mutable d: &HashDebug).match_pos_with_info(pos: src::XPos, info: any, desc: () -> string) -> boolean {
    if d == nil {
        return true
    }
    return d.match_pos_with_info_inner(ctxt, pos, info, desc)
}

// HashDebug.match_and_log is the core matcher. It reports whether the hash matches the pattern.
// If a report needs to be printed, match prints that report to the log file.
// The text func must be non-nil and should return a user-readable
// representation of what was hashed. The note func may be nil; if non-nil,
// it should return additional information to display to the user when this
// change is selected.
function (mutable d: &HashDebug).match_and_log(hash: uint64, text: () -> string, note: () -> string) -> boolean {
    if d.bisect != nil {
        let enabled = d.bisect.should_enable(hash)
        if d.bisect.should_print(hash) {
            let mutable disabled = ""
            if not enabled {
                disabled = " [DISABLED]"
            }
            let mutable t: string = ""
            if not d.bisect.marker_only() {
                t = text()
                if note != nil {
                    {
                        let n = note()
                        if n != "" {
                            t += ": " + n + disabled
                            disabled = ""
                        }
                    }
                }
            }
            d.log(d.name, hash, strings::trim_space(t + disabled))
        }
        return enabled
    }
    if d.excluded(hash) {
        return false
    }
    {
        let m = d.match(hash)
        if m != nil {
            d.log(m.name, hash, text())
            return true
        }
    }
    return false
}

// HashDebug.short returns the form of file name to use for d.
// The default is the full path, but fileSuffixOnly selects
// just the final path element.
function (d: &HashDebug).short(name: string) -> string {
    if d.file_suffix_only {
        return filepath::base(name)
    }
    return name
}

// HashDebug.hash_pos returns a hash of the position pos, including its entire inline stack.
// If d.inlineSuffixOnly is true, hashPos only considers the innermost (leaf) position on the inline stack.
function (mutable d: &HashDebug).hash_pos(mutable ctxt: &obj::Link, pos: src::XPos) -> uint64 {
    if d.inline_suffix_only {
        let p = ctxt.innermost_pos(pos)
        return bisect::hash(d.short(p.filename()), p.lico.line(), p.lico.col())
    }
    let mutable h = bisect::hash()
    ctxt.all_pos(pos, function(p: src::Pos) {
        h = bisect::hash(h, d.short(p.filename()), p.lico.line(), p.lico.col())
    })
    return h
}

// HashDebug.fmt_pos returns a textual formatting of the position pos, including its entire inline stack.
// If d.inlineSuffixOnly is true, fmtPos only considers the innermost (leaf) position on the inline stack.
function (mutable d: &HashDebug).fmt_pos(mutable ctxt: &obj::Link, pos: src::XPos) -> string {
    let format = function(p: src::Pos) -> string {
        return fmt::sprintf("%s:%d:%d", d.short(p.filename()), p.lico.line(), p.lico.col())
    }
    if d.inline_suffix_only {
        return format(ctxt.innermost_pos(pos))
    }
    let mutable stk: [string] = nil
    ctxt.all_pos(pos, function(p: src::Pos) {
        stk = stk.appending(format(p))
    })
    return strings::join(stk, "; ")
}

// HashDebug.log prints a match with the given hash and textual formatting.
// TODO: Delete varname parameter when we switch to bisect-only.
function (mutable d: &HashDebug).log(varname: string, hash: uint64, text: string) {
    d.mu.lock()
    defer d.mu.unlock()
    let mutable file = d.logfile
    if file == nil {
        {
            let tmpfile = os::getenv("GSHS_LOGFILE")
            if tmpfile != "" {
                let mutable err: Error = nil
                (file, err) = os::open_file(tmpfile, os::O_RDWR | os::O_CREATE | os::O_APPEND, 0o666)
                if err != nil {
                    fatalf("could not open hash-testing logfile %s", tmpfile)
                    return
                }
            }
        }
        if file == nil {
            file = os::stdout
        }
        d.logfile = file
    }
    fmt::fprintf(file, "%s %s\n", text, bisect::marker(hash))
    fmt::fprintf(file, "%s triggered %s %s\n", varname, text, hash_string(hash))
}
