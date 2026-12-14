// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !go1.25

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/typesinternal/varkind_go124.go
module typesinternal

import go.types

export type VarKind = uint8

export const PACKAGE_VAR: VarKind = 1

export const LOCAL_VAR: VarKind = 2

export const RECV_VAR: VarKind = 3

export const PARAM_VAR: VarKind = 4

export const RESULT_VAR: VarKind = 5

export const FIELD_VAR: VarKind = 6

export function (kind: VarKind).string() -> string {
    return ([string; 7]) { "VarKind(0)", "PackageVar", "LocalVar", "RecvVar", "ParamVar", "ResultVar", "FieldVar" }[kind]
}

// get_var_kind returns an invalid VarKind.
export function get_var_kind(v: &types::Var) -> VarKind {
    return 0
}

// set_var_kind has no effect.
export function set_var_kind(v: &types::Var, kind: VarKind) {
}
