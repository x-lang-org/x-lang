// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build go1.25

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/typesinternal/varkind.go
module typesinternal

import go.types

export alias VarKind = types::VarKind

export const PACKAGE_VAR = types::PACKAGE_VAR

export const LOCAL_VAR = types::LOCAL_VAR

export const RECV_VAR = types::RECV_VAR

export const PARAM_VAR = types::PARAM_VAR

export const RESULT_VAR = types::RESULT_VAR

export const FIELD_VAR = types::FIELD_VAR

export function get_var_kind(mutable v: &types::Var) -> VarKind {
    return v.kind()
}

export function set_var_kind(mutable v: &types::Var, kind: VarKind) {
    v.set_kind(kind)
}
