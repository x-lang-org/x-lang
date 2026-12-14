// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/language/coverage.go
module language

import fmt
import sort
import "golang.org/x/text/internal/language"

// The Coverage interface is used to define the level of coverage of an
// internationalization service. Note that not all types are supported by all
// services. As lists may be generated on the fly, it is recommended that users
// of a Coverage cache the results.
export interface Coverage {
    function tags() -> [Tag]
    function base_languages() -> [Base]
    function scripts() -> [Script]
    function regions() -> [Region]
}

// supported defines a Coverage that lists all supported subtags. Tags
// always returns nil.
export let supported: Coverage = AllSubtags {}

struct AllSubtags {}

// AllSubtags.regions returns the list of supported regions. As all regions are in a
// consecutive range, it simply returns a slice of numbers in increasing order.
// The "undefined" region is not returned.
export function (s: AllSubtags).regions() -> [Region] {
    let mutable reg = ([Region])::with_length(language::NUM_REGIONS)
    for i in 0..<reg.length() {
        reg[i] = Region { region_id: (i + 1) as language::Region }
    }
    return reg
}

// AllSubtags.scripts returns the list of supported scripts. As all scripts are in a
// consecutive range, it simply returns a slice of numbers in increasing order.
// The "undefined" script is not returned.
export function (s: AllSubtags).scripts() -> [Script] {
    let mutable scr = ([Script])::with_length(language::NUM_SCRIPTS)
    for i in 0..<scr.length() {
        scr[i] = Script { script_id: (i + 1) as language::Script }
    }
    return scr
}

// AllSubtags.base_languages returns the list of all supported base languages. It generates
// the list by traversing the internal structures.
export function (s: AllSubtags).base_languages() -> [Base] {
    let bs = language::base_languages()
    let mutable base = ([Base])::with_length(bs.length())
    for (i, b) in bs {
        base[i] = Base { lang_id: b }
    }
    return base
}

// AllSubtags.tags always returns nil.
export function (s: AllSubtags).tags() -> [Tag] {
    return nil
}

// Coverage_inner is used by NewCoverage which is used as a convenient way for
// creating Coverage implementations for partially defined data. Very often a
// package will only need to define a subset of slices. coverage provides a
// convenient way to do this. Moreover, packages using NewCoverage, instead of
// their own implementation, will not break if later new slice types are added.
struct Coverage_inner {
    tags_field: () -> [Tag],
    bases: () -> [Base],
    scripts_field: () -> [Script],
    regions_field: () -> [Region],
}

export function (s: &Coverage_inner).tags() -> [Tag] {
    if s.tags_field == nil {
        return nil
    }
    return s.tags_field()
}

// Bases implements sort.Interface and is used to sort base languages.
type Bases = [Base]

export function (b: Bases).len() -> integer {
    return b.length()
}

export function (mutable b: Bases).swap(i: integer, j: integer) {
    (b[i], b[j]) = (b[j], b[i])
}

export function (b: Bases).less(i: integer, j: integer) -> boolean {
    return b[i].lang_id < b[j].lang_id
}

// Coverage.base_languages returns the result from calling s.bases if it is specified or
// otherwise derives the set of supported base languages from tags.
export function (mutable s: &Coverage_inner).base_languages() -> [Base] {
    if s.bases == nil {
        let tags = s.tags()
        if tags.length() == 0 {
            return nil
        }
        let mutable a = ([Base])::with_length(tags.length())
        for (i, t) in tags {
            a[i] = Base { lang_id: t.lang() as language::Language }
        }
        sort::sort(a as Bases)
        let mutable k = 0
        {
            let mutable i = 1
            while i < a.length() {
                if a[k] != a[i] {
                    k += 1
                    a[k] = a[i]
                }
                i += 1
            }
        }
        return a[..<k + 1]
    }
    return s.bases()
}

export function (s: &Coverage_inner).scripts() -> [Script] {
    if s.scripts_field == nil {
        return nil
    }
    return s.scripts_field()
}

export function (s: &Coverage_inner).regions() -> [Region] {
    if s.regions_field == nil {
        return nil
    }
    return s.regions_field()
}

// new_coverage returns a Coverage for the given lists. It is typically used by
// packages providing internationalization services to define their level of
// coverage. A list may be of type []T or func() []T, where T is either Tag,
// Base, Script or Region. The returned Coverage derives the value for Bases
// from Tags if no func or slice for []Base is specified. For other unspecified
// types the returned Coverage will return nil for the respective methods.
export function new_coverage(list: [any]...) -> Coverage {
    let mutable s = &Coverage_inner {}
    for x in list {
        {
            let v = x
            when v is {
                () -> [Base] as v => {
                    s.bases = v
                }
                () -> [Script] as v => {
                    s.scripts_field = v
                }
                () -> [Region] as v => {
                    s.regions_field = v
                }
                () -> [Tag] as v => {
                    s.tags_field = v
                }
                [Base] as v => {
                    s.bases = function() -> [Base] {
                        return v
                    }
                }
                [Script] as v => {
                    s.scripts_field = function() -> [Script] {
                        return v
                    }
                }
                [Region] as v => {
                    s.regions_field = function() -> [Region] {
                        return v
                    }
                }
                [Tag] as v => {
                    s.tags_field = function() -> [Tag] {
                        return v
                    }
                }
                _ => {
                    panic(fmt::sprintf("language: unsupported set type %T", v))
                }
            }
        }
    }
    return s
}
