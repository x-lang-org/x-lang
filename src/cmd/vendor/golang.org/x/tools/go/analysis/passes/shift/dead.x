// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/shift/dead.go
module shift

import go.ast
import go.constant
import go.types

// update_dead puts unreachable "if" and "case" nodes into dead.
function update_dead(info: &types::Info, mutable dead: {ast::Node: boolean}, node: ast::Node) {
    if dead[node] {
        return
    }
    let set_dead = function(n: ast::Node) {
        ast::inspect(n, function(node: ast::Node) -> boolean {
            if node != nil {
                dead[node] = true
            }
            return true
        })
    }
    when node is {
        &ast::IfStmt as stmt => {
            let v = info.types[stmt.cond].value
            if v == nil {
                return
            }
            if not constant::bool_val(v) {
                set_dead(stmt.body)
                return
            }
            if stmt.else != nil {
                set_dead(stmt.else)
            }
        }
        &ast::SwitchStmt as stmt => {
            if stmt.tag == nil {
                label 'body_loop_bool:
                for stmt in stmt.body.list {
                    let cc = assert_as<&ast::CaseClause>(stmt)
                    if cc.list == nil {
                        continue
                    }
                    for expr in cc.list {
                        let v = info.types[expr].value
                        if v == nil or v.kind() != constant::BOOL or constant::bool_val(v) {
                            continue 'body_loop_bool
                        }
                    }
                    set_dead(cc)
                }
                return
            }
            let v = info.types[stmt.tag].value
            if v == nil or v.kind() != constant::INT {
                return
            }
            let (tag_n, ok) = constant::uint64_val(v)
            if not ok {
                return
            }
            label 'body_loop_int:
            for x in stmt.body.list {
                let cc = assert_as<&ast::CaseClause>(x)
                if cc.list == nil {
                    continue
                }
                for expr in cc.list {
                    let v = info.types[expr].value
                    if v == nil {
                        continue 'body_loop_int
                    }
                    let (n, ok) = constant::uint64_val(v)
                    if not ok or tag_n == n {
                        continue 'body_loop_int
                    }
                }
                set_dead(cc)
            }
        }
    }
}
