// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build icu

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/cases/icu.go
module cases

import "C" as c
import unsafe

function do_icu(tag: string, caser: string, input: string) -> string {
    let mutable err = c::u_error_code(0)
    let loc = c::c_string(tag)
    let cm = c::ucasemap_open(loc, c::uint32_t(0), &err)
    let mutable buf = ([byte])::with_length(input.length() * 4)
    let dst = (*c::char)((&buf[0]) as unsafe::Pointer)
    let src = c::c_string(input)
    let mutable cn = c::int32_t(0)
    when caser is {
        "fold" => {
            cn = c::ucasemap_utf8_fold_case(cm, dst, c::int32_t(buf.length()), src, c::int32_t(input.length()), &err)
        }
        "lower" => {
            cn = c::ucasemap_utf8_to_lower(cm, dst, c::int32_t(buf.length()), src, c::int32_t(input.length()), &err)
        }
        "upper" => {
            cn = c::ucasemap_utf8_to_upper(cm, dst, c::int32_t(buf.length()), src, c::int32_t(input.length()), &err)
        }
        "title" => {
            cn = c::ucasemap_utf8_to_title(cm, dst, c::int32_t(buf.length()), src, c::int32_t(input.length()), &err)
        }
    }
    return buf[..<cn] as string
}
