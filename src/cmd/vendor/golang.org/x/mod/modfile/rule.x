// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package modfile implements a parser and formatter for go.mod files.
//
// The go.mod syntax is described in
// https://pkg.go.dev/cmd/go/#hdr-The_go_mod_file.
//
// The [Parse] and [ParseLax] functions both parse a go.mod file and return an
// abstract syntax tree. ParseLax ignores unknown statements and may be used to
// parse go.mod files that may have been developed with newer versions of Go.
//
// The [File] struct returned by Parse and ParseLax represent an abstract
// go.mod file. File has several methods like [File.AddNewRequire] and
// [File.DropReplace] that can be used to programmatically edit a file.
//
// The [Format] function formats a File back to a byte slice which can be
// written to a file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/mod/modfile/rule.go
module modfile

import cmp
import errors
import fmt
import path.filepath
import slices
import strconv
import strings
import unicode
import "golang.org/x/mod/internal/lazyregexp"
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/semver"

// A File is the parsed, interpreted form of a go.mod file.
export struct File {
    export module: &Module,
    export go: &Go,
    export toolchain: &Toolchain,
    export godebug: [&Godebug],
    export require: [&Require],
    export exclude: [&Exclude],
    export replace: [&Replace],
    export retract: [&Retract],
    export tool: [&Tool],
    export ignore: [&Ignore],
    export syntax: &FileSyntax,
}

// A Module is the module statement.
export struct Module {
    export mod: module_val::Version,
    export deprecated: string,
    export syntax: &Line,
}

// A Go is the go statement.
export struct Go {
    export version: string,
    export syntax: &Line,
}

// A Toolchain is the toolchain statement.
export struct Toolchain {
    export name: string,
    export syntax: &Line,
}

// A Godebug is a single godebug key=value statement.
export struct Godebug {
    export key: string,
    export value: string,
    export syntax: &Line,
}

// An Exclude is a single exclude statement.
export struct Exclude {
    export mod: module_val::Version,
    export syntax: &Line,
}

// A Replace is a single replace statement.
export struct Replace {
    export old: module_val::Version,
    export new: module_val::Version,
    export syntax: &Line,
}

// A Retract is a single retract statement.
export struct Retract {
    export version_interval: VersionInterval,
    export rationale: string,
    export syntax: &Line,
}

// A Tool is a single tool statement.
export struct Tool {
    export path: string,
    export syntax: &Line,
}

// An Ignore is a single ignore statement.
export struct Ignore {
    export path: string,
    export syntax: &Line,
}

// A VersionInterval represents a range of versions with upper and lower bounds.
// Intervals are closed: both bounds are included. When Low is equal to High,
// the interval may refer to a single version ('v1.2.3') or an interval
// ('[v1.2.3, v1.2.3]'); both have the same representation.
export struct VersionInterval {
    export low: string,
    export high: string,
}

// A Require is a single require statement.
export struct Require {
    export mod: module_val::Version,
    export indirect: boolean,
    export syntax: &Line,
}

function (mutable r: &Require).mark_removed() {
    r.syntax.mark_removed()
    *r = Require {}
}

function (mutable r: &Require).set_version(v: string) {
    r.mod.version = v
    {
        let mutable line = r.syntax
        if line.token.length() > 0 {
            if line.in_block {
                if line.comments.before.length() == 1 and line.comments.before[0].token.length() == 0 {
                    line.comments.before = line.comments.before[..<0]
                }
                if line.token.length() >= 2 {
                    line.token[1] = v
                }
            } else {
                if line.token.length() >= 3 {
                    line.token[2] = v
                }
            }
        }
    }
}

// Require.set_indirect sets line to have (or not have) a "// indirect" comment.
function (mutable r: &Require).set_indirect(indirect: boolean) {
    r.indirect = indirect
    let mutable line = r.syntax
    if is_indirect(line) == indirect {
        return
    }
    if indirect {
        if line.comments.suffix.length() == 0 {
            line.comments.suffix = [Comment { token: "// indirect", suffix: true }]
            return
        }
        let mutable com = &line.comments.suffix[0]
        let text = strings::trim_space(strings::trim_prefix(com.token, slash_slash as string))
        if text == "" {
            com.token = "// indirect"
            return
        }
        com.token = "// indirect; " + text
        return
    }
    let f = strings::trim_space(strings::trim_prefix(line.comments.suffix[0].token, slash_slash as string))
    if f == "indirect" {
        line.comments.suffix = nil
        return
    }
    let mutable com = &line.comments.suffix[0]
    let i = strings::index(com.token, "indirect;")
    com.token = "//" + com.token[i + "indirect;".length()..]
}

// is_indirect reports whether line has a "// indirect" comment,
// meaning it is in go.mod only for its effect on indirect dependencies,
// so that it can be dropped entirely once the effective version of the
// indirect dependency reaches the given minimum version.
function is_indirect(line: &Line) -> boolean {
    if line.comments.suffix.length() == 0 {
        return false
    }
    let f = strings::fields(strings::trim_prefix(line.comments.suffix[0].token, slash_slash as string))
    return (f.length() == 1 and f[0] == "indirect") or (f.length() > 1 and f[0] == "indirect;")
}

export function (mutable f: &File).add_module_stmt(path: string) -> Error {
    if f.syntax == nil {
        f.syntax = &FileSyntax {}
    }
    if f.module == nil {
        f.module = &Module { mod: module_val::Version { path: path }, syntax: f.syntax.add_line(nil, "module", auto_quote(path)) }
    } else {
        f.module.mod.path = path
        f.syntax.update_line(f.module.syntax, "module", auto_quote(path))
    }
    return nil
}

export function (mutable f: &File).add_comment(text: string) {
    if f.syntax == nil {
        f.syntax = &FileSyntax {}
    }
    f.syntax.stmt = f.syntax.stmt.appending(&CommentBlock { comments: Comments { before: [Comment { token: text }] } })
}

export type VersionFixer = (string, string) -> (string, Error)

// errDontFix is returned by a VersionFixer to indicate the version should be
// left alone, even if it's not canonical.
let dont_fix_retract: VersionFixer = function(_: string, vers: string) -> (string, Error) {
    return (vers, nil)
}

// parse parses and returns a go.mod file.
// file is the name of the file, used in positions and errors.
// data is the content of the file.
// fix is an optional function that canonicalizes module versions.
// If fix is nil, all module versions must be canonical (`module_val::canonical_version`
// must return the same string).
export function parse(file: string, data: [byte], fix: VersionFixer) -> (&File, Error) {
    return parse_to_file(file, data, fix, true)
}

// parse_lax is like Parse but ignores unknown statements.
// It is used when parsing go.mod files other than the main module,
// under the theory that most statement types we add in the future will
// only apply in the main module, like exclude and replace,
// and so we get better gradual deployments if old go commands
// simply ignore those statements when found in go.mod files
// in dependencies.
export function parse_lax(file: string, data: [byte], fix: VersionFixer) -> (&File, Error) {
    return parse_to_file(file, data, fix, false)
}

function parse_to_file(file: string, data: [byte], fix: VersionFixer, strict: boolean) -> (&File, Error) {
    let mutable parsed: &File = nil
    _ = parsed
    let mutable err: Error = nil
    let mutable fs: &FileSyntax = nil
    (fs, err) = parse_inner(file, data)
    if err != nil {
        return (nil, err)
    }
    let mutable f = &File { syntax: fs }
    let mutable errs: ErrorList = nil
    defer function() {
        let old_len = errs.length()
        f.fix_retract(fix, &errs)
        if errs.length() > old_len {
            (parsed, err) = (nil, errs)
        }
    }()
    for x in fs.stmt {
        when x is {
            &Line as x => {
                f.add(&errs, nil, x, x.token[0], x.token[1..], fix, strict)
            }
            &LineBlock as x => {
                if x.token.length() > 1 {
                    if strict {
                        errs = errs.appending(ErrorValue { filename: file, pos: x.start, err: fmt::errorf("unknown block type: %s", strings::join(x.token, " ")) })
                    }
                    continue
                }
                when x.token[0] is {
                    "module" | "godebug" | "require" | "exclude" | "replace" | "retract" | "tool" | "ignore" => {
                        for l in x.line {
                            f.add(&errs, x, l, x.token[0], l.token, fix, strict)
                        }
                    }
                    _ => {
                        if strict {
                            errs = errs.appending(ErrorValue { filename: file, pos: x.start, err: fmt::errorf("unknown block type: %s", strings::join(x.token, " ")) })
                        }
                        continue
                    }
                }
            }
        }
    }
    if errs.length() > 0 {
        return (nil, errs)
    }
    return (f, nil)
}

export let mutable go_version_re = lazyregexp::new("^([1-9][0-9]*)\\.(0|[1-9][0-9]*)(\\.(0|[1-9][0-9]*))?([a-z]+[0-9]+)?$")

let mutable lax_go_version_re = lazyregexp::new("^v?(([1-9][0-9]*)\\.(0|[1-9][0-9]*))([^0-9].*)$")

// Toolchains must be named beginning with `go1`,
// like "go1.20.3" or "go1.20.3-gccgo". As a special case, "default" is also permitted.
// Note that this regexp is a much looser condition than go/version.IsValid,
// for forward compatibility.
// (This code has to be work to identify new toolchains even if we tweak the syntax in the future.)
export let mutable toolchain_re = lazyregexp::new("^default$|^go1($|\\.)")

function (mutable f: &File).add(mutable errs: &ErrorList, block: &LineBlock, line: &Line, verb: string, mutable args: [string], fix: VersionFixer, strict: boolean) {
    if not strict {
        when verb is {
            "go" | "module" | "retract" | "require" | "ignore" => {
            }
            _ => {
                return
            }
        }
    }
    let wrap_mod_path_error = function(mod_path: string, err: Error) {
        *errs = (*errs).appending(ErrorValue { filename: f.syntax.name, pos: line.start, mod_path: mod_path, verb: verb, err: err })
    }
    let wrap_error = function(err: Error) {
        *errs = (*errs).appending(ErrorValue { filename: f.syntax.name, pos: line.start, err: err })
    }
    let errorf = function(format: string, args: [any]...) {
        wrap_error(fmt::errorf(format, args...))
    }
    when verb is {
        "go" => {
            if f.go != nil {
                errorf("repeated go statement")
                return
            }
            if args.length() != 1 {
                errorf("go directive expects exactly one argument")
                return
            } else if not go_version_re.match_string(args[0]) {
                let mutable fixed = false
                if not strict {
                    {
                        let m = lax_go_version_re.find_string_submatch(args[0])
                        if m != nil {
                            args[0] = m[1]
                            fixed = true
                        }
                    }
                }
                if not fixed {
                    errorf("invalid go version '%s': must match format 1.23.0", args[0])
                    return
                }
            }
            f.go = &Go { syntax: line }
            f.go.version = args[0]
        }
        "toolchain" => {
            if f.toolchain != nil {
                errorf("repeated toolchain statement")
                return
            }
            if args.length() != 1 {
                errorf("toolchain directive expects exactly one argument")
                return
            } else if not toolchain_re.match_string(args[0]) {
                errorf("invalid toolchain version '%s': must match format go1.23.0 or default", args[0])
                return
            }
            f.toolchain = &Toolchain { syntax: line }
            f.toolchain.name = args[0]
        }
        "module" => {
            if f.module != nil {
                errorf("repeated module statement")
                return
            }
            let deprecated = parse_deprecation(block, line)
            f.module = &Module { syntax: line, deprecated: deprecated }
            if args.length() != 1 {
                errorf("usage: module module/path")
                return
            }
            let (s, err) = parse_string(&args[0])
            if err != nil {
                errorf("invalid quoted string: %v", err)
                return
            }
            f.module.mod = module_val::Version { path: s }
        }
        "godebug" => {
            if args.length() != 1 or strings::contains_any(args[0], "\"`',") {
                errorf("usage: godebug key=value")
                return
            }
            let (key, value, ok) = strings::cut(args[0], "=")
            if not ok {
                errorf("usage: godebug key=value")
                return
            }
            f.godebug = f.godebug.appending(&Godebug { key: key, value: value, syntax: line })
        }
        "require" | "exclude" => {
            if args.length() != 2 {
                errorf("usage: %s module/path v1.2.3", verb)
                return
            }
            let (s, mutable err) = parse_string(&args[0])
            if err != nil {
                errorf("invalid quoted string: %v", err)
                return
            }
            let mutable v: string = ""
            (v, err) = parse_version(verb, s, &args[1], fix)
            if err != nil {
                wrap_error(err)
                return
            }
            let mutable path_major: string = ""
            (path_major, err) = module_path_major(s)
            if err != nil {
                wrap_error(err)
                return
            }
            {
                let err = module_val::check_path_major(v, path_major)
                if err != nil {
                    wrap_mod_path_error(s, err)
                    return
                }
            }
            if verb == "require" {
                f.require = f.require.appending(&Require { mod: module_val::Version { path: s, version: v }, syntax: line, indirect: is_indirect(line) })
            } else {
                f.exclude = f.exclude.appending(&Exclude { mod: module_val::Version { path: s, version: v }, syntax: line })
            }
        }
        "replace" => {
            let (replace, wrappederr) = parse_replace(f.syntax.name, line, verb, args, fix)
            if wrappederr != nil {
                *errs = (*errs).appending(*wrappederr)
                return
            }
            f.replace = f.replace.appending(replace)
        }
        "retract" => {
            let rationale = parse_directive_comment(block, line)
            let (vi, err) = parse_version_interval(verb, "", &args, dont_fix_retract)
            if err != nil {
                if strict {
                    wrap_error(err)
                    return
                } else {
                    return
                }
            }
            if args.length() > 0 and strict {
                errorf("unexpected token after version: %q", args[0])
                return
            }
            let retract = &Retract { version_interval: vi, rationale: rationale, syntax: line }
            f.retract = f.retract.appending(retract)
        }
        "tool" => {
            if args.length() != 1 {
                errorf("tool directive expects exactly one argument")
                return
            }
            let (s, err) = parse_string(&args[0])
            if err != nil {
                errorf("invalid quoted string: %v", err)
                return
            }
            f.tool = f.tool.appending(&Tool { path: s, syntax: line })
        }
        "ignore" => {
            if args.length() != 1 {
                errorf("ignore directive expects exactly one argument")
                return
            }
            let (s, err) = parse_string(&args[0])
            if err != nil {
                errorf("invalid quoted string: %v", err)
                return
            }
            f.ignore = f.ignore.appending(&Ignore { path: s, syntax: line })
        }
        _ => {
            errorf("unknown directive: %s", verb)
        }
    }
}

function parse_replace(filename: string, line: &Line, verb: string, mutable args: [string], fix: VersionFixer) -> (&Replace, &ErrorValue) {
    let wrap_mod_path_error = function(mod_path: string, err: Error) -> &ErrorValue {
        return &ErrorValue { filename: filename, pos: line.start, mod_path: mod_path, verb: verb, err: err }
    }
    let wrap_error = function(err: Error) -> &ErrorValue {
        return &ErrorValue { filename: filename, pos: line.start, err: err }
    }
    let errorf = function(format: string, args: [any]...) -> &ErrorValue {
        return wrap_error(fmt::errorf(format, args...))
    }
    let mutable arrow = 2
    if args.length() >= 2 and args[1] == "=>" {
        arrow = 1
    }
    if args.length() < arrow + 2 or args.length() > arrow + 3 or args[arrow] != "=>" {
        return (nil, errorf("usage: %s module/path [v1.2.3] => other/module v1.4\n\t or %s module/path [v1.2.3] => ../local/directory", verb, verb))
    }
    let (s, mutable err) = parse_string(&args[0])
    if err != nil {
        return (nil, errorf("invalid quoted string: %v", err))
    }
    let mutable path_major: string = ""
    (path_major, err) = module_path_major(s)
    if err != nil {
        return (nil, wrap_mod_path_error(s, err))
    }
    let mutable v: string = ""
    if arrow == 2 {
        (v, err) = parse_version(verb, s, &args[1], fix)
        if err != nil {
            return (nil, wrap_error(err))
        }
        {
            let err = module_val::check_path_major(v, path_major)
            if err != nil {
                return (nil, wrap_mod_path_error(s, err))
            }
        }
    }
    let mutable ns: string = ""
    (ns, err) = parse_string(&args[arrow + 1])
    if err != nil {
        return (nil, errorf("invalid quoted string: %v", err))
    }
    let mutable nv = ""
    if args.length() == arrow + 2 {
        if not is_directory_path(ns) {
            if strings::contains(ns, "@") {
                return (nil, errorf("replacement module must match format 'path version', not 'path@version'"))
            }
            return (nil, errorf("replacement module without version must be directory path (rooted or starting with . or ..)"))
        }
        if filepath::SEPARATOR == '/' and strings::contains(ns, "\\") {
            return (nil, errorf("replacement directory appears to be Windows path (on a non-windows system)"))
        }
    }
    if args.length() == arrow + 3 {
        (nv, err) = parse_version(verb, ns, &args[arrow + 2], fix)
        if err != nil {
            return (nil, wrap_error(err))
        }
        if is_directory_path(ns) {
            return (nil, errorf("replacement module directory path %q cannot have version", ns))
        }
    }
    return (&Replace { old: module_val::Version { path: s, version: v }, new: module_val::Version { path: ns, version: nv }, syntax: line }, nil)
}

// File.fix_retract applies fix to each retract directive in f, appending any errors
// to errs.
// Most versions are fixed as we parse the file, but for retract directives,
// the relevant module path is the one specified with the module directive,
// and that might appear at the end of the file (or not at all).
function (f: &File).fix_retract(fix: VersionFixer, mutable errs: &ErrorList) {
    if fix == nil {
        return
    }
    let mutable path = ""
    if f.module != nil {
        path = f.module.mod.path
    }
    let mutable r: &Retract = nil
    let wrap_error = function(err: Error) {
        *errs = (*errs).appending(ErrorValue { filename: f.syntax.name, pos: r.syntax.start, err: err })
    }
    for _range_v in f.retract {
        r = _range_v
        if path == "" {
            wrap_error(errors::new("no module directive found, so retract cannot be used"))
            return
        }
        let mutable args = r.syntax.token
        if args[0] == "retract" {
            args = args[1..]
        }
        let (vi, err) = parse_version_interval("retract", path, &args, fix)
        if err != nil {
            wrap_error(err)
        }
        r.version_interval = vi
    }
}

function (mutable f: &WorkFile).add(mutable errs: &ErrorList, line: &Line, verb: string, mutable args: [string], fix: VersionFixer) {
    let wrap_error = function(err: Error) {
        *errs = (*errs).appending(ErrorValue { filename: f.syntax.name, pos: line.start, err: err })
    }
    let errorf = function(format: string, args: [any]...) {
        wrap_error(fmt::errorf(format, args...))
    }
    when verb is {
        "go" => {
            if f.go != nil {
                errorf("repeated go statement")
                return
            }
            if args.length() != 1 {
                errorf("go directive expects exactly one argument")
                return
            } else if not go_version_re.match_string(args[0]) {
                errorf("invalid go version '%s': must match format 1.23.0", args[0])
                return
            }
            f.go = &Go { syntax: line }
            f.go.version = args[0]
        }
        "toolchain" => {
            if f.toolchain != nil {
                errorf("repeated toolchain statement")
                return
            }
            if args.length() != 1 {
                errorf("toolchain directive expects exactly one argument")
                return
            } else if not toolchain_re.match_string(args[0]) {
                errorf("invalid toolchain version '%s': must match format go1.23.0 or default", args[0])
                return
            }
            f.toolchain = &Toolchain { syntax: line }
            f.toolchain.name = args[0]
        }
        "godebug" => {
            if args.length() != 1 or strings::contains_any(args[0], "\"`',") {
                errorf("usage: godebug key=value")
                return
            }
            let (key, value, ok) = strings::cut(args[0], "=")
            if not ok {
                errorf("usage: godebug key=value")
                return
            }
            f.godebug = f.godebug.appending(&Godebug { key: key, value: value, syntax: line })
        }
        "use" => {
            if args.length() != 1 {
                errorf("usage: %s local/dir", verb)
                return
            }
            let (s, err) = parse_string(&args[0])
            if err != nil {
                errorf("invalid quoted string: %v", err)
                return
            }
            f.use = f.use.appending(&Use { path: s, syntax: line })
        }
        "replace" => {
            let (replace, wrappederr) = parse_replace(f.syntax.name, line, verb, args, fix)
            if wrappederr != nil {
                *errs = (*errs).appending(*wrappederr)
                return
            }
            f.replace = f.replace.appending(replace)
        }
        _ => {
            errorf("unknown directive: %s", verb)
        }
    }
}

// is_directory_path reports whether the given path should be interpreted as a directory path.
// Just like on the go command line, relative paths starting with a '.' or '..' path component
// and rooted paths are directory paths; the rest are module paths.
export function is_directory_path(ns: string) -> boolean {
    return ns == "." or strings::has_prefix(ns, "./") or strings::has_prefix(ns, ".\\") or ns == ".." or strings::has_prefix(ns, "../") or strings::has_prefix(ns, "..\\") or strings::has_prefix(ns, "/") or strings::has_prefix(ns, "\\") or (ns.length() >= 2 and (('A' <= ns[0] and ns[0] <= 'Z') or ('a' <= ns[0] and ns[0] <= 'z')) and ns[1] == ':')
}

// must_quote reports whether s must be quoted in order to appear as
// a single token in a go.mod line.
export function must_quote(s: string) -> boolean {
    for r in s {
        when r is {
            ' ' | '"' | '\'' | '`' => {
                return true
            }
            '(' | ')' | '[' | ']' | '{' | '}' | ',' => {
                if s.length() > 1 {
                    return true
                }
            }
            _ => {
                if not unicode::is_print(r) {
                    return true
                }
            }
        }
    }
    return s == "" or strings::contains(s, "//") or strings::contains(s, "/*")
}

// auto_quote returns s or, if quoting is required for s to appear in a go.mod,
// the quotation of s.
export function auto_quote(s: string) -> string {
    if must_quote(s) {
        return strconv::quote(s)
    }
    return s
}

function parse_version_interval(verb: string, path: string, mutable args: &[string], fix: VersionFixer) -> (VersionInterval, Error) {
    let mutable toks = *args
    if toks.length() == 0 or toks[0] == "(" {
        return (VersionInterval {}, fmt::errorf("expected '[' or version"))
    }
    if toks[0] != "[" {
        let (v, err) = parse_version(verb, path, &toks[0], fix)
        if err != nil {
            return (VersionInterval {}, err)
        }
        *args = toks[1..]
        return (VersionInterval { low: v, high: v }, nil)
    }
    toks = toks[1..]
    if toks.length() == 0 {
        return (VersionInterval {}, fmt::errorf("expected version after '['"))
    }
    let (low, mutable err) = parse_version(verb, path, &toks[0], fix)
    if err != nil {
        return (VersionInterval {}, err)
    }
    toks = toks[1..]
    if toks.length() == 0 or toks[0] != "," {
        return (VersionInterval {}, fmt::errorf("expected ',' after version"))
    }
    toks = toks[1..]
    if toks.length() == 0 {
        return (VersionInterval {}, fmt::errorf("expected version after ','"))
    }
    let mutable high: string = ""
    (high, err) = parse_version(verb, path, &toks[0], fix)
    if err != nil {
        return (VersionInterval {}, err)
    }
    toks = toks[1..]
    if toks.length() == 0 or toks[0] != "]" {
        return (VersionInterval {}, fmt::errorf("expected ']' after version"))
    }
    toks = toks[1..]
    *args = toks
    return (VersionInterval { low: low, high: high }, nil)
}

function parse_string(mutable s: &string) -> (string, Error) {
    let mutable t = *s
    if strings::has_prefix(t, "\"") {
        let mutable err: Error = nil
        {
            (t, err) = strconv::unquote(t)
            if err != nil {
                return ("", err)
            }
        }
    } else if strings::contains_any(t, "\"'`") {
        return ("", fmt::errorf("unquoted string cannot contain quote"))
    }
    *s = auto_quote(t)
    return (t, nil)
}

let mutable deprecated_re = lazyregexp::new("(?s)(?:^|\\n\\n)Deprecated: *(.*?)(?:$|\\n\\n)")

// parse_deprecation extracts the text of comments on a "module" directive and
// extracts a deprecation message from that.
// A deprecation message is contained in a paragraph within a block of comments
// that starts with "Deprecated:" (case sensitive). The message runs until the
// end of the paragraph and does not include the "Deprecated:" prefix. If the
// comment block has multiple paragraphs that start with "Deprecated:",
// parseDeprecation returns the message from the first.
function parse_deprecation(block: &LineBlock, line: &Line) -> string {
    let text = parse_directive_comment(block, line)
    let m = deprecated_re.find_string_submatch(text)
    if m == nil {
        return ""
    }
    return m[1]
}

// parse_directive_comment extracts the text of comments on a directive.
// If the directive's line does not have comments and is part of a block that
// does have comments, the block's comments are used.
function parse_directive_comment(mutable block: &LineBlock, mutable line: &Line) -> string {
    let mutable comments = line.comments.comment()
    if block != nil and comments.before.length() == 0 and comments.suffix.length() == 0 {
        comments = block.comments.comment()
    }
    let groups: [[Comment]] = [comments.before, comments.suffix]
    let mutable lines: [string] = nil
    for g in groups {
        for c in g {
            if not strings::has_prefix(c.token, "//") {
                continue
            }
            lines = lines.appending(strings::trim_space(strings::trim_prefix(c.token, "//")))
        }
    }
    return strings::join(lines, "\n")
}

export type ErrorList = [ErrorValue]

export function (e: ErrorList).error() -> string {
    let mutable err_strs = ([string])::with_length(e.length())
    for (i, err) in e {
        err_strs[i] = err.error()
    }
    return strings::join(err_strs, "\n")
}

export struct ErrorValue {
    export filename: string,
    export pos: Position,
    export verb: string,
    export mod_path: string,
    export err: Error,
}

export function (e: &ErrorValue).error() -> string {
    let mutable pos: string = ""
    if e.pos.line_rune > 1 {
        pos = fmt::sprintf("%s:%d:%d: ", e.filename, e.pos.line, e.pos.line_rune)
    } else if e.pos.line > 0 {
        pos = fmt::sprintf("%s:%d: ", e.filename, e.pos.line)
    } else if e.filename != "" {
        pos = fmt::sprintf("%s: ", e.filename)
    }
    let mutable directive: string = ""
    if e.mod_path != "" {
        directive = fmt::sprintf("%s %s: ", e.verb, e.mod_path)
    } else if e.verb != "" {
        directive = fmt::sprintf("%s: ", e.verb)
    }
    return pos + directive + e.err.error()
}

export function (e: &ErrorValue).unwrap() -> Error {
    return e.err
}

function parse_version(verb: string, path: string, mutable s: &string, fix: VersionFixer) -> (string, Error) {
    let (mutable t, err) = parse_string(s)
    if err != nil {
        return ("", &ErrorValue { verb: verb, mod_path: path, err: &module_val::InvalidVersionError { version: *s, err: err } })
    }
    if fix != nil {
        let (fixed, err) = fix(path, t)
        if err != nil {
            {
                let (err, ok) = try_as<&module_val::ModuleError>(err)
                if ok {
                    return ("", &ErrorValue { verb: verb, mod_path: path, err: err.err })
                }
            }
            return ("", err)
        }
        t = fixed
    } else {
        let cv = module_val::canonical_version(t)
        if cv == "" {
            return ("", &ErrorValue { verb: verb, mod_path: path, err: &module_val::InvalidVersionError { version: t, err: errors::new("must be of the form v1.2.3") } })
        }
        t = cv
    }
    *s = t
    return (*s, nil)
}

function module_path_major(path: string) -> (string, Error) {
    let (_, major, ok) = module_val::split_path_version(path)
    if not ok {
        return ("", fmt::errorf("invalid module path"))
    }
    return (major, nil)
}

export function (f: &File).format() -> ([byte], Error) {
    return (format(f.syntax), nil)
}

// File.cleanup cleans up the file f after any edit operations.
// To avoid quadratic behavior, modifications like `File.drop_require`
// clear the entry but do not remove it from the slice.
// Cleanup cleans out all the cleared entries.
export function (mutable f: &File).cleanup() {
    let mutable w = 0
    for g in f.godebug {
        if g.key != "" {
            f.godebug[w] = g
            w += 1
        }
    }
    f.godebug = f.godebug[..<w]
    w = 0
    for r in f.require {
        if r.mod.path != "" {
            f.require[w] = r
            w += 1
        }
    }
    f.require = f.require[..<w]
    w = 0
    for x in f.exclude {
        if x.mod.path != "" {
            f.exclude[w] = x
            w += 1
        }
    }
    f.exclude = f.exclude[..<w]
    w = 0
    for r in f.replace {
        if r.old.path != "" {
            f.replace[w] = r
            w += 1
        }
    }
    f.replace = f.replace[..<w]
    w = 0
    for r in f.retract {
        if r.version_interval.low != "" or r.version_interval.high != "" {
            f.retract[w] = r
            w += 1
        }
    }
    f.retract = f.retract[..<w]
    f.syntax.cleanup()
}

export function (mutable f: &File).add_go_stmt(version: string) -> Error {
    if not go_version_re.match_string(version) {
        return fmt::errorf("invalid language version %q", version)
    }
    if f.go == nil {
        let mutable hint: Expr = nil
        if f.module != nil and f.module.syntax != nil {
            hint = f.module.syntax
        } else if f.syntax == nil {
            f.syntax = &FileSyntax {}
        }
        f.go = &Go { version: version, syntax: f.syntax.add_line(hint, "go", version) }
    } else {
        f.go.version = version
        f.syntax.update_line(f.go.syntax, "go", version)
    }
    return nil
}

// File.drop_go_stmt deletes the go statement from the file.
export function (mutable f: &File).drop_go_stmt() {
    if f.go != nil {
        f.go.syntax.mark_removed()
        f.go = nil
    }
}

// File.drop_toolchain_stmt deletes the toolchain statement from the file.
export function (mutable f: &File).drop_toolchain_stmt() {
    if f.toolchain != nil {
        f.toolchain.syntax.mark_removed()
        f.toolchain = nil
    }
}

export function (mutable f: &File).add_toolchain_stmt(name: string) -> Error {
    if not toolchain_re.match_string(name) {
        return fmt::errorf("invalid toolchain name %q", name)
    }
    if f.toolchain == nil {
        let mutable hint: Expr = nil
        if f.go != nil and f.go.syntax != nil {
            hint = f.go.syntax
        } else if f.module != nil and f.module.syntax != nil {
            hint = f.module.syntax
        }
        f.toolchain = &Toolchain { name: name, syntax: f.syntax.add_line(hint, "toolchain", name) }
    } else {
        f.toolchain.name = name
        f.syntax.update_line(f.toolchain.syntax, "toolchain", name)
    }
    return nil
}

// File.add_godebug sets the first godebug line for key to value,
// preserving any existing comments for that line and removing all
// other godebug lines for key.
// If no line currently exists for key, AddGodebug adds a new line
// at the end of the last godebug block.
export function (mutable f: &File).add_godebug(key: string, value: string) -> Error {
    let mutable need = true
    for g in f.godebug {
        if g.key == key {
            if need {
                g.value = value
                f.syntax.update_line(g.syntax, "godebug", key + "=" + value)
                need = false
            } else {
                g.syntax.mark_removed()
                *g = Godebug {}
            }
        }
    }
    if need {
        f.add_new_godebug(key, value)
    }
    return nil
}

// File.add_new_godebug adds a new godebug key=value line at the end
// of the last godebug block, regardless of any existing godebug lines for key.
function (mutable f: &File).add_new_godebug(key: string, value: string) {
    let line = f.syntax.add_line(nil, "godebug", key + "=" + value)
    let g = &Godebug { key: key, value: value, syntax: line }
    f.godebug = f.godebug.appending(g)
}

// File.add_require sets the first require line for path to version vers,
// preserving any existing comments for that line and removing all
// other lines for path.
// If no line currently exists for path, AddRequire adds a new line
// at the end of the last require block.
export function (mutable f: &File).add_require(path: string, vers: string) -> Error {
    let mutable need = true
    for r in f.require {
        if r.mod.path == path {
            if need {
                r.mod.version = vers
                f.syntax.update_line(r.syntax, "require", auto_quote(path), vers)
                need = false
            } else {
                r.syntax.mark_removed()
                *r = Require {}
            }
        }
    }
    if need {
        f.add_new_require(path, vers, false)
    }
    return nil
}

// File.add_new_require adds a new require line for path at version vers at the end of
// the last require block, regardless of any existing require lines for path.
export function (mutable f: &File).add_new_require(path: string, vers: string, indirect: boolean) {
    let line = f.syntax.add_line(nil, "require", auto_quote(path), vers)
    let mutable r = &Require { mod: module_val::Version { path: path, version: vers }, syntax: line }
    r.set_indirect(indirect)
    f.require = f.require.appending(r)
}

// File.set_require updates the requirements of f to contain exactly req, preserving
// the existing block structure and line comment contents (except for 'indirect'
// markings) for the first requirement on each named module path.
// The Syntax field is ignored for the requirements in req.
// Any requirements not already present in the file are added to the block
// containing the last require line.
// The requirements in req must specify at most one distinct version for each
// module path.
// If any existing requirements may be removed, the caller should call
// `File.cleanup` after all edits are complete.
export function (mutable f: &File).set_require(req: [&Require]) {
    struct Elem {
        version: string,
        indirect: boolean,
    }
    let mutable need = ({string: Elem})::new()
    for r in req {
        {
            let (prev, dup) = need[r.mod.path]
            if dup and prev.version != r.mod.version {
                panic(fmt::errorf("SetRequire called with conflicting versions for path %s (%s and %s)", r.mod.path, prev.version, r.mod.version))
            }
        }
        need[r.mod.path] = Elem { version: r.mod.version, indirect: r.indirect }
    }
    for r in f.require {
        let (e, ok) = need[r.mod.path]
        if ok {
            r.set_version(e.version)
            r.set_indirect(e.indirect)
        } else {
            r.mark_removed()
        }
        need.remove(r.mod.path)
    }
    for (path, e) in need {
        f.add_new_require(path, e.version, e.indirect)
    }
    f.sort_blocks()
}

// File.set_require_separate_indirect updates the requirements of f to contain the given
// requirements. Comment contents (except for 'indirect' markings) are retained
// from the first existing requirement for each module path. Like SetRequire,
// SetRequireSeparateIndirect adds requirements for new paths in req,
// updates the version and "// indirect" comment on existing requirements,
// and deletes requirements on paths not in req. Existing duplicate requirements
// are deleted.
// As its name suggests, SetRequireSeparateIndirect puts direct and indirect
// requirements into two separate blocks, one containing only direct
// requirements, and the other containing only indirect requirements.
// SetRequireSeparateIndirect may move requirements between these two blocks
// when their indirect markings change. However, SetRequireSeparateIndirect
// won't move requirements from other blocks, especially blocks with comments.
// If the file initially has one uncommented block of requirements,
// SetRequireSeparateIndirect will split it into a direct-only and indirect-only
// block. This aids in the transition to separate blocks.
export function (mutable f: &File).set_require_separate_indirect(req: [&Require]) {
    f.set_require_separate_indirect_inner(req, false)
}

// File.set_require_at_most_two is like SetRequireSeparateIndirect but it aggressively
// consolidates all requirements into at most two blocks (one direct, one indirect).
// It ignores existing blocks and comments when deciding where to place requirements.
export function (mutable f: &File).set_require_at_most_two(req: [&Require]) {
    f.set_require_separate_indirect_inner(req, true)
}

function (mutable f: &File).set_require_separate_indirect_inner(req: [&Require], simplify: boolean) {
    let has_comments = function(c: Comments) -> boolean {
        return c.before.length() > 0 or c.after.length() > 0 or c.suffix.length() > 1 or (c.suffix.length() == 1 and strings::trim_space(strings::trim_prefix(c.suffix[0].token, slash_slash as string)) != "indirect")
    }
    let move_req = function(mutable r: &Require, mutable block: &LineBlock) {
        let mutable line: &Line = nil
        if r.syntax == nil {
            line = &Line { token: [auto_quote(r.mod.path), r.mod.version] }
            r.syntax = line
            if r.indirect {
                r.set_indirect(true)
            }
        } else {
            line = &Line {}
            *line = *r.syntax
            if not line.in_block and line.token.length() > 0 and line.token[0] == "require" {
                line.token = line.token[1..]
            }
            r.syntax.token = nil
            r.syntax = line
        }
        line.in_block = true
        block.line = block.line.appending(line)
    }
    let mutable need = ({string: &Require})::new()
    for r in req {
        need[r.mod.path] = r
    }
    let mutable line_indirect = ({&Line: boolean})::new()
    for r in f.require {
        {
            let n = need[r.mod.path]
            if n != nil {
                line_indirect[r.syntax] = n.indirect
            }
        }
    }
    let mutable last_direct_index = -1
    let mutable last_indirect_index = -1
    let mutable last_require_index = -1
    let mutable require_line_or_block_count = 0
    let mutable line_to_block = ({&Line: &LineBlock})::new()
    let mutable direct_block_comments: [Comment] = nil
    let mutable indirect_block_comments: [Comment] = nil
    for (i, stmt) in f.syntax.stmt {
        when stmt is {
            &Line as stmt => {
                if stmt.token.length() == 0 or stmt.token[0] != "require" {
                    continue
                }
                last_require_index = i
                require_line_or_block_count += 1
                if not has_comments(stmt.comments) {
                    if is_indirect(stmt) {
                        last_indirect_index = i
                    } else {
                        last_direct_index = i
                    }
                }
            }
            &LineBlock as stmt => {
                if stmt.token.length() == 0 or stmt.token[0] != "require" {
                    continue
                }
                last_require_index = i
                require_line_or_block_count += 1
                let mutable all_direct = stmt.line.length() > 0 and not has_comments(stmt.comments)
                let mutable all_indirect = stmt.line.length() > 0 and not has_comments(stmt.comments)
                for line in stmt.line {
                    line_to_block[line] = stmt
                    if has_comments(line.comments) {
                        all_direct = false
                        all_indirect = false
                    } else if is_indirect(line) {
                        all_direct = false
                    } else {
                        all_indirect = false
                    }
                }
                if all_direct {
                    last_direct_index = i
                }
                if all_indirect {
                    last_indirect_index = i
                }
                if simplify {
                    let mutable any_direct = false
                    for line in stmt.line {
                        {
                            let (ind, ok) = line_indirect[line]
                            if ok and not ind {
                                any_direct = true
                                break
                            }
                        }
                    }
                    let mutable target = &direct_block_comments
                    if not any_direct and stmt.line.length() > 0 {
                        target = &indirect_block_comments
                    }
                    if (*target).length() > 0 and stmt.comments.before.length() > 0 {
                        *target = (*target).appending(Comment { token: "//" })
                    }
                    *target = (*target).extend(stmt.comments.before)
                    stmt.comments.before = nil
                }
            }
        }
    }
    let one_flat_uncommented_block = require_line_or_block_count == 1 and not has_comments(*f.syntax.stmt[last_require_index].comment())
    let insert_block = function(i: integer) -> &LineBlock {
        let block = &LineBlock { token: ["require"] }
        f.syntax.stmt = f.syntax.stmt.appending(nil)
        f.syntax.stmt[i + 1..].copy_from(f.syntax.stmt[i..])
        f.syntax.stmt[i] = block
        return block
    }
    let ensure_block = function(i: integer) -> &LineBlock {
        {
            let stmt = f.syntax.stmt[i]
            when stmt is {
                &LineBlock as stmt => {
                    return stmt
                }
                &Line as stmt => {
                    let block = &LineBlock { token: ["require"], line: [stmt] }
                    stmt.token = stmt.token[1..]
                    stmt.in_block = true
                    f.syntax.stmt[i] = block
                    return block
                }
                _ => {
                    panic(fmt::sprintf("unexpected statement: %v", stmt))
                }
            }
        }
    }
    let mutable last_direct_block: &LineBlock = nil
    if last_direct_index < 0 {
        if last_indirect_index >= 0 {
            last_direct_index = last_indirect_index
            last_indirect_index += 1
        } else if last_require_index >= 0 {
            last_direct_index = last_require_index + 1
        } else {
            last_direct_index = f.syntax.stmt.length()
        }
        last_direct_block = insert_block(last_direct_index)
    } else {
        last_direct_block = ensure_block(last_direct_index)
    }
    let mutable last_indirect_block: &LineBlock = nil
    if last_indirect_index < 0 {
        last_indirect_index = last_direct_index + 1
        last_indirect_block = insert_block(last_indirect_index)
    } else {
        last_indirect_block = ensure_block(last_indirect_index)
    }
    if simplify {
        if direct_block_comments.length() > 0 {
            last_direct_block.comments.before = last_direct_block.comments.before.extend(direct_block_comments)
        }
        if indirect_block_comments.length() > 0 {
            last_indirect_block.comments.before = last_indirect_block.comments.before.extend(indirect_block_comments)
        }
    }
    let mutable have = ({string: &Require})::new()
    for r in f.require {
        let path = r.mod.path
        if need[path] == nil or have[path] != nil {
            r.mark_removed()
            continue
        }
        have[r.mod.path] = r
        r.set_version(need[path].mod.version)
        r.set_indirect(need[path].indirect)
        if need[path].indirect and (simplify or one_flat_uncommented_block or line_to_block[r.syntax] == last_direct_block) {
            move_req(r, last_indirect_block)
        } else if not need[path].indirect and (simplify or one_flat_uncommented_block or line_to_block[r.syntax] == last_indirect_block) {
            move_req(r, last_direct_block)
        }
    }
    for (path, r) in need {
        if have[path] == nil {
            if r.indirect {
                move_req(r, last_indirect_block)
            } else {
                move_req(r, last_direct_block)
            }
            f.require = f.require.appending(r)
        }
    }
    f.sort_blocks()
}

export function (f: &File).drop_godebug(key: string) -> Error {
    for g in f.godebug {
        if g.key == key {
            g.syntax.mark_removed()
            *g = Godebug {}
        }
    }
    return nil
}

export function (f: &File).drop_require(path: string) -> Error {
    for r in f.require {
        if r.mod.path == path {
            r.syntax.mark_removed()
            *r = Require {}
        }
    }
    return nil
}

// File.add_exclude adds a exclude statement to the mod file. Errors if the provided
// version is not a canonical version string
export function (mutable f: &File).add_exclude(path: string, vers: string) -> Error {
    {
        let err = check_canonical_version(path, vers)
        if err != nil {
            return err
        }
    }
    let mutable hint: &Line = nil
    for x in f.exclude {
        if x.mod.path == path and x.mod.version == vers {
            return nil
        }
        if x.mod.path == path {
            hint = x.syntax
        }
    }
    f.exclude = f.exclude.appending(&Exclude { mod: module_val::Version { path: path, version: vers }, syntax: f.syntax.add_line(hint, "exclude", auto_quote(path), vers) })
    return nil
}

export function (f: &File).drop_exclude(path: string, vers: string) -> Error {
    for x in f.exclude {
        if x.mod.path == path and x.mod.version == vers {
            x.syntax.mark_removed()
            *x = Exclude {}
        }
    }
    return nil
}

export function (mutable f: &File).add_replace(old_path: string, old_vers: string, new_path: string, new_vers: string) -> Error {
    return add_replace(f.syntax, &f.replace, old_path, old_vers, new_path, new_vers)
}

function add_replace(mutable syntax: &FileSyntax, mutable replace: &[&Replace], old_path: string, old_vers: string, new_path: string, new_vers: string) -> Error {
    let mutable need = true
    let old = module_val::Version { path: old_path, version: old_vers }
    let new = module_val::Version { path: new_path, version: new_vers }
    let mutable tokens = ["replace", auto_quote(old_path)]
    if old_vers != "" {
        tokens = tokens.appending(old_vers)
    }
    tokens = tokens.appending_all(["=>", auto_quote(new_path)])
    if new_vers != "" {
        tokens = tokens.appending(new_vers)
    }
    let mutable hint: &Line = nil
    for r in *replace {
        if r.old.path == old_path and (old_vers == "" or r.old.version == old_vers) {
            if need {
                r.new = new
                syntax.update_line(r.syntax, tokens...)
                need = false
                continue
            }
            r.syntax.mark_removed()
            *r = Replace {}
        }
        if r.old.path == old_path {
            hint = r.syntax
        }
    }
    if need {
        *replace = (*replace).appending(&Replace { old: old, new: new, syntax: syntax.add_line(hint, tokens...) })
    }
    return nil
}

export function (f: &File).drop_replace(old_path: string, old_vers: string) -> Error {
    for r in f.replace {
        if r.old.path == old_path and r.old.version == old_vers {
            r.syntax.mark_removed()
            *r = Replace {}
        }
    }
    return nil
}

// File.add_retract adds a retract statement to the mod file. Errors if the provided
// version interval does not consist of canonical version strings
export function (mutable f: &File).add_retract(vi: VersionInterval, rationale: string) -> Error {
    let mutable path: string = ""
    if f.module != nil {
        path = f.module.mod.path
    }
    {
        let err = check_canonical_version(path, vi.high)
        if err != nil {
            return err
        }
    }
    {
        let err = check_canonical_version(path, vi.low)
        if err != nil {
            return err
        }
    }
    let mutable r = &Retract { version_interval: vi }
    if vi.low == vi.high {
        r.syntax = f.syntax.add_line(nil, "retract", auto_quote(vi.low))
    } else {
        r.syntax = f.syntax.add_line(nil, "retract", "[", auto_quote(vi.low), ",", auto_quote(vi.high), "]")
    }
    if rationale != "" {
        for line in strings::split_seq(rationale, "\n") {
            let com = Comment { token: "// " + line }
            r.syntax.comments.comment().before = r.syntax.comments.comment().before.appending(com)
        }
    }
    return nil
}

export function (f: &File).drop_retract(vi: VersionInterval) -> Error {
    for r in f.retract {
        if r.version_interval == vi {
            r.syntax.mark_removed()
            *r = Retract {}
        }
    }
    return nil
}

// File.add_tool adds a new tool directive with the given path.
// It does nothing if the tool line already exists.
export function (mutable f: &File).add_tool(path: string) -> Error {
    for t in f.tool {
        if t.path == path {
            return nil
        }
    }
    f.tool = f.tool.appending(&Tool { path: path, syntax: f.syntax.add_line(nil, "tool", path) })
    f.sort_blocks()
    return nil
}

// RemoveTool removes a tool directive with the given path.
// It does nothing if no such tool directive exists.
export function (f: &File).drop_tool(path: string) -> Error {
    for t in f.tool {
        if t.path == path {
            t.syntax.mark_removed()
            *t = Tool {}
        }
    }
    return nil
}

// File.add_ignore adds a new ignore directive with the given path.
// It does nothing if the ignore line already exists.
export function (mutable f: &File).add_ignore(path: string) -> Error {
    for t in f.ignore {
        if t.path == path {
            return nil
        }
    }
    f.ignore = f.ignore.appending(&Ignore { path: path, syntax: f.syntax.add_line(nil, "ignore", path) })
    f.sort_blocks()
    return nil
}

// File.drop_ignore removes a ignore directive with the given path.
// It does nothing if no such ignore directive exists.
export function (f: &File).drop_ignore(path: string) -> Error {
    for t in f.ignore {
        if t.path == path {
            t.syntax.mark_removed()
            *t = Ignore {}
        }
    }
    return nil
}

export function (mutable f: &File).sort_blocks() {
    f.remove_dups()
    // SEMANTIC_SORT_FOR_EXCLUDE_VERSION_V is the Go version (plus leading "v") at which
    // lines in exclude blocks start to use semantic sort instead of lexicographic sort.
    // See go.dev/issue/60028.
    const SEMANTIC_SORT_FOR_EXCLUDE_VERSION_V = "v1.21"
    let use_semantic_sort_for_exclude = f.go != nil and semver::compare("v" + f.go.version, SEMANTIC_SORT_FOR_EXCLUDE_VERSION_V) >= 0
    for stmt in f.syntax.stmt {
        let (block, ok) = try_as<&LineBlock>(stmt)
        if not ok {
            continue
        }
        let mutable less = compare_line
        if block.token[0] == "exclude" and use_semantic_sort_for_exclude {
            less = compare_line_exclude
        } else if block.token[0] == "retract" {
            less = compare_line_retract
        }
        slices::sort_stable_func(block.line, less)
    }
}

// File.remove_dups removes duplicate exclude, replace and tool directives.
// Earlier exclude and tool directives take priority.
// Later replace directives take priority.
// require directives are not de-duplicated. That's left up to higher-level
// logic (MVS).
// retract directives are not de-duplicated since comments are
// meaningful, and versions may be retracted multiple times.
function (mutable f: &File).remove_dups() {
    remove_dups(f.syntax, &f.exclude, &f.replace, &f.tool, &f.ignore)
}

function remove_dups(mutable syntax: &FileSyntax, mutable exclude: &[&Exclude], mutable replace: &[&Replace], mutable tool: &[&Tool], mutable ignore: &[&Ignore]) {
    let mutable kill = ({&Line: boolean})::new()
    if exclude != nil {
        let mutable have_exclude = ({module_val::Version: boolean})::new()
        for x in *exclude {
            if have_exclude[x.mod] {
                kill[x.syntax] = true
                continue
            }
            have_exclude[x.mod] = true
        }
        let mutable excl: [&Exclude] = nil
        for x in *exclude {
            if not kill[x.syntax] {
                excl = excl.appending(x)
            }
        }
        *exclude = excl
    }
    let mutable have_replace = ({module_val::Version: boolean})::new()
    for (_, x) in slices::backward(*replace) {
        if have_replace[x.old] {
            kill[x.syntax] = true
            continue
        }
        have_replace[x.old] = true
    }
    let mutable repl: [&Replace] = nil
    for x in *replace {
        if not kill[x.syntax] {
            repl = repl.appending(x)
        }
    }
    *replace = repl
    if tool != nil {
        let mutable have_tool = ({string: boolean})::new()
        for t in *tool {
            if have_tool[t.path] {
                kill[t.syntax] = true
                continue
            }
            have_tool[t.path] = true
        }
        let mutable new_tool: [&Tool] = nil
        for t in *tool {
            if not kill[t.syntax] {
                new_tool = new_tool.appending(t)
            }
        }
        *tool = new_tool
    }
    if ignore != nil {
        let mutable have_ignore = ({string: boolean})::new()
        for i in *ignore {
            if have_ignore[i.path] {
                kill[i.syntax] = true
                continue
            }
            have_ignore[i.path] = true
        }
        let mutable new_ignore: [&Ignore] = nil
        for i in *ignore {
            if not kill[i.syntax] {
                new_ignore = new_ignore.appending(i)
            }
        }
        *ignore = new_ignore
    }
    let mutable stmts: [Expr] = nil
    for stmt in syntax.stmt {
        when stmt is {
            &Line as stmt => {
                if kill[stmt] {
                    continue
                }
            }
            &LineBlock as stmt => {
                let mutable lines: [&Line] = nil
                for line in stmt.line {
                    if not kill[line] {
                        lines = lines.appending(line)
                    }
                }
                stmt.line = lines
                if lines.length() == 0 {
                    continue
                }
            }
        }
        stmts = stmts.appending(stmt)
    }
    syntax.stmt = stmts
}

// compare_line compares li and lj. It sorts lexicographically without assigning
// any special meaning to tokens.
function compare_line(li: &Line, lj: &Line) -> integer {
    {
        let mutable k = 0
        while k < li.token.length() and k < lj.token.length() {
            if li.token[k] != lj.token[k] {
                return cmp::compare(li.token[k], lj.token[k])
            }
            k += 1
        }
    }
    return cmp::compare(li.token.length(), lj.token.length())
}

// compare_line_exclude compares li and lj for lines in an "exclude" block.
function compare_line_exclude(li: &Line, lj: &Line) -> integer {
    if li.token.length() != 2 or lj.token.length() != 2 {
        return compare_line(li, lj)
    }
    {
        let pi = li.token[0]
        let pj = lj.token[0]
        if pi != pj {
            return cmp::compare(pi, pj)
        }
    }
    return semver::compare(li.token[1], lj.token[1])
}

// compare_line_retract compares li and lj for lines in a "retract" block.
// It treats each line as a version interval. Single versions are compared as
// if they were intervals with the same low and high version.
// Intervals are sorted in descending order, first by low version, then by
// high version, using `semver::compare`.
function compare_line_retract(li: &Line, lj: &Line) -> integer {
    let interval = function(l: &Line) -> VersionInterval {
        if l.token.length() == 1 {
            return VersionInterval { low: l.token[0], high: l.token[0] }
        } else if l.token.length() == 5 and l.token[0] == "[" and l.token[2] == "," and l.token[4] == "]" {
            return VersionInterval { low: l.token[1], high: l.token[3] }
        } else {
            return VersionInterval {}
        }
    }
    let vii = interval(li)
    let vij = interval(lj)
    {
        let cmp = semver::compare(vii.low, vij.low)
        if cmp != 0 {
            return -cmp
        }
    }
    return -semver::compare(vii.high, vij.high)
}

// check_canonical_version returns a non-nil error if vers is not a canonical
// version string or does not match the major version of path.
// If path is non-empty, the error text suggests a format with a major version
// corresponding to the path.
function check_canonical_version(path: string, vers: string) -> Error {
    let (_, path_major, path_major_ok) = module_val::split_path_version(path)
    if vers == "" or vers != module_val::canonical_version(vers) {
        if path_major == "" {
            return &module_val::InvalidVersionError { version: vers, err: fmt::errorf("must be of the form v1.2.3") }
        }
        return &module_val::InvalidVersionError { version: vers, err: fmt::errorf("must be of the form %s.2.3", module_val::path_major_prefix(path_major)) }
    }
    if path_major_ok {
        {
            let err = module_val::check_path_major(vers, path_major)
            if err != nil {
                if path_major == "" {
                    return &module_val::InvalidVersionError { version: vers, err: fmt::errorf("should be %s+incompatible (or module %s/%v)", vers, path, semver::major(vers)) }
                }
                return err
            }
        }
    }
    return nil
}
