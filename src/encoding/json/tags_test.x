// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !goexperiment.jsonv2

// X 0.0.2 — src/encoding/json/tags_test.x
module json

import testing

export function test_tag_parsing(mutable t: &testing::T) {
    let (name, opts) = parse_tag("field,foobar,foo")
    if name != "field" {
        t.fatalf("name = %q, want field", name)
    }
    for tt in (([struct { opt: string, want: boolean }]) { struct { opt: string, want: boolean } { opt: "foobar", want: true }, struct { opt: string, want: boolean } { opt: "foo", want: true }, struct { opt: string, want: boolean } { opt: "bar", want: false } }) {
        if opts.contains(tt.opt) != tt.want {
            t.errorf("Contains(%q) = %v, want %v", tt.opt, not tt.want, tt.want)
        }
    }
}
