// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package internal contains non-exported functionality that are used by
// packages in the text repository.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/internal/internal.go
module internal

import sort
import "golang.org/x/text/language"

// sort_tags sorts tags in place.
export function sort_tags(tags: [language::Tag]) {
    sort::sort(tags as Sorter)
}

type Sorter = [language::Tag]

export function (s: Sorter).len() -> integer {
    return s.length()
}

export function (mutable s: Sorter).swap(i: integer, j: integer) {
    (s[i], s[j]) = (s[j], s[i])
}

export function (s: Sorter).less(i: integer, j: integer) -> boolean {
    return s[i].string() < s[j].string()
}

// unique_tags sorts and filters duplicate tags in place and returns a slice with
// only unique tags.
export function unique_tags(mutable tags: [language::Tag]) -> [language::Tag] {
    if tags.length() <= 1 {
        return tags
    }
    sort_tags(tags)
    let mutable k = 0
    {
        let mutable i = 1
        while i < tags.length() {
            if tags[k].string() < tags[i].string() {
                k += 1
                tags[k] = tags[i]
            }
            i += 1
        }
    }
    return tags[..<k + 1]
}
