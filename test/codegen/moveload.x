// asmcheck
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/moveload.x
module codegen

struct MoveLoadBig {
    typ: int8,
    index: int64,
    str: string,
    pkg_id: string,
}

struct MoveLoadHandle<T> {
    value_field: &T,
}

export function (h: MoveLoadHandle<T>).value() -> T {
    return *h.value
}

struct MoveLoadS {
    h: MoveLoadHandle<MoveLoadBig>,
}

function move_load_field_via_value(s: MoveLoadS) -> int8 {
    return s.h.value().typ
}

function move_load_field_via_value_inline(ss: [MoveLoadS], i: integer) -> int8 {
    return ss[i & 7].h.value().typ
}
