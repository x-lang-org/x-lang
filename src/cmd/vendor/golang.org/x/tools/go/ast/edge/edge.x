// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package edge defines identifiers for each field of an ast.Node
// struct type that refers to another Node.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/ast/edge/edge.go
module edge

import fmt
import go.ast
import reflect

// A Kind describes a field of an `ast::Node` struct.
export type Kind = uint8

// Kind.string returns a description of the edge kind.
export function (k: Kind).string() -> string {
    if k == INVALID {
        return "<invalid>"
    }
    let info = field_infos[k]
    return fmt::sprintf("%v.%s", info.node_type.elem().name(), info.name)
}

// Kind.node_type returns the pointer-to-struct type of the ast.Node implementation.
export function (k: Kind).node_type() -> reflect::Type {
    return field_infos[k].node_type
}

// Kind.field_name returns the name of the field.
export function (k: Kind).field_name() -> string {
    return field_infos[k].name
}

// Kind.field_type returns the declared type of the field.
export function (k: Kind).field_type() -> reflect::Type {
    return field_infos[k].field_type
}

// Kind.get returns the direct child of n identified by (k, idx).
// n's type must match k.NodeType().
// idx must be a valid slice index, or -1 for a non-slice.
export function (k: Kind).get(n: ast::Node, idx: integer) -> ast::Node {
    if k.node_type() != reflect::type_of(n) {
        panic(fmt::sprintf("%v.Get(%T): invalid node type", k, n))
    }
    let mutable v = reflect::value_of(n).elem().field(field_infos[k].index)
    if v.kind() == reflect::SLICE {
        v = v.index(idx)
    } else if idx != -1 {
        panic(fmt::sprintf("%v, Get(%T, %d): cannot index non-slice", v, n, idx))
    }
    let (out, _) = try_as<ast::Node>(v.interface())
    return out
}

export const INVALID: Kind = 0

export const ARRAY_TYPE_ELT: Kind = 1

export const ARRAY_TYPE_LEN: Kind = 2

export const ASSIGN_STMT_LHS: Kind = 3

export const ASSIGN_STMT_RHS: Kind = 4

export const BINARY_EXPR_X: Kind = 5

export const BINARY_EXPR_Y: Kind = 6

export const BLOCK_STMT_LIST: Kind = 7

export const BRANCH_STMT_LABEL: Kind = 8

export const CALL_EXPR_ARGS: Kind = 9

export const CALL_EXPR_FUN: Kind = 10

export const CASE_CLAUSE_BODY: Kind = 11

export const CASE_CLAUSE_LIST: Kind = 12

export const CHAN_TYPE_VALUE: Kind = 13

export const COMM_CLAUSE_BODY: Kind = 14

export const COMM_CLAUSE_COMM: Kind = 15

export const COMMENT_GROUP_LIST: Kind = 16

export const COMPOSITE_LIT_ELTS: Kind = 17

export const COMPOSITE_LIT_TYPE: Kind = 18

export const DECL_STMT_DECL: Kind = 19

export const DEFER_STMT_CALL: Kind = 20

export const ELLIPSIS_ELT: Kind = 21

export const EXPR_STMT_X: Kind = 22

export const FIELD_LIST_LIST: Kind = 23

export const FIELD_COMMENT: Kind = 24

export const FIELD_DOC: Kind = 25

export const FIELD_NAMES: Kind = 26

export const FIELD_TAG: Kind = 27

export const FIELD_TYPE: Kind = 28

export const FILE_DECLS: Kind = 29

export const FILE_DOC: Kind = 30

export const FILE_NAME: Kind = 31

export const FOR_STMT_BODY: Kind = 32

export const FOR_STMT_COND: Kind = 33

export const FOR_STMT_INIT: Kind = 34

export const FOR_STMT_POST: Kind = 35

export const FUNC_DECL_BODY: Kind = 36

export const FUNC_DECL_DOC: Kind = 37

export const FUNC_DECL_NAME: Kind = 38

export const FUNC_DECL_RECV: Kind = 39

export const FUNC_DECL_TYPE: Kind = 40

export const FUNC_LIT_BODY: Kind = 41

export const FUNC_LIT_TYPE: Kind = 42

export const FUNC_TYPE_PARAMS: Kind = 43

export const FUNC_TYPE_RESULTS: Kind = 44

export const FUNC_TYPE_TYPE_PARAMS: Kind = 45

export const GEN_DECL_DOC: Kind = 46

export const GEN_DECL_SPECS: Kind = 47

export const GO_STMT_CALL: Kind = 48

export const IF_STMT_BODY: Kind = 49

export const IF_STMT_COND: Kind = 50

export const IF_STMT_ELSE: Kind = 51

export const IF_STMT_INIT: Kind = 52

export const IMPORT_SPEC_COMMENT: Kind = 53

export const IMPORT_SPEC_DOC: Kind = 54

export const IMPORT_SPEC_NAME: Kind = 55

export const IMPORT_SPEC_PATH: Kind = 56

export const INC_DEC_STMT_X: Kind = 57

export const INDEX_EXPR_INDEX: Kind = 58

export const INDEX_EXPR_X: Kind = 59

export const INDEX_LIST_EXPR_INDICES: Kind = 60

export const INDEX_LIST_EXPR_X: Kind = 61

export const INTERFACE_TYPE_METHODS: Kind = 62

export const KEY_VALUE_EXPR_KEY: Kind = 63

export const KEY_VALUE_EXPR_VALUE: Kind = 64

export const LABELED_STMT_LABEL: Kind = 65

export const LABELED_STMT_STMT: Kind = 66

export const MAP_TYPE_KEY: Kind = 67

export const MAP_TYPE_VALUE: Kind = 68

export const PAREN_EXPR_X: Kind = 69

export const RANGE_STMT_BODY: Kind = 70

export const RANGE_STMT_KEY: Kind = 71

export const RANGE_STMT_VALUE: Kind = 72

export const RANGE_STMT_X: Kind = 73

export const RETURN_STMT_RESULTS: Kind = 74

export const SELECT_STMT_BODY: Kind = 75

export const SELECTOR_EXPR_SEL: Kind = 76

export const SELECTOR_EXPR_X: Kind = 77

export const SEND_STMT_CHAN: Kind = 78

export const SEND_STMT_VALUE: Kind = 79

export const SLICE_EXPR_HIGH: Kind = 80

export const SLICE_EXPR_LOW: Kind = 81

export const SLICE_EXPR_MAX: Kind = 82

export const SLICE_EXPR_X: Kind = 83

export const STAR_EXPR_X: Kind = 84

export const STRUCT_TYPE_FIELDS: Kind = 85

export const SWITCH_STMT_BODY: Kind = 86

export const SWITCH_STMT_INIT: Kind = 87

export const SWITCH_STMT_TAG: Kind = 88

export const TYPE_ASSERT_EXPR_TYPE: Kind = 89

export const TYPE_ASSERT_EXPR_X: Kind = 90

export const TYPE_SPEC_COMMENT: Kind = 91

export const TYPE_SPEC_DOC: Kind = 92

export const TYPE_SPEC_NAME: Kind = 93

export const TYPE_SPEC_TYPE: Kind = 94

export const TYPE_SPEC_TYPE_PARAMS: Kind = 95

export const TYPE_SWITCH_STMT_ASSIGN: Kind = 96

export const TYPE_SWITCH_STMT_BODY: Kind = 97

export const TYPE_SWITCH_STMT_INIT: Kind = 98

export const UNARY_EXPR_X: Kind = 99

export const VALUE_SPEC_COMMENT: Kind = 100

export const VALUE_SPEC_DOC: Kind = 101

export const VALUE_SPEC_NAMES: Kind = 102

export const VALUE_SPEC_TYPE: Kind = 103

export const VALUE_SPEC_VALUES: Kind = 104

const MAX_KIND: Kind = 105

struct FieldInfo {
    node_type: reflect::Type,
    name: string,
    index: integer,
    field_type: reflect::Type,
}

function info<N: ast::Node>(field_name: string) -> FieldInfo {
    let node_ptr_type = reflect::type_for<N>()
    let (f, ok) = node_ptr_type.elem().field_by_name(field_name)
    if not ok {
        panic(field_name)
    }
    return FieldInfo { node_type: node_ptr_type, name: field_name, index: f.index[0], field_type: f.type }
}

let field_infos: [FieldInfo; 105] = [
    FieldInfo {}, info<&ast::ArrayType>("Elt"), info<&ast::ArrayType>("Len"),
    info<&ast::AssignStmt>("Lhs"), info<&ast::AssignStmt>("Rhs"), info<&ast::BinaryExpr>("X"),
    info<&ast::BinaryExpr>("Y"), info<&ast::BlockStmt>("List"),
    info<&ast::BranchStmt>("Label"), info<&ast::CallExpr>("Args"), info<&ast::CallExpr>("Fun"),
    info<&ast::CaseClause>("Body"), info<&ast::CaseClause>("List"),
    info<&ast::ChanType>("Value"), info<&ast::CommClause>("Body"),
    info<&ast::CommClause>("Comm"), info<&ast::CommentGroup>("List"),
    info<&ast::CompositeLit>("Elts"), info<&ast::CompositeLit>("Type"),
    info<&ast::DeclStmt>("Decl"), info<&ast::DeferStmt>("Call"), info<&ast::Ellipsis>("Elt"),
    info<&ast::ExprStmt>("X"), info<&ast::FieldList>("List"), info<&ast::Field>("Comment"),
    info<&ast::Field>("Doc"), info<&ast::Field>("Names"), info<&ast::Field>("Tag"),
    info<&ast::Field>("Type"), info<&ast::File>("Decls"), info<&ast::File>("Doc"),
    info<&ast::File>("Name"), info<&ast::ForStmt>("Body"), info<&ast::ForStmt>("Cond"),
    info<&ast::ForStmt>("Init"), info<&ast::ForStmt>("Post"), info<&ast::FuncDecl>("Body"),
    info<&ast::FuncDecl>("Doc"), info<&ast::FuncDecl>("Name"), info<&ast::FuncDecl>("Recv"),
    info<&ast::FuncDecl>("Type"), info<&ast::FuncLit>("Body"), info<&ast::FuncLit>("Type"),
    info<&ast::FuncType>("Params"), info<&ast::FuncType>("Results"),
    info<&ast::FuncType>("TypeParams"), info<&ast::GenDecl>("Doc"),
    info<&ast::GenDecl>("Specs"), info<&ast::GoStmt>("Call"), info<&ast::IfStmt>("Body"),
    info<&ast::IfStmt>("Cond"), info<&ast::IfStmt>("Else"), info<&ast::IfStmt>("Init"),
    info<&ast::ImportSpec>("Comment"), info<&ast::ImportSpec>("Doc"),
    info<&ast::ImportSpec>("Name"), info<&ast::ImportSpec>("Path"),
    info<&ast::IncDecStmt>("X"), info<&ast::IndexExpr>("Index"), info<&ast::IndexExpr>("X"),
    info<&ast::IndexListExpr>("Indices"), info<&ast::IndexListExpr>("X"),
    info<&ast::InterfaceType>("Methods"), info<&ast::KeyValueExpr>("Key"),
    info<&ast::KeyValueExpr>("Value"), info<&ast::LabeledStmt>("Label"),
    info<&ast::LabeledStmt>("Stmt"), info<&ast::MapType>("Key"), info<&ast::MapType>("Value"),
    info<&ast::ParenExpr>("X"), info<&ast::RangeStmt>("Body"), info<&ast::RangeStmt>("Key"),
    info<&ast::RangeStmt>("Value"), info<&ast::RangeStmt>("X"),
    info<&ast::ReturnStmt>("Results"), info<&ast::SelectStmt>("Body"),
    info<&ast::SelectorExpr>("Sel"), info<&ast::SelectorExpr>("X"),
    info<&ast::SendStmt>("Chan"), info<&ast::SendStmt>("Value"), info<&ast::SliceExpr>("High"),
    info<&ast::SliceExpr>("Low"), info<&ast::SliceExpr>("Max"), info<&ast::SliceExpr>("X"),
    info<&ast::StarExpr>("X"), info<&ast::StructType>("Fields"),
    info<&ast::SwitchStmt>("Body"), info<&ast::SwitchStmt>("Init"),
    info<&ast::SwitchStmt>("Tag"), info<&ast::TypeAssertExpr>("Type"),
    info<&ast::TypeAssertExpr>("X"), info<&ast::TypeSpec>("Comment"),
    info<&ast::TypeSpec>("Doc"), info<&ast::TypeSpec>("Name"), info<&ast::TypeSpec>("Type"),
    info<&ast::TypeSpec>("TypeParams"), info<&ast::TypeSwitchStmt>("Assign"),
    info<&ast::TypeSwitchStmt>("Body"), info<&ast::TypeSwitchStmt>("Init"),
    info<&ast::UnaryExpr>("X"), info<&ast::ValueSpec>("Comment"), info<&ast::ValueSpec>("Doc"),
    info<&ast::ValueSpec>("Names"), info<&ast::ValueSpec>("Type"),
    info<&ast::ValueSpec>("Values")
]
