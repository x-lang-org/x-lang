// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug066.x
module bug066

export struct Scope {
    entries: {string: &Object},
}

export struct Type {
    scope: &Scope,
}

export struct Object {
    typ: &Type,
}

export function lookup(scope: &Scope) -> &Object {
    return scope.entries["foo"]
}
