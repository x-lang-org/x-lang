// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/noder/codes.go
module noder

import internal.pkgbits

// A codeStmt distinguishes among statement encodings.
type CodeStmt = integer

export function (c: CodeStmt).marker() -> pkgbits::SyncMarker {
    return pkgbits::SYNC_STMT1
}

export function (c: CodeStmt).value() -> integer {
    return c as integer
}

const STMT_END: CodeStmt = 0

const STMT_LABEL: CodeStmt = 1

const STMT_BLOCK: CodeStmt = 2

const STMT_EXPR: CodeStmt = 3

const STMT_SEND: CodeStmt = 4

const STMT_ASSIGN: CodeStmt = 5

const STMT_ASSIGN_OP: CodeStmt = 6

const STMT_INC_DEC: CodeStmt = 7

const STMT_BRANCH: CodeStmt = 8

const STMT_CALL: CodeStmt = 9

const STMT_RETURN: CodeStmt = 10

const STMT_IF: CodeStmt = 11

const STMT_FOR: CodeStmt = 12

const STMT_SWITCH: CodeStmt = 13

const STMT_SELECT: CodeStmt = 14

// A codeExpr distinguishes among expression encodings.
type CodeExpr = integer

export function (c: CodeExpr).marker() -> pkgbits::SyncMarker {
    return pkgbits::SYNC_EXPR
}

export function (c: CodeExpr).value() -> integer {
    return c as integer
}

const EXPR_CONST: CodeExpr = 0

const EXPR_LOCAL: CodeExpr = 1

const EXPR_GLOBAL: CodeExpr = 2

const EXPR_COMP_LIT: CodeExpr = 3

const EXPR_FUNC_LIT: CodeExpr = 4

const EXPR_FIELD_VAL: CodeExpr = 5

const EXPR_METHOD_VAL: CodeExpr = 6

const EXPR_METHOD_EXPR: CodeExpr = 7

const EXPR_INDEX: CodeExpr = 8

const EXPR_SLICE: CodeExpr = 9

const EXPR_ASSERT: CodeExpr = 10

const EXPR_UNARY_OP: CodeExpr = 11

const EXPR_BINARY_OP: CodeExpr = 12

const EXPR_CALL: CodeExpr = 13

const EXPR_CONVERT: CodeExpr = 14

const EXPR_NEW: CodeExpr = 15

const EXPR_MAKE: CodeExpr = 16

const EXPR_SIZEOF: CodeExpr = 17

const EXPR_ALIGNOF: CodeExpr = 18

const EXPR_OFFSETOF: CodeExpr = 19

const EXPR_ZERO: CodeExpr = 20

const EXPR_FUNC_INST: CodeExpr = 21

const EXPR_RECV: CodeExpr = 22

const EXPR_RESHAPE: CodeExpr = 23

const EXPR_RUNTIME_BUILTIN: CodeExpr = 24

type CodeAssign = integer

export function (c: CodeAssign).marker() -> pkgbits::SyncMarker {
    return pkgbits::SYNC_ASSIGN
}

export function (c: CodeAssign).value() -> integer {
    return c as integer
}

const ASSIGN_BLANK: CodeAssign = 0

const ASSIGN_DEF: CodeAssign = 1

const ASSIGN_EXPR: CodeAssign = 2

// A codeDecl distinguishes among declaration encodings.
type CodeDecl = integer

export function (c: CodeDecl).marker() -> pkgbits::SyncMarker {
    return pkgbits::SYNC_DECL
}

export function (c: CodeDecl).value() -> integer {
    return c as integer
}

const DECL_END: CodeDecl = 0

const DECL_FUNC: CodeDecl = 1

const DECL_METHOD: CodeDecl = 2

const DECL_VAR: CodeDecl = 3

const DECL_OTHER: CodeDecl = 4
