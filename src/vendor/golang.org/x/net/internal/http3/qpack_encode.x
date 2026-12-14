// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/http3/qpack_encode.go
module http3

import "golang.org/x/net/internal/httpcommon"

struct QpackEncoder {}

function (qe: &QpackEncoder).init() {
    static_table_once.do(init_static_table_maps)
}

// QpackEncoder.encode encodes a list of headers into a QPACK encoded field section.
// The headers func must produce the same headers on repeated calls,
// although the order may vary.
function (qe: &QpackEncoder).encode(headers: ((IndexType, string, string) -> unit) -> unit) -> [byte] {
    let mutable b: [byte] = nil
    b = append_prefixed_int(b, 0, 8, 0)
    b = append_prefixed_int(b, 0, 7, 0)
    headers(function(itype: IndexType, mutable name: string, value: string) {
        let mutable ascii: boolean = false
        (name, ascii) = httpcommon::lower_header(name)
        if not ascii {
            return
        }
        if itype == MAY_INDEX {
            {
                let (i, ok) = static_table_by_name_value[TableEntry { name: name, value: value }]
                if ok {
                    b = append_indexed_field_line(b, STATIC_TABLE, i)
                    return
                }
            }
        }
        {
            let (i, ok) = static_table_by_name[name]
            if ok {
                b = append_literal_field_line_with_name_reference(b, STATIC_TABLE, itype, i, value)
            } else {
                b = append_literal_field_line_with_literal_name(b, itype, name, value)
            }
        }
    })
    return b
}
