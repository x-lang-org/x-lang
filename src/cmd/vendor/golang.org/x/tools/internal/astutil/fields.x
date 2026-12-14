// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/astutil/fields.go
module astutil

import go.ast
import iter

// flat_fields 'flattens' an ast.FieldList, returning an iterator over each
// (name, field) combination in the list. For unnamed fields, the identifier is
// nil.
export function flat_fields(list: &ast::FieldList) -> iter::Seq2<&ast::Ident, &ast::Field> {
    return function(yield: (&ast::Ident, &ast::Field) -> boolean) {
        if list == nil {
            return
        }
        for field in list.list {
            if field.names.length() == 0 {
                if not yield(nil, field) {
                    return
                }
            } else {
                for name in field.names {
                    if not yield(name, field) {
                        return
                    }
                }
            }
        }
    }
}
