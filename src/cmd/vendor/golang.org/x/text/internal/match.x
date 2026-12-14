// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/internal/match.go
module internal

import "golang.org/x/text/language"

// new_inheritance_matcher returns a matcher that matches based on the inheritance
// chain.
// The matcher uses canonicalization and the parent relationship to find a
// match. The resulting match will always be either Und or a language with the
// same language and script as the requested language. It will not match
// languages for which there is understood to be mutual or one-directional
// intelligibility.
// A Match will indicate an Exact match if the language matches after
// canonicalization and High if the matched tag is a parent.
export function new_inheritance_matcher(t: [language::Tag]) -> &InheritanceMatcher {
    let mutable tags = &InheritanceMatcher { index: ({language::Tag: integer})::new() }
    for (i, tag) in t {
        let (mutable ct, err) = language::ALL.canonicalize(tag)
        if err != nil {
            ct = tag
        }
        tags.index[ct] = i
    }
    return tags
}

export struct InheritanceMatcher {
    index: {language::Tag: integer},
}

export function (m: InheritanceMatcher).match(want: [language::Tag]...) -> (language::Tag, integer, language::Confidence) {
    for t in want {
        let (mutable ct, err) = language::ALL.canonicalize(t)
        if err != nil {
            ct = t
        }
        let mutable conf = language::EXACT
        loop {
            {
                let (index, ok) = m.index[ct]
                if ok {
                    return (ct, index, conf)
                }
            }
            if ct == language::und {
                break
            }
            ct = ct.parent()
            conf = language::HIGH
        }
    }
    return (language::und, 0, language::NO)
}
