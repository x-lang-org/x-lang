// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/internal/language/match.go
module language

import errors

type ScriptRegionFlags = uint8

const IS_LIST = 1

const SCRIPT_IN_FROM = 2

const REGION_IN_FROM = 4

function (mutable t: &Tag).set_undefined_lang(id: Language) {
    if t.lang_id == 0 {
        t.lang_id = id
    }
}

function (mutable t: &Tag).set_undefined_script(id: Script) {
    if t.script_id == 0 {
        t.script_id = id
    }
}

function (mutable t: &Tag).set_undefined_region(id: Region) {
    if t.region_id == 0 or t.region_id.contains(id) {
        t.region_id = id
    }
}

// err_missing_likely_tags_data indicates no information was available
// to compute likely values of missing tags.
export let err_missing_likely_tags_data = errors::new("missing likely tags data")

// Tag.add_likely_subtags sets subtags to their most likely value, given the locale.
// In most cases this means setting fields for unknown values, but in some
// cases it may alter a value.  It returns an ErrMissingLikelyTagsData error
// if the given locale cannot be expanded.
function (t: Tag).add_likely_subtags() -> (Tag, Error) {
    let (mutable id, err) = add_tags(t)
    if err != nil {
        return (t, err)
    } else if id.equal_tags(t) {
        return (t, nil)
    }
    id.remake_string()
    return (id, nil)
}

// specialize_region attempts to specialize a group region.
function specialize_region(mutable t: &Tag) -> boolean {
    {
        let i = region_inclusion[t.region_id]
        if i < N_REGION_GROUPS {
            let x = likely_region_group[i]
            if x.lang as Language == t.lang_id and x.script as Script == t.script_id {
                t.region_id = x.region as Region
            }
            return true
        }
    }
    return false
}

// Tag.maximize returns a new tag with missing tags filled in.
export function (t: Tag).maximize() -> (Tag, Error) {
    return add_tags(t)
}

function add_tags(mutable t: Tag) -> (Tag, Error) {
    if t.is_private_use() {
        return (t, nil)
    }
    if t.script_id != 0 and t.region_id != 0 {
        if t.lang_id != 0 {
            specialize_region(&t)
            return (t, nil)
        }
        let mutable list = likely_region[t.region_id..<t.region_id + 1]
        {
            let x = list[0]
            if x.flags & IS_LIST != 0 {
                list = likely_region_list[x.lang..<x.lang + (x.script as uint16)]
            }
        }
        for x in list {
            if x.script as Script == t.script_id {
                t.set_undefined_lang(x.lang as Language)
                return (t, nil)
            }
        }
    }
    if t.lang_id != 0 {
        if t.lang_id < LANG_NO_INDEX_OFFSET {
            let x = likely_lang[t.lang_id]
            if x.flags & IS_LIST != 0 {
                let list = likely_lang_list[x.region..<x.region + (x.script as uint16)]
                if t.script_id != 0 {
                    for x in list {
                        if x.script as Script == t.script_id and x.flags & SCRIPT_IN_FROM != 0 {
                            t.set_undefined_region(x.region as Region)
                            return (t, nil)
                        }
                    }
                } else if t.region_id != 0 {
                    let mutable count = 0
                    let mutable good_script = true
                    let mutable tt = t
                    for x in list {
                        if x.flags & SCRIPT_IN_FROM == 0 and t.region_id.contains(x.region as Region) {
                            tt.region_id = x.region as Region
                            tt.set_undefined_script(x.script as Script)
                            good_script = good_script and tt.script_id == x.script as Script
                            count += 1
                        }
                    }
                    if count == 1 {
                        return (tt, nil)
                    }
                    if good_script {
                        t.script_id = tt.script_id
                    }
                }
            }
        }
    } else {
        if t.script_id != 0 {
            let x = likely_script[t.script_id]
            if x.region != 0 {
                t.set_undefined_region(x.region as Region)
                t.set_undefined_lang(x.lang as Language)
                return (t, nil)
            }
        }
        if t.region_id != 0 {
            {
                let i = region_inclusion[t.region_id]
                if i < N_REGION_GROUPS {
                    let x = likely_region_group[i]
                    if x.region != 0 {
                        t.set_undefined_lang(x.lang as Language)
                        t.set_undefined_script(x.script as Script)
                        t.region_id = x.region as Region
                    }
                } else {
                    let mutable x = likely_region[t.region_id]
                    if x.flags & IS_LIST != 0 {
                        x = likely_region_list[x.lang]
                    }
                    if x.script != 0 and x.flags != SCRIPT_IN_FROM {
                        t.set_undefined_lang(x.lang as Language)
                        t.set_undefined_script(x.script as Script)
                        return (t, nil)
                    }
                }
            }
        }
    }
    if t.lang_id < LANG_NO_INDEX_OFFSET {
        let mutable x = likely_lang[t.lang_id]
        if x.flags & IS_LIST != 0 {
            x = likely_lang_list[x.region]
        }
        if x.region != 0 {
            t.set_undefined_script(x.script as Script)
            t.set_undefined_region(x.region as Region)
        }
        specialize_region(&t)
        if t.lang_id == 0 {
            t.lang_id = EN
        }
        return (t, nil)
    }
    return (t, err_missing_likely_tags_data)
}

function (mutable t: &Tag).set_tags_from(id: Tag) {
    t.lang_id = id.lang_id
    t.script_id = id.script_id
    t.region_id = id.region_id
}

// Tag.minimize removes the region or script subtags from t such that
// t.addLikelySubtags() == t.minimize().addLikelySubtags().
function (mutable t: Tag).minimize() -> (Tag, Error) {
    let mutable err: Error = nil
    (t, err) = minimize_tags(t)
    if err != nil {
        return (t, err)
    }
    t.remake_string()
    return (t, nil)
}

// minimize_tags mimics the behavior of the ICU 51 C implementation.
function minimize_tags(mutable t: Tag) -> (Tag, Error) {
    if t.equal_tags(und) {
        return (t, nil)
    }
    let (max, err) = add_tags(t)
    if err != nil {
        return (t, err)
    }
    for id in ([Tag; 3]) { Tag { lang_id: t.lang_id }, Tag { lang_id: t.lang_id, region_id: t.region_id }, Tag { lang_id: t.lang_id, script_id: t.script_id } } {
        {
            let (x, err) = add_tags(id)
            if err == nil and max.equal_tags(x) {
                t.set_tags_from(id)
                break
            }
        }
    }
    return (t, nil)
}
