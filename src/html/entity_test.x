// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/entity_test.go
module html

import testing
import unicode.utf8

export function test_entity_length(mutable t: &testing::T) {
    let (entity, entity2) = entity_maps()
    if entity.length() == 0 or entity2.length() == 0 {
        t.common.fatal("maps not loaded")
    }
    for (k, v) in entity {
        if 1 + k.length() < utf8::rune_len(v) {
            t.common.error("escaped entity &" + k + " is shorter than its UTF-8 encoding " + (v as string))
        }
        if k.length() > LONGEST_ENTITY_WITHOUT_SEMICOLON and k[k.length() - 1] != ';' {
            t.common.errorf("entity name %s is %d characters, but longestEntityWithoutSemicolon=%d", k, k.length(), LONGEST_ENTITY_WITHOUT_SEMICOLON)
        }
    }
    for (k, v) in entity2 {
        if 1 + k.length() < utf8::rune_len(v[0]) + utf8::rune_len(v[1]) {
            t.common.error("escaped entity &" + k + " is shorter than its UTF-8 encoding " + (v[0] as string) + (v[1] as string))
        }
    }
}
