// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package edge defines identifiers for each field of an ast.Node
// struct type that refers to another Node.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/ast/edge/edge.x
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

let field_infos = ([FieldInfo; 105]) { FieldInfo {}, info<&ast::ArrayType>("elt"), info<&ast::ArrayType>("len"), info<&ast::AssignStmt>("lhs"), info<&ast::AssignStmt>("rhs"), info<&ast::BinaryExpr>("x"), info<&ast::BinaryExpr>("y"), info<&ast::BlockStmt>("list"), info<&ast::BranchStmt>("label"), info<&ast::CallExpr>("args"), info<&ast::CallExpr>("fun"), info<&ast::CaseClause>("body"), info<&ast::CaseClause>("list"), info<&ast::ChanType>("value"), info<&ast::CommClause>("body"), info<&ast::CommClause>("comm"), info<&ast::CommentGroup>("list"), info<&ast::CompositeLit>("elts"), info<&ast::CompositeLit>("type"), info<&ast::DeclStmt>("decl"), info<&ast::DeferStmt>("call"), info<&ast::Ellipsis>("elt"), info<&ast::ExprStmt>("x"), info<&ast::FieldList>("list"), info<&ast::Field>("comment"), info<&ast::Field>("doc"), info<&ast::Field>("names"), info<&ast::Field>("tag"), info<&ast::Field>("type"), info<&ast::File>("decls"), info<&ast::File>("doc"), info<&ast::File>("name"), info<&ast::ForStmt>("body"), info<&ast::ForStmt>("cond"), info<&ast::ForStmt>("init"), info<&ast::ForStmt>("post"), info<&ast::FuncDecl>("body"), info<&ast::FuncDecl>("doc"), info<&ast::FuncDecl>("name"), info<&ast::FuncDecl>("recv"), info<&ast::FuncDecl>("type"), info<&ast::FuncLit>("body"), info<&ast::FuncLit>("type"), info<&ast::FuncType>("params"), info<&ast::FuncType>("results"), info<&ast::FuncType>("type_params"), info<&ast::GenDecl>("doc"), info<&ast::GenDecl>("specs"), info<&ast::GoStmt>("call"), info<&ast::IfStmt>("body"), info<&ast::IfStmt>("cond"), info<&ast::IfStmt>("else"), info<&ast::IfStmt>("init"), info<&ast::ImportSpec>("comment"), info<&ast::ImportSpec>("doc"), info<&ast::ImportSpec>("name"), info<&ast::ImportSpec>("path"), info<&ast::IncDecStmt>("x"), info<&ast::IndexExpr>("index"), info<&ast::IndexExpr>("x"), info<&ast::IndexListExpr>("indices"), info<&ast::IndexListExpr>("x"), info<&ast::InterfaceType>("methods"), info<&ast::KeyValueExpr>("key"), info<&ast::KeyValueExpr>("value"), info<&ast::LabeledStmt>("label"), info<&ast::LabeledStmt>("stmt"), info<&ast::MapType>("key"), info<&ast::MapType>("value"), info<&ast::ParenExpr>("x"), info<&ast::RangeStmt>("body"), info<&ast::RangeStmt>("key"), info<&ast::RangeStmt>("value"), info<&ast::RangeStmt>("x"), info<&ast::ReturnStmt>("results"), info<&ast::SelectStmt>("body"), info<&ast::SelectorExpr>("sel"), info<&ast::SelectorExpr>("x"), info<&ast::SendStmt>("chan"), info<&ast::SendStmt>("value"), info<&ast::SliceExpr>("high"), info<&ast::SliceExpr>("low"), info<&ast::SliceExpr>("max"), info<&ast::SliceExpr>("x"), info<&ast::StarExpr>("x"), info<&ast::StructType>("fields"), info<&ast::SwitchStmt>("body"), info<&ast::SwitchStmt>("init"), info<&ast::SwitchStmt>("tag"), info<&ast::TypeAssertExpr>("type"), info<&ast::TypeAssertExpr>("x"), info<&ast::TypeSpec>("comment"), info<&ast::TypeSpec>("doc"), info<&ast::TypeSpec>("name"), info<&ast::TypeSpec>("type"), info<&ast::TypeSpec>("type_params"), info<&ast::TypeSwitchStmt>("assign"), info<&ast::TypeSwitchStmt>("body"), info<&ast::TypeSwitchStmt>("init"), info<&ast::UnaryExpr>("x"), info<&ast::ValueSpec>("comment"), info<&ast::ValueSpec>("doc"), info<&ast::ValueSpec>("names"), info<&ast::ValueSpec>("type"), info<&ast::ValueSpec>("values") }
