// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/ast/inspector/typeof.go
module inspector

import go.ast
import math

const N_ARRAY_TYPE = 0

const N_ASSIGN_STMT = 1

const N_BAD_DECL = 2

const N_BAD_EXPR = 3

const N_BAD_STMT = 4

const N_BASIC_LIT = 5

const N_BINARY_EXPR = 6

const N_BLOCK_STMT = 7

const N_BRANCH_STMT = 8

const N_CALL_EXPR = 9

const N_CASE_CLAUSE = 10

const N_CHAN_TYPE = 11

const N_COMM_CLAUSE = 12

const N_COMMENT = 13

const N_COMMENT_GROUP = 14

const N_COMPOSITE_LIT = 15

const N_DECL_STMT = 16

const N_DEFER_STMT = 17

const N_ELLIPSIS = 18

const N_EMPTY_STMT = 19

const N_EXPR_STMT = 20

const N_FIELD = 21

const N_FIELD_LIST = 22

const N_FILE = 23

const N_FOR_STMT = 24

const N_FUNC_DECL = 25

const N_FUNC_LIT = 26

const N_FUNC_TYPE = 27

const N_GEN_DECL = 28

const N_GO_STMT = 29

const N_IDENT = 30

const N_IF_STMT = 31

const N_IMPORT_SPEC = 32

const N_INC_DEC_STMT = 33

const N_INDEX_EXPR = 34

const N_INDEX_LIST_EXPR = 35

const N_INTERFACE_TYPE = 36

const N_KEY_VALUE_EXPR = 37

const N_LABELED_STMT = 38

const N_MAP_TYPE = 39

const N_PACKAGE = 40

const N_PAREN_EXPR = 41

const N_RANGE_STMT = 42

const N_RETURN_STMT = 43

const N_SELECT_STMT = 44

const N_SELECTOR_EXPR = 45

const N_SEND_STMT = 46

const N_SLICE_EXPR = 47

const N_STAR_EXPR = 48

const N_STRUCT_TYPE = 49

const N_SWITCH_STMT = 50

const N_TYPE_ASSERT_EXPR = 51

const N_TYPE_SPEC = 52

const N_TYPE_SWITCH_STMT = 53

const N_UNARY_EXPR = 54

const N_VALUE_SPEC = 55

// type_of returns a distinct single-bit value that represents the type of n.
// Various implementations were benchmarked with BenchmarkNewInspector:
// GOGC=off
// - type switch					4.9-5.5ms	2.1ms
// - binary search over a sorted list of types	5.5-5.9ms	2.5ms
// - linear scan, frequency-ordered list		5.9-6.1ms	2.7ms
// - linear scan, unordered list			6.4ms		2.7ms
// - hash table					6.5ms		3.1ms
// A perfect hash seemed like overkill.
// The compiler's switch statement is the clear winner
// as it produces a binary tree in code,
// with constant conditions and good branch prediction.
// (Sadly it is the most verbose in source code.)
// Binary search suffered from poor branch prediction.
function type_of(n: ast::Node) -> uint64 {
    {
        let (_, ok) = try_as<&ast::Ident>(n)
        if ok {
            return 1 << N_IDENT
        }
    }
    when n is {
        &ast::ArrayType => {
            return 1 << N_ARRAY_TYPE
        }
        &ast::AssignStmt => {
            return 1 << N_ASSIGN_STMT
        }
        &ast::BadDecl => {
            return 1 << N_BAD_DECL
        }
        &ast::BadExpr => {
            return 1 << N_BAD_EXPR
        }
        &ast::BadStmt => {
            return 1 << N_BAD_STMT
        }
        &ast::BasicLit => {
            return 1 << N_BASIC_LIT
        }
        &ast::BinaryExpr => {
            return 1 << N_BINARY_EXPR
        }
        &ast::BlockStmt => {
            return 1 << N_BLOCK_STMT
        }
        &ast::BranchStmt => {
            return 1 << N_BRANCH_STMT
        }
        &ast::CallExpr => {
            return 1 << N_CALL_EXPR
        }
        &ast::CaseClause => {
            return 1 << N_CASE_CLAUSE
        }
        &ast::ChanType => {
            return 1 << N_CHAN_TYPE
        }
        &ast::CommClause => {
            return 1 << N_COMM_CLAUSE
        }
        &ast::Comment => {
            return 1 << N_COMMENT
        }
        &ast::CommentGroup => {
            return 1 << N_COMMENT_GROUP
        }
        &ast::CompositeLit => {
            return 1 << N_COMPOSITE_LIT
        }
        &ast::DeclStmt => {
            return 1 << N_DECL_STMT
        }
        &ast::DeferStmt => {
            return 1 << N_DEFER_STMT
        }
        &ast::Ellipsis => {
            return 1 << N_ELLIPSIS
        }
        &ast::EmptyStmt => {
            return 1 << N_EMPTY_STMT
        }
        &ast::ExprStmt => {
            return 1 << N_EXPR_STMT
        }
        &ast::Field => {
            return 1 << N_FIELD
        }
        &ast::FieldList => {
            return 1 << N_FIELD_LIST
        }
        &ast::File => {
            return 1 << N_FILE
        }
        &ast::ForStmt => {
            return 1 << N_FOR_STMT
        }
        &ast::FuncDecl => {
            return 1 << N_FUNC_DECL
        }
        &ast::FuncLit => {
            return 1 << N_FUNC_LIT
        }
        &ast::FuncType => {
            return 1 << N_FUNC_TYPE
        }
        &ast::GenDecl => {
            return 1 << N_GEN_DECL
        }
        &ast::GoStmt => {
            return 1 << N_GO_STMT
        }
        &ast::Ident => {
            return 1 << N_IDENT
        }
        &ast::IfStmt => {
            return 1 << N_IF_STMT
        }
        &ast::ImportSpec => {
            return 1 << N_IMPORT_SPEC
        }
        &ast::IncDecStmt => {
            return 1 << N_INC_DEC_STMT
        }
        &ast::IndexExpr => {
            return 1 << N_INDEX_EXPR
        }
        &ast::IndexListExpr => {
            return 1 << N_INDEX_LIST_EXPR
        }
        &ast::InterfaceType => {
            return 1 << N_INTERFACE_TYPE
        }
        &ast::KeyValueExpr => {
            return 1 << N_KEY_VALUE_EXPR
        }
        &ast::LabeledStmt => {
            return 1 << N_LABELED_STMT
        }
        &ast::MapType => {
            return 1 << N_MAP_TYPE
        }
        &ast::Package => {
            return 1 << N_PACKAGE
        }
        &ast::ParenExpr => {
            return 1 << N_PAREN_EXPR
        }
        &ast::RangeStmt => {
            return 1 << N_RANGE_STMT
        }
        &ast::ReturnStmt => {
            return 1 << N_RETURN_STMT
        }
        &ast::SelectStmt => {
            return 1 << N_SELECT_STMT
        }
        &ast::SelectorExpr => {
            return 1 << N_SELECTOR_EXPR
        }
        &ast::SendStmt => {
            return 1 << N_SEND_STMT
        }
        &ast::SliceExpr => {
            return 1 << N_SLICE_EXPR
        }
        &ast::StarExpr => {
            return 1 << N_STAR_EXPR
        }
        &ast::StructType => {
            return 1 << N_STRUCT_TYPE
        }
        &ast::SwitchStmt => {
            return 1 << N_SWITCH_STMT
        }
        &ast::TypeAssertExpr => {
            return 1 << N_TYPE_ASSERT_EXPR
        }
        &ast::TypeSpec => {
            return 1 << N_TYPE_SPEC
        }
        &ast::TypeSwitchStmt => {
            return 1 << N_TYPE_SWITCH_STMT
        }
        &ast::UnaryExpr => {
            return 1 << N_UNARY_EXPR
        }
        &ast::ValueSpec => {
            return 1 << N_VALUE_SPEC
        }
    }
    return 0
}

function mask_of(nodes: [ast::Node]) -> uint64 {
    if nodes.length() == 0 {
        return math::MAX_UINT64
    }
    let mutable mask: uint64 = 0
    for n in nodes {
        mask |= type_of(n)
    }
    return mask
}
