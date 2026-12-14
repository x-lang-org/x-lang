// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/tags_test.go
module json

import testing

export function test_tag_parsing(mutable t: &testing::T) {
    let (name, opts) = parse_tag("field,foobar,foo")
    if name != "field" {
        t.common.fatalf("name = %q, want field", name)
    }
    for tt in [struct { opt: string, want: boolean } { opt: "foobar", want: true }, struct { opt: string, want: boolean } { opt: "foo", want: true }, struct { opt: string, want: boolean } { opt: "bar", want: false }] {
        if opts.contains(tt.opt) != tt.want {
            t.common.errorf("Contains(%q) = %v, want %v", tt.opt, not tt.want, tt.want)
        }
    }
}
