// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/vendor/golang.org/x/mod/modfile/work.x
module modfile

import fmt
import slices
import strings

// A WorkFile is the parsed, interpreted form of a go.work file.
export struct WorkFile {
    export go: &Go,
    export toolchain: &Toolchain,
    export godebug: [&Godebug],
    export use: [&Use],
    export replace: [&Replace],
    export syntax: &FileSyntax,
}

// A Use is a single directory statement.
export struct Use {
    export path: string,
    export module_path: string,
    export syntax: &Line,
}

// parse_work parses and returns a go.work file.
// file is the name of the file, used in positions and errors.
// data is the content of the file.
// fix is an optional function that canonicalizes module versions.
// If fix is nil, all module versions must be canonical (`module_val::canonical_version`
// must return the same string).
export function parse_work(file: string, data: [byte], fix: VersionFixer) -> (&WorkFile, Error) {
    let (fs, err) = parse_inner(file, data)
    if err != nil {
        return (nil, err)
    }
    let mutable f = &WorkFile { syntax: fs }
    let mutable errs: ErrorList = nil
    for x in fs.stmt {
        when x is {
            &Line as x => {
                f.add(&errs, x, x.token[0], x.token[1..], fix)
            }
            &LineBlock as x => {
                if x.token.length() > 1 {
                    errs = errs.appending(ErrorValue { filename: file, pos: x.start, err: fmt::errorf("unknown block type: %s", strings::join(x.token, " ")) })
                    continue
                }
                when x.token[0] is {
                    "godebug" | "use" | "replace" => {
                        for l in x.line {
                            f.add(&errs, l, x.token[0], l.token, fix)
                        }
                    }
                    _ => {
                        errs = errs.appending(ErrorValue { filename: file, pos: x.start, err: fmt::errorf("unknown block type: %s", strings::join(x.token, " ")) })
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

// WorkFile.cleanup cleans up the file f after any edit operations.
// To avoid quadratic behavior, modifications like `WorkFile.drop_require`
// clear the entry but do not remove it from the slice.
// Cleanup cleans out all the cleared entries.
export function (mutable f: &WorkFile).cleanup() {
    let mutable w = 0
    for r in f.use {
        if r.path != "" {
            f.use[w] = r
            w += 1
        }
    }
    f.use = f.use[..<w]
    w = 0
    for r in f.replace {
        if r.old.path != "" {
            f.replace[w] = r
            w += 1
        }
    }
    f.replace = f.replace[..<w]
    f.syntax.cleanup()
}

export function (mutable f: &WorkFile).add_go_stmt(version: string) -> Error {
    if not go_version_re.match_string(version) {
        return fmt::errorf("invalid language version %q", version)
    }
    if f.go == nil {
        let stmt = &Line { token: ["go", version] }
        f.go = &Go { version: version, syntax: stmt }
        let mutable i = 0
        {
            i = 0
            while i < f.syntax.stmt.length() {
                {
                    let (_, ok) = try_as<&CommentBlock>(f.syntax.stmt[i])
                    if not ok {
                        break
                    }
                }
                i += 1
            }
        }
        f.syntax.stmt = f.syntax.stmt[..<i].clip().appending(stmt).extend(f.syntax.stmt[i..])
    } else {
        f.go.version = version
        f.syntax.update_line(f.go.syntax, "go", version)
    }
    return nil
}

export function (mutable f: &WorkFile).add_toolchain_stmt(name: string) -> Error {
    if not toolchain_re.match_string(name) {
        return fmt::errorf("invalid toolchain name %q", name)
    }
    if f.toolchain == nil {
        let stmt = &Line { token: ["toolchain", name] }
        f.toolchain = &Toolchain { name: name, syntax: stmt }
        let mutable i = 0
        {
            i = 0
            while i < f.syntax.stmt.length() {
                {
                    let (line, ok) = try_as<&Line>(f.syntax.stmt[i])
                    if ok and line.token.length() > 0 and (line.token[0] == "go" or line.token[0] == "x") {
                        i += 1
                        jump 'found
                    }
                }
                i += 1
            }
        }
        {
            i = 0
            while i < f.syntax.stmt.length() {
                {
                    let (_, ok) = try_as<&CommentBlock>(f.syntax.stmt[i])
                    if not ok {
                        break
                    }
                }
                i += 1
            }
        }
        label 'found:
        f.syntax.stmt = f.syntax.stmt[..<i].clip().appending(stmt).extend(f.syntax.stmt[i..])
    } else {
        f.toolchain.name = name
        f.syntax.update_line(f.toolchain.syntax, "toolchain", name)
    }
    return nil
}

// WorkFile.drop_go_stmt deletes the go statement from the file.
export function (mutable f: &WorkFile).drop_go_stmt() {
    if f.go != nil {
        f.go.syntax.mark_removed()
        f.go = nil
    }
}

// WorkFile.drop_toolchain_stmt deletes the toolchain statement from the file.
export function (mutable f: &WorkFile).drop_toolchain_stmt() {
    if f.toolchain != nil {
        f.toolchain.syntax.mark_removed()
        f.toolchain = nil
    }
}

// WorkFile.add_godebug sets the first godebug line for key to value,
// preserving any existing comments for that line and removing all
// other godebug lines for key.
// If no line currently exists for key, AddGodebug adds a new line
// at the end of the last godebug block.
export function (mutable f: &WorkFile).add_godebug(key: string, value: string) -> Error {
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

// WorkFile.add_new_godebug adds a new godebug key=value line at the end
// of the last godebug block, regardless of any existing godebug lines for key.
function (mutable f: &WorkFile).add_new_godebug(key: string, value: string) {
    let line = f.syntax.add_line(nil, "godebug", key + "=" + value)
    let g = &Godebug { key: key, value: value, syntax: line }
    f.godebug = f.godebug.appending(g)
}

export function (f: &WorkFile).drop_godebug(key: string) -> Error {
    for g in f.godebug {
        if g.key == key {
            g.syntax.mark_removed()
            *g = Godebug {}
        }
    }
    return nil
}

export function (mutable f: &WorkFile).add_use(disk_path: string, module_path: string) -> Error {
    let mutable need = true
    for d in f.use {
        if d.path == disk_path {
            if need {
                d.module_path = module_path
                f.syntax.update_line(d.syntax, "use", auto_quote(disk_path))
                need = false
            } else {
                d.syntax.mark_removed()
                *d = Use {}
            }
        }
    }
    if need {
        f.add_new_use(disk_path, module_path)
    }
    return nil
}

export function (mutable f: &WorkFile).add_new_use(disk_path: string, module_path: string) {
    let line = f.syntax.add_line(nil, "use", auto_quote(disk_path))
    f.use = f.use.appending(&Use { path: disk_path, module_path: module_path, syntax: line })
}

export function (mutable f: &WorkFile).set_use(dirs: [&Use]) {
    let mutable need = ({string: string})::new()
    for d in dirs {
        need[d.path] = d.module_path
    }
    for d in f.use {
        {
            let (module_path, ok) = need[d.path]
            if ok {
                d.module_path = module_path
            } else {
                d.syntax.mark_removed()
                *d = Use {}
            }
        }
    }
    for (disk_path, module_path) in need {
        f.add_new_use(disk_path, module_path)
    }
    f.sort_blocks()
}

export function (f: &WorkFile).drop_use(path: string) -> Error {
    for d in f.use {
        if d.path == path {
            d.syntax.mark_removed()
            *d = Use {}
        }
    }
    return nil
}

export function (mutable f: &WorkFile).add_replace(old_path: string, old_vers: string, new_path: string, new_vers: string) -> Error {
    return add_replace(f.syntax, &f.replace, old_path, old_vers, new_path, new_vers)
}

export function (f: &WorkFile).drop_replace(old_path: string, old_vers: string) -> Error {
    for r in f.replace {
        if r.old.path == old_path and r.old.version == old_vers {
            r.syntax.mark_removed()
            *r = Replace {}
        }
    }
    return nil
}

export function (mutable f: &WorkFile).sort_blocks() {
    f.remove_dups()
    for stmt in f.syntax.stmt {
        let (block, ok) = try_as<&LineBlock>(stmt)
        if not ok {
            continue
        }
        slices::sort_stable_func(block.line, compare_line)
    }
}

// WorkFile.remove_dups removes duplicate replace directives.
// Later replace directives take priority.
// require directives are not de-duplicated. That's left up to higher-level
// logic (MVS).
// retract directives are not de-duplicated since comments are
// meaningful, and versions may be retracted multiple times.
function (mutable f: &WorkFile).remove_dups() {
    remove_dups(f.syntax, nil, &f.replace, nil, nil)
}
