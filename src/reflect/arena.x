// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.arenas

// X 0.0.2 — src/reflect/arena.x
module reflect

import arena
import unsafe as _

//x:linkname arena_new reflect.ArenaNew
// arena_new returns a [Value] representing a pointer to a new zero value for the
// specified type, allocating storage for it in the provided arena. That is,
// the returned Value's Type is [PointerTo](typ).
export function arena_new(a: &arena::Arena, typ: Type) -> Value {
    return value_of(arena_new_inner(a, pointer_to(typ)))
}

//x:linkname arena_new_inner reflect.arena_New
extern function arena_new_inner(a: &arena::Arena, typ: any) -> any
