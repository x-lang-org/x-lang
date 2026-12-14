// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package compact defines a compact representation of language tags.
//
// Common language tags (at least all for which locale information is defined
// in CLDR) are assigned a unique index. Each Tag is associated with such an
// ID for selecting language-related resources (such as translations) as well
// as one for selecting regional defaults (currency, number formatting, etc.)
//
// It may want to export this functionality at some point, but at this point
// this is only available for use within x/text.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/internal/language/compact/compact.go
module compact

import sort
import strings
import "golang.org/x/text/internal/language"

// ID is an integer identifying a single tag.
export type ID = uint16

function get_core_index(t: language::Tag) -> (ID, boolean) {
    let mutable ok: boolean = false
    let mutable cci: language::CompactCoreInfo = 0
    (cci, ok) = language::get_compact_core(t)
    if not ok {
        return (0, false)
    }
    let i = sort::search(core_tags.length(), function(i: integer) -> boolean {
        return cci <= core_tags[i]
    })
    if i == core_tags.length() or core_tags[i] != cci {
        return (0, false)
    }
    return (i as ID, true)
}

// ID.parent returns the ID of the parent or the root ID if id is already the root.
export function (id: ID).parent() -> ID {
    return parents[id]
}

// ID.tag converts id to an internal language Tag.
export function (id: ID).tag() -> language::Tag {
    if id as integer >= core_tags.length() {
        return special_tags[(id as integer) - core_tags.length()]
    }
    return core_tags[id].tag()
}

let mutable special_tags: [language::Tag] = nil

function init() {
    let tags = strings::split(SPECIAL_TAGS_STR, " ")
    special_tags = ([language::Tag])::with_length(tags.length())
    for (i, t) in tags {
        special_tags[i] = language::must_parse(t)
    }
}
