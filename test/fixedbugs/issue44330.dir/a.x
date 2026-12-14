// Copyright 2021 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue44330.dir/a.x
module a

export struct Table {
    export column_separator: boolean,
    export row_separator: boolean,
    export column_resizer: () -> unit,
}

export function new_table() -> &Table {
    return &Table { column_separator: true, row_separator: true, column_resizer: function() {
    } }
}
