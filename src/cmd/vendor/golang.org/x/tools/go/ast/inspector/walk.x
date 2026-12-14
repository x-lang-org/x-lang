// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/ast/inspector/walk.go
module inspector

import fmt
import go.ast
import "golang.org/x/tools/go/ast/edge"

function walk_list<N: ast::Node>(v: &Visitor, ek: edge::Kind, list: [N]) {
    for (i, node) in list {
        walk(v, ek, i, node)
    }
}

function walk(mutable v: &Visitor, ek: edge::Kind, index: integer, node: ast::Node) {
    v.push(ek, index, node)
    {
        let n = node
        when n is {
            &ast::Comment => {
            }
            &ast::CommentGroup as n => {
                walk_list(v, edge::COMMENT_GROUP_LIST, n.list)
            }
            &ast::Field as n => {
                if n.doc != nil {
                    walk(v, edge::FIELD_DOC, -1, n.doc)
                }
                walk_list(v, edge::FIELD_NAMES, n.names)
                if n.type != nil {
                    walk(v, edge::FIELD_TYPE, -1, n.type)
                }
                if n.tag != nil {
                    walk(v, edge::FIELD_TAG, -1, n.tag)
                }
                if n.comment != nil {
                    walk(v, edge::FIELD_COMMENT, -1, n.comment)
                }
            }
            &ast::FieldList as n => {
                walk_list(v, edge::FIELD_LIST_LIST, n.list)
            }
            &ast::BadExpr | &ast::Ident | &ast::BasicLit => {
            }
            &ast::Ellipsis as n => {
                if n.elt != nil {
                    walk(v, edge::ELLIPSIS_ELT, -1, n.elt)
                }
            }
            &ast::FuncLit as n => {
                walk(v, edge::FUNC_LIT_TYPE, -1, n.type)
                walk(v, edge::FUNC_LIT_BODY, -1, n.body)
            }
            &ast::CompositeLit as n => {
                if n.type != nil {
                    walk(v, edge::COMPOSITE_LIT_TYPE, -1, n.type)
                }
                walk_list(v, edge::COMPOSITE_LIT_ELTS, n.elts)
            }
            &ast::ParenExpr as n => {
                walk(v, edge::PAREN_EXPR_X, -1, n.x)
            }
            &ast::SelectorExpr as n => {
                walk(v, edge::SELECTOR_EXPR_X, -1, n.x)
                walk(v, edge::SELECTOR_EXPR_SEL, -1, n.sel)
            }
            &ast::IndexExpr as n => {
                walk(v, edge::INDEX_EXPR_X, -1, n.x)
                walk(v, edge::INDEX_EXPR_INDEX, -1, n.index)
            }
            &ast::IndexListExpr as n => {
                walk(v, edge::INDEX_LIST_EXPR_X, -1, n.x)
                walk_list(v, edge::INDEX_LIST_EXPR_INDICES, n.indices)
            }
            &ast::SliceExpr as n => {
                walk(v, edge::SLICE_EXPR_X, -1, n.x)
                if n.low != nil {
                    walk(v, edge::SLICE_EXPR_LOW, -1, n.low)
                }
                if n.high != nil {
                    walk(v, edge::SLICE_EXPR_HIGH, -1, n.high)
                }
                if n.max != nil {
                    walk(v, edge::SLICE_EXPR_MAX, -1, n.max)
                }
            }
            &ast::TypeAssertExpr as n => {
                walk(v, edge::TYPE_ASSERT_EXPR_X, -1, n.x)
                if n.type != nil {
                    walk(v, edge::TYPE_ASSERT_EXPR_TYPE, -1, n.type)
                }
            }
            &ast::CallExpr as n => {
                walk(v, edge::CALL_EXPR_FUN, -1, n.fun)
                walk_list(v, edge::CALL_EXPR_ARGS, n.args)
            }
            &ast::StarExpr as n => {
                walk(v, edge::STAR_EXPR_X, -1, n.x)
            }
            &ast::UnaryExpr as n => {
                walk(v, edge::UNARY_EXPR_X, -1, n.x)
            }
            &ast::BinaryExpr as n => {
                walk(v, edge::BINARY_EXPR_X, -1, n.x)
                walk(v, edge::BINARY_EXPR_Y, -1, n.y)
            }
            &ast::KeyValueExpr as n => {
                walk(v, edge::KEY_VALUE_EXPR_KEY, -1, n.key)
                walk(v, edge::KEY_VALUE_EXPR_VALUE, -1, n.value)
            }
            &ast::ArrayType as n => {
                if n.len != nil {
                    walk(v, edge::ARRAY_TYPE_LEN, -1, n.len)
                }
                walk(v, edge::ARRAY_TYPE_ELT, -1, n.elt)
            }
            &ast::StructType as n => {
                walk(v, edge::STRUCT_TYPE_FIELDS, -1, n.fields)
            }
            &ast::FuncType as n => {
                if n.type_params != nil {
                    walk(v, edge::FUNC_TYPE_TYPE_PARAMS, -1, n.type_params)
                }
                if n.params != nil {
                    walk(v, edge::FUNC_TYPE_PARAMS, -1, n.params)
                }
                if n.results != nil {
                    walk(v, edge::FUNC_TYPE_RESULTS, -1, n.results)
                }
            }
            &ast::InterfaceType as n => {
                walk(v, edge::INTERFACE_TYPE_METHODS, -1, n.methods)
            }
            &ast::MapType as n => {
                walk(v, edge::MAP_TYPE_KEY, -1, n.key)
                walk(v, edge::MAP_TYPE_VALUE, -1, n.value)
            }
            &ast::ChanType as n => {
                walk(v, edge::CHAN_TYPE_VALUE, -1, n.value)
            }
            &ast::BadStmt => {
            }
            &ast::DeclStmt as n => {
                walk(v, edge::DECL_STMT_DECL, -1, n.decl)
            }
            &ast::EmptyStmt => {
            }
            &ast::LabeledStmt as n => {
                walk(v, edge::LABELED_STMT_LABEL, -1, n.label)
                walk(v, edge::LABELED_STMT_STMT, -1, n.stmt)
            }
            &ast::ExprStmt as n => {
                walk(v, edge::EXPR_STMT_X, -1, n.x)
            }
            &ast::SendStmt as n => {
                walk(v, edge::SEND_STMT_CHAN, -1, n.chan)
                walk(v, edge::SEND_STMT_VALUE, -1, n.value)
            }
            &ast::IncDecStmt as n => {
                walk(v, edge::INC_DEC_STMT_X, -1, n.x)
            }
            &ast::AssignStmt as n => {
                walk_list(v, edge::ASSIGN_STMT_LHS, n.lhs)
                walk_list(v, edge::ASSIGN_STMT_RHS, n.rhs)
            }
            &ast::GoStmt as n => {
                walk(v, edge::GO_STMT_CALL, -1, n.call)
            }
            &ast::DeferStmt as n => {
                walk(v, edge::DEFER_STMT_CALL, -1, n.call)
            }
            &ast::ReturnStmt as n => {
                walk_list(v, edge::RETURN_STMT_RESULTS, n.results)
            }
            &ast::BranchStmt as n => {
                if n.label != nil {
                    walk(v, edge::BRANCH_STMT_LABEL, -1, n.label)
                }
            }
            &ast::BlockStmt as n => {
                walk_list(v, edge::BLOCK_STMT_LIST, n.list)
            }
            &ast::IfStmt as n => {
                if n.init != nil {
                    walk(v, edge::IF_STMT_INIT, -1, n.init)
                }
                walk(v, edge::IF_STMT_COND, -1, n.cond)
                walk(v, edge::IF_STMT_BODY, -1, n.body)
                if n.else != nil {
                    walk(v, edge::IF_STMT_ELSE, -1, n.else)
                }
            }
            &ast::CaseClause as n => {
                walk_list(v, edge::CASE_CLAUSE_LIST, n.list)
                walk_list(v, edge::CASE_CLAUSE_BODY, n.body)
            }
            &ast::SwitchStmt as n => {
                if n.init != nil {
                    walk(v, edge::SWITCH_STMT_INIT, -1, n.init)
                }
                if n.tag != nil {
                    walk(v, edge::SWITCH_STMT_TAG, -1, n.tag)
                }
                walk(v, edge::SWITCH_STMT_BODY, -1, n.body)
            }
            &ast::TypeSwitchStmt as n => {
                if n.init != nil {
                    walk(v, edge::TYPE_SWITCH_STMT_INIT, -1, n.init)
                }
                walk(v, edge::TYPE_SWITCH_STMT_ASSIGN, -1, n.assign)
                walk(v, edge::TYPE_SWITCH_STMT_BODY, -1, n.body)
            }
            &ast::CommClause as n => {
                if n.comm != nil {
                    walk(v, edge::COMM_CLAUSE_COMM, -1, n.comm)
                }
                walk_list(v, edge::COMM_CLAUSE_BODY, n.body)
            }
            &ast::SelectStmt as n => {
                walk(v, edge::SELECT_STMT_BODY, -1, n.body)
            }
            &ast::ForStmt as n => {
                if n.init != nil {
                    walk(v, edge::FOR_STMT_INIT, -1, n.init)
                }
                if n.cond != nil {
                    walk(v, edge::FOR_STMT_COND, -1, n.cond)
                }
                if n.post != nil {
                    walk(v, edge::FOR_STMT_POST, -1, n.post)
                }
                walk(v, edge::FOR_STMT_BODY, -1, n.body)
            }
            &ast::RangeStmt as n => {
                if n.key != nil {
                    walk(v, edge::RANGE_STMT_KEY, -1, n.key)
                }
                if n.value != nil {
                    walk(v, edge::RANGE_STMT_VALUE, -1, n.value)
                }
                walk(v, edge::RANGE_STMT_X, -1, n.x)
                walk(v, edge::RANGE_STMT_BODY, -1, n.body)
            }
            &ast::ImportSpec as n => {
                if n.doc != nil {
                    walk(v, edge::IMPORT_SPEC_DOC, -1, n.doc)
                }
                if n.name != nil {
                    walk(v, edge::IMPORT_SPEC_NAME, -1, n.name)
                }
                walk(v, edge::IMPORT_SPEC_PATH, -1, n.path)
                if n.comment != nil {
                    walk(v, edge::IMPORT_SPEC_COMMENT, -1, n.comment)
                }
            }
            &ast::ValueSpec as n => {
                if n.doc != nil {
                    walk(v, edge::VALUE_SPEC_DOC, -1, n.doc)
                }
                walk_list(v, edge::VALUE_SPEC_NAMES, n.names)
                if n.type != nil {
                    walk(v, edge::VALUE_SPEC_TYPE, -1, n.type)
                }
                walk_list(v, edge::VALUE_SPEC_VALUES, n.values)
                if n.comment != nil {
                    walk(v, edge::VALUE_SPEC_COMMENT, -1, n.comment)
                }
            }
            &ast::TypeSpec as n => {
                if n.doc != nil {
                    walk(v, edge::TYPE_SPEC_DOC, -1, n.doc)
                }
                walk(v, edge::TYPE_SPEC_NAME, -1, n.name)
                if n.type_params != nil {
                    walk(v, edge::TYPE_SPEC_TYPE_PARAMS, -1, n.type_params)
                }
                walk(v, edge::TYPE_SPEC_TYPE, -1, n.type)
                if n.comment != nil {
                    walk(v, edge::TYPE_SPEC_COMMENT, -1, n.comment)
                }
            }
            &ast::BadDecl => {
            }
            &ast::GenDecl as n => {
                if n.doc != nil {
                    walk(v, edge::GEN_DECL_DOC, -1, n.doc)
                }
                walk_list(v, edge::GEN_DECL_SPECS, n.specs)
            }
            &ast::FuncDecl as n => {
                if n.doc != nil {
                    walk(v, edge::FUNC_DECL_DOC, -1, n.doc)
                }
                if n.recv != nil {
                    walk(v, edge::FUNC_DECL_RECV, -1, n.recv)
                }
                walk(v, edge::FUNC_DECL_NAME, -1, n.name)
                walk(v, edge::FUNC_DECL_TYPE, -1, n.type)
                if n.body != nil {
                    walk(v, edge::FUNC_DECL_BODY, -1, n.body)
                }
            }
            &ast::File as n => {
                if n.doc != nil {
                    walk(v, edge::FILE_DOC, -1, n.doc)
                }
                walk(v, edge::FILE_NAME, -1, n.name)
                walk_list(v, edge::FILE_DECLS, n.decls)
            }
            _ => {
                panic(fmt::sprintf("Walk: unexpected node type %T", n))
            }
        }
    }
    v.pop(node)
}
