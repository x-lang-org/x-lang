// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/parser/resolver_test.go
module parser

import fmt
import go.ast
import go.scanner
import go.token
import os
import path.filepath
import strings
import testing

// test_resolution checks that identifiers are resolved to the declarations
// annotated in the source, by comparing the positions of the resulting
// Ident.Obj.Decl to positions marked in the source via special comments.
// In the test source, any comment prefixed with '=' or '@' (or both) marks the
// previous token position as the declaration ('=') or a use ('@') of an
// identifier. The text following '=' and '@' in the comment string is the
// label to use for the location.  Declaration labels must be unique within the
// file, and use labels must refer to an existing declaration label. It's OK
// for a comment to denote both the declaration and use of a label (e.g.
// '=@foo'). Leading and trailing whitespace is ignored. Any comment not
// beginning with '=' or '@' is ignored.
export function test_resolution(mutable t: &testing::T) {
    let dir = filepath::join("testdata", "resolution")
    let (fis, err) = os::read_dir(dir)
    if err != nil {
        t.common.fatal(err)
    }
    for fi in fis {
        t.run(fi.name(), function(mutable t: &testing::T) {
            let mutable fset = token::new_file_set()
            let path = filepath::join(dir, fi.name())
            let src = read_file(path)
            let mode: Mode = 0
            let (file, err) = parse_file(fset, path, src, mode)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable handle = fset.file(file.package)
            let from_parser = decls_from_parser(file)
            let from_comments = decls_from_comments(handle, src)
            let pos = function(pos: token::Pos) -> token::Position {
                let mutable p = handle.position(pos)
                p.filename = ""
                return p
            }
            for (k, want) in from_comments {
                {
                    let got = from_parser[k]
                    if got != want {
                        t.common.errorf("%s resolved to %s, want %s", pos(k), pos(got), pos(want))
                    }
                }
                from_parser.remove(k)
            }
            for (k, got) in from_parser {
                t.common.errorf("%s resolved to %s, want no object", pos(k), pos(got))
            }
        })
    }
}

// decls_from_parser walks the file and collects the map associating an
// identifier position with its declaration position.
function decls_from_parser(file: &ast::File) -> {token::Pos: token::Pos} {
    let mutable objmap = ({token::Pos: token::Pos})::new()
    ast::inspect(file, function(node: ast::Node) -> boolean {
        {
            let (mutable ident, _) = try_as<&ast::Ident>(node)
            if ident != nil and ident.obj != nil and ident.name != "_" {
                objmap[ident.pos()] = ident.obj.pos()
            }
        }
        return true
    })
    return objmap
}

// decls_from_comments looks at comments annotating uses and declarations, and
// maps each identifier use to its corresponding declaration. See the
// description of these annotations in the documentation for TestResolution.
function decls_from_comments(handle: &token::File, src: [byte]) -> {token::Pos: token::Pos} {
    let (decls, uses) = position_markers(handle, src)
    let mutable objmap = ({token::Pos: token::Pos})::new()
    for (name, posns) in uses {
        let (declpos, ok) = decls[name]
        if not ok {
            panic(fmt::sprintf("missing declaration for %s", name))
        }
        for pos in posns {
            objmap[pos] = declpos
        }
    }
    return objmap
}

// position_markers extracts named positions from the source denoted by comments
// prefixed with '=' (declarations) and '@' (uses): for example '@foo' or
// '=@bar'. It returns a map of name->position for declarations, and
// name->position(s) for uses.
function position_markers(handle: &token::File, src: [byte]) -> ({string: token::Pos}, {string: [token::Pos]}) {
    let mutable decls: {string: token::Pos} = nil
    let mutable uses: {string: [token::Pos]} = nil
    let mutable s = scanner::Scanner {}
    s.init(handle, src, nil, scanner::SCAN_COMMENTS)
    decls = ({string: token::Pos})::new()
    uses = ({string: [token::Pos]})::new()
    let mutable prev: token::Pos = 0
    label 'scan_file:
    loop {
        let (pos, tok, lit) = s.scan()
        when tok is {
            token::EOF => {
                break 'scan_file
            }
            token::COMMENT => {
                let (name, decl, use) = annotated_obj(lit)
                if name.length() > 0 {
                    if decl {
                        {
                            let (_, ok) = decls[name]
                            if ok {
                                panic(fmt::sprintf("duplicate declaration markers for %s", name))
                            }
                        }
                        decls[name] = prev
                    }
                    if use {
                        uses[name] = uses[name].appending(prev)
                    }
                }
            }
            token::SEMICOLON => {
                if lit == "\n" {
                    continue 'scan_file
                }
                {
                    prev = pos
                }
            }
            _ => {
                prev = pos
            }
        }
    }
    return (decls, uses)
}

function annotated_obj(mutable lit: string) -> (string, boolean, boolean) {
    let mutable name: string = ""
    let mutable decl: boolean = false
    let mutable use: boolean = false
    if lit[1] == '*' {
        lit = lit[..<lit.length() - 2]
    }
    lit = strings::trim_space(lit[2..])
    label 'scan_lit:
    for (idx, r) in lit {
        when r is {
            '=' => {
                decl = true
            }
            '@' => {
                use = true
            }
            _ => {
                name = lit[idx..]
                break 'scan_lit
            }
        }
    }
    return (name, decl, use)
}
