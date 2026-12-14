// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/ast/import.go
module ast

import cmp
import go.token
import slices
import strconv

// sort_imports sorts runs of consecutive import lines in import blocks in f.
// It also removes duplicate imports when it is possible to do so without data loss.
export function sort_imports(mutable fset: &token::FileSet, mutable f: &File) {
    for d in f.decls {
        let (mutable d, ok) = try_as<&GenDecl>(d)
        if not ok or d.tok != token::IMPORT {
            break
        }
        if not d.lparen.is_valid() {
            continue
        }
        let mutable i = 0
        let mutable specs = d.specs[..<0]
        for (j, s) in d.specs {
            if j > i and line_at(fset, s.pos()) > 1 + line_at(fset, d.specs[j - 1].end()) {
                specs = specs.extend(sort_specs(fset, f, d, d.specs[i..<j]))
                i = j
            }
        }
        specs = specs.extend(sort_specs(fset, f, d, d.specs[i..]))
        d.specs = specs
        if d.specs.length() > 0 {
            let last_spec = d.specs[d.specs.length() - 1]
            let last_line = line_at(fset, last_spec.pos())
            let mutable r_paren_line = line_at(fset, d.rparen)
            while r_paren_line > last_line + 1 {
                r_paren_line -= 1
                fset.file(d.rparen).merge_line(r_paren_line)
            }
        }
    }
    f.imports = f.imports[..<0]
    for decl in f.decls {
        {
            let (decl, ok) = try_as<&GenDecl>(decl)
            if ok and decl.tok == token::IMPORT {
                for spec in decl.specs {
                    f.imports = f.imports.appending(assert_as<&ImportSpec>(spec))
                }
            }
        }
    }
}

function line_at(mutable fset: &token::FileSet, pos: token::Pos) -> integer {
    return fset.position_for(pos, false).line
}

function import_path(s: Spec) -> string {
    let (t, err) = strconv::unquote((assert_as<&ImportSpec>(s)).path.value)
    if err == nil {
        return t
    }
    return ""
}

function import_name(s: Spec) -> string {
    let n = (assert_as<&ImportSpec>(s)).name
    if n == nil {
        return ""
    }
    return n.name
}

function import_comment(s: Spec) -> string {
    let mutable c = (assert_as<&ImportSpec>(s)).comment
    if c == nil {
        return ""
    }
    return c.text()
}

// collapse indicates whether prev may be removed, leaving only next.
function collapse(prev: Spec, next: Spec) -> boolean {
    if import_path(next) != import_path(prev) or import_name(next) != import_name(prev) {
        return false
    }
    return (assert_as<&ImportSpec>(prev)).comment == nil
}

struct PosSpan {
    export start: token::Pos,
    export end: token::Pos,
}

struct CgPos {
    left: boolean,
    cg: &CommentGroup,
}

function sort_specs(mutable fset: &token::FileSet, f: &File, d: &GenDecl, mutable specs: [Spec]) -> [Spec] {
    if specs.length() <= 1 {
        return specs
    }
    let mutable pos = ([PosSpan])::with_length(specs.length())
    for (i, s) in specs {
        pos[i] = PosSpan { start: s.pos(), end: s.end() }
    }
    let beg_specs = pos[0].start
    let end_specs = pos[pos.length() - 1].end
    let beg = fset.file(beg_specs).line_start(line_at(fset, beg_specs))
    let end_line = line_at(fset, end_specs)
    let mutable end_file = fset.file(end_specs)
    let mutable end: token::Pos = 0
    if end_line == end_file.line_count() {
        end = end_specs
    } else {
        end = end_file.line_start(end_line + 1)
    }
    let mutable first = f.comments.length()
    let mutable last = -1
    for (i, g) in f.comments {
        if g.end() >= end {
            break
        }
        if beg <= g.pos() {
            if i < first {
                first = i
            }
            if i > last {
                last = i
            }
        }
    }
    let mutable comments: [&CommentGroup] = nil
    if last >= 0 {
        comments = f.comments[first..<last + 1]
    }
    let mutable import_comments = ({&ImportSpec: [CgPos]})::new()
    let mutable spec_index = 0
    for g in comments {
        while spec_index + 1 < specs.length() and pos[spec_index + 1].start <= g.pos() {
            spec_index += 1
        }
        let mutable left: boolean = false
        if spec_index == 0 and pos[spec_index].start > g.pos() {
            left = true
        } else if spec_index + 1 < specs.length() and line_at(fset, pos[spec_index].start) + 1 == line_at(fset, g.pos()) {
            spec_index += 1
            left = true
        }
        let s = assert_as<&ImportSpec>(specs[spec_index])
        import_comments[s] = import_comments[s].appending(CgPos { left: left, cg: g })
    }
    slices::sort_func(specs, function(a: Spec, b: Spec) -> integer {
        let ipath = import_path(a)
        let jpath = import_path(b)
        let mutable r = cmp::compare(ipath, jpath)
        if r != 0 {
            return r
        }
        let iname = import_name(a)
        let jname = import_name(b)
        r = cmp::compare(iname, jname)
        if r != 0 {
            return r
        }
        return cmp::compare(import_comment(a), import_comment(b))
    })
    let mutable deduped = specs[..<0]
    for (i, s) in specs {
        if i == specs.length() - 1 or not collapse(s, specs[i + 1]) {
            deduped = deduped.appending(s)
        } else {
            let p = s.pos()
            {
                let l = line_at(fset, p)
                if l != line_at(fset, d.rparen) {
                    fset.file(p).merge_line(l)
                }
            }
        }
    }
    specs = deduped
    for (i, s) in specs {
        let mutable s = assert_as<&ImportSpec>(s)
        if s.name != nil {
            s.name.name_pos = pos[i].start
        }
        update_basic_lit_pos(s.path, pos[i].start)
        s.end_pos = pos[i].end
        for g in import_comments[s] {
            for c in g.cg.list {
                if g.left {
                    c.slash = pos[i].start - 1
                } else {
                    c.slash = pos[i].end
                }
            }
        }
    }
    slices::sort_func(comments, function(mutable a: &CommentGroup, mutable b: &CommentGroup) -> integer {
        return cmp::compare(a.pos(), b.pos())
    })
    return specs
}

// update_basic_lit_pos updates lit.Pos,
// ensuring that lit.End is displaced by the same amount.
// (See https://go.dev/issue/76395.)
function update_basic_lit_pos(mutable lit: &BasicLit, pos: token::Pos) {
    let len = lit.end() - lit.pos()
    lit.value_pos = pos
    if lit.value_end.is_valid() {
        lit.value_end = pos + len
    }
}
