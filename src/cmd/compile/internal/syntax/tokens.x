// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/tokens.go
module syntax

export type Token = uint

alias Token_inner = Token

const EOF: Token_inner = 1

// names and literals
const NAME: Token_inner = 2

const LITERAL: Token_inner = 3

// operators and operations
// _Operator is excluding '*' (_Star)
const OPERATOR: Token_inner = 4

const ASSIGN_OP: Token_inner = 5

const INC_OP: Token_inner = 6

const ASSIGN: Token_inner = 7

const DEFINE: Token_inner = 8

const ARROW: Token_inner = 9

const STAR: Token_inner = 10

// delimiters
const LPAREN: Token_inner = 11

const LBRACK: Token_inner = 12

const LBRACE: Token_inner = 13

const RPAREN: Token_inner = 14

const RBRACK: Token_inner = 15

const RBRACE: Token_inner = 16

const COMMA: Token_inner = 17

const SEMI: Token_inner = 18

const COLON: Token_inner = 19

const DOT: Token_inner = 20

const DOT_DOT_DOT: Token_inner = 21

// keywords
const BREAK_inner: Token_inner = 22

const CASE: Token_inner = 23

const CHAN: Token_inner = 24

const CONST: Token_inner = 25

const CONTINUE_inner: Token_inner = 26

const DEFAULT: Token_inner = 27

const DEFER_inner: Token_inner = 28

const ELSE: Token_inner = 29

const FALLTHROUGH_inner: Token_inner = 30

const FOR: Token_inner = 31

const FUNC: Token_inner = 32

const GO_inner: Token_inner = 33

const GOTO_inner: Token_inner = 34

const IF: Token_inner = 35

const IMPORT: Token_inner = 36

const INTERFACE: Token_inner = 37

const MAP: Token_inner = 38

const PACKAGE: Token_inner = 39

const RANGE: Token_inner = 40

const RETURN: Token_inner = 41

const SELECT: Token_inner = 42

const STRUCT: Token_inner = 43

const SWITCH: Token_inner = 44

const TYPE: Token_inner = 45

const VAR: Token_inner = 46

// empty line comment to exclude it from .String
const TOKEN_COUNT: Token_inner = 47

// for BranchStmt
export const BREAK = BREAK_inner

export const CONTINUE = CONTINUE_inner

export const FALLTHROUGH = FALLTHROUGH_inner

export const GOTO = GOTO_inner

// for CallStmt
export const GO = GO_inner

export const DEFER = DEFER_inner

// contains reports whether tok is in tokset.
function contains(tokset: uint64, tok: Token_inner) -> boolean {
    return tokset & (1 << tok) != 0
}

export type LitKind = uint8

export const INT_LIT: LitKind = 0

export const FLOAT_LIT: LitKind = 1

export const IMAG_LIT: LitKind = 2

export const RUNE_LIT: LitKind = 3

export const STRING_LIT: LitKind = 4

export type Operator = uint

// DEF is the : in :=
export const DEF: Operator = 1

export const NOT: Operator = 2

export const RECV: Operator = 3

export const TILDE: Operator = 4

// precOrOr
export const OR_OR: Operator = 5

// precAndAnd
export const AND_AND: Operator = 6

// precCmp
export const EQL: Operator = 7

export const NEQ: Operator = 8

export const LSS: Operator = 9

export const LEQ: Operator = 10

export const GTR: Operator = 11

export const GEQ: Operator = 12

// precAdd
export const ADD: Operator = 13

export const SUB: Operator = 14

export const OR: Operator = 15

export const XOR: Operator = 16

// precMul
export const MUL: Operator = 17

export const DIV: Operator = 18

export const REM: Operator = 19

export const AND: Operator = 20

export const AND_NOT: Operator = 21

export const SHL: Operator = 22

export const SHR: Operator = 23

const PREC_OR_OR = 1

const PREC_AND_AND = 2

const PREC_CMP = 3

const PREC_ADD = 4

const PREC_MUL = 5
