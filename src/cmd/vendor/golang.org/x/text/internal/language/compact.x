// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/internal/language/compact.go
module language

// CompactCoreInfo is a compact integer with the three core tags encoded.
export type CompactCoreInfo = uint32

// get_compact_core generates a uint32 value that is guaranteed to be unique for
// different language, region, and script values.
export function get_compact_core(t: Tag) -> (CompactCoreInfo, boolean) {
    let mutable cci: CompactCoreInfo = 0
    if t.lang_id > LANG_NO_INDEX_OFFSET {
        return (0, false)
    }
    cci |= (t.lang_id as CompactCoreInfo) << (8 + 12)
    cci |= (t.script_id as CompactCoreInfo) << 12
    cci |= t.region_id as CompactCoreInfo
    return (cci, true)
}

// CompactCoreInfo.tag generates a tag from c.
export function (c: CompactCoreInfo).tag() -> Tag {
    return Tag { lang_id: (c >> 20) as Language, region_id: (c & 0x3ff) as Region, script_id: ((c >> 12) as Script) & 0xff }
}
