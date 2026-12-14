// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/tags.go
module json

import strings

// TagOptions is the string following a comma in a struct field's "json"
// tag, or the empty string. It does not include the leading comma.
type TagOptions = string

// parse_tag splits a struct field's json tag into its name and
// comma-separated options.
function parse_tag(mutable tag: string) -> (string, TagOptions) {
    let mutable opt: string = ""
    (tag, opt, _) = strings::cut(tag, ",")
    return (tag, opt as TagOptions)
}

// TagOptions.contains reports whether a comma-separated list of options
// contains a particular substr flag. substr must be surrounded by a
// string boundary or commas.
export function (o: TagOptions).contains(option_name: string) -> boolean {
    if o.length() == 0 {
        return false
    }
    let mutable s = o as string
    while s != "" {
        let mutable name: string = ""
        (name, s, _) = strings::cut(s, ",")
        if name == option_name {
            return true
        }
    }
    return false
}
