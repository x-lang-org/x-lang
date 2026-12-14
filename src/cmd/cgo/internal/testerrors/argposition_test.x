// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 42580: cmd/cgo: shifting identifier position in ast

// Translated from go1.27.5 src/cmd/cgo/internal/testerrors/argposition_test.go
module errorstest

import bytes
import fmt
import go.ast
import go.parser
import go.token
import internal.testenv
import os
import os.exec
import path.filepath
import strings
import testing

export struct ShortPosition {
    export line: integer,
    export column: integer,
    export visited: boolean,
}

export type IdentPositionInfo = {string: [ShortPosition]}

export struct Visitor {
    ident_pos_info: IdentPositionInfo,
    fset: &token::FileSet,
    t: &testing::T,
}

export function (mutable v: &Visitor).visit(node: ast::Node) -> ast::Visitor {
    {
        let (mutable ident, ok) = try_as<&ast::Ident>(node)
        if ok {
            {
                let (mutable expected_positions, ok) = v.ident_pos_info[ident.name]
                if ok {
                    let mutable got_match = false
                    let mutable error_message = strings::Builder {}
                    for (case_index, expected_pos) in expected_positions {
                        let actual_position = v.fset.position_for(ident.pos(), true)
                        let mutable error_occurred = false
                        if expected_pos.line != actual_position.line {
                            fmt::fprintf(&error_message, "wrong line number for ident %s: expected: %d got: %d\n", ident.name, expected_pos.line, actual_position.line)
                            error_occurred = true
                        }
                        if expected_pos.column != actual_position.column {
                            fmt::fprintf(&error_message, "wrong column number for ident %s: expected: %d got: %d\n", ident.name, expected_pos.column, actual_position.column)
                            error_occurred = true
                        }
                        if error_occurred {
                            continue
                        }
                        got_match = true
                        expected_positions[case_index].visited = true
                    }
                    if not got_match {
                        v.t.common.error(error_message.string())
                    }
                }
            }
        }
    }
    return v
}

export function test_arguments_positions(mutable t: &testing::T) {
    testenv::must_have_cgo(t)
    testenv::must_have_exec(t)
    let (testdata, mutable err) = filepath::abs("testdata")
    if err != nil {
        t.common.fatal(err)
    }
    let tmp_path = t.common.temp_dir()
    let dir = filepath::join(tmp_path, "src", "testpositions")
    {
        let err = os::mkdir_all(dir, 0o755)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "tool", "cgo", "-srcdir", testdata, "-objdir", dir, "issue42580.go")
    cmd.stderr = &bytes::Buffer {}
    err = cmd.run()
    if err != nil {
        t.common.fatalf("%s: %v\n%s", cmd, err, cmd.stderr)
    }
    let mutable main_processed: [byte] = nil
    (main_processed, err) = os::read_file(filepath::join(dir, "issue42580.cgo1.go"))
    if err != nil {
        t.common.fatal(err)
    }
    let fset = token::new_file_set()
    let mutable f: &ast::File = nil
    (f, err) = parser::parse_file(fset, "", main_processed, parser::ALL_ERRORS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        fmt::println(err)
        return
    }
    let expectation = {
        "checkedPointer": [ShortPosition { line: 32, column: 56 }],
        "singleInnerPointerChecked": [ShortPosition { line: 37, column: 91 }],
        "doublePointerChecked": [ShortPosition { line: 42, column: 91 }],
    }
    for decl in f.decls {
        {
            let (fdecl, ok) = try_as<&ast::FuncDecl>(decl)
            if ok {
                ast::walk(&Visitor { ident_pos_info: expectation, fset: fset, t: t }, fdecl.body)
            }
        }
    }
    for (ident, positions) in expectation {
        for position in positions {
            if not position.visited {
                t.common.errorf("Position %d:%d missed for %s ident", position.line, position.column, ident)
            }
        }
    }
}
