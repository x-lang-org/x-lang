// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/internal/language/tags.go
module language

// must_parse is like Parse, but panics if the given BCP 47 tag cannot be parsed.
// It simplifies safe initialization of Tag values.
export function must_parse(s: string) -> Tag {
    let (t, err) = parse(s)
    if err != nil {
        panic(err)
    }
    return t
}

// must_parse_base is like ParseBase, but panics if the given base cannot be parsed.
// It simplifies safe initialization of Base values.
export function must_parse_base(s: string) -> Language {
    let (b, err) = parse_base(s)
    if err != nil {
        panic(err)
    }
    return b
}

// must_parse_script is like ParseScript, but panics if the given script cannot be
// parsed. It simplifies safe initialization of Script values.
export function must_parse_script(s: string) -> Script {
    let (scr, err) = parse_script(s)
    if err != nil {
        panic(err)
    }
    return scr
}

// must_parse_region is like ParseRegion, but panics if the given region cannot be
// parsed. It simplifies safe initialization of Region values.
export function must_parse_region(s: string) -> Region {
    let (r, err) = parse_region(s)
    if err != nil {
        panic(err)
    }
    return r
}

// und is the root language.
export let mutable und = Tag {}
