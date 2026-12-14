// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/language/match.go
module language

import errors
import strings
import "golang.org/x/text/internal/language"

// A MatchOption configures a Matcher.
export type MatchOption = (&Matcher_inner) -> unit

// prefer_same_script will, in the absence of a match, result in the first
// preferred tag with the same script as a supported tag to match this supported
// tag. The default is currently true, but this may change in the future.
export function prefer_same_script(prefer_same: boolean) -> MatchOption {
    return function(mutable m: &Matcher_inner) {
        m.prefer_same_script = prefer_same
    }
}

// match_strings parses and matches the given strings until one of them matches
// the language in the Matcher. A string may be an Accept-Language header as
// handled by ParseAcceptLanguage. The default language is returned if no
// other language matched.
export function match_strings(m: Matcher, lang: [string]...) -> (Tag, integer) {
    let mutable tag = Tag {}
    let mutable index: integer = 0
    for accept in lang {
        let (desired, _, err) = parse_accept_language(accept)
        if err != nil {
            continue
        }
        {
            let (tag, index, conf) = m.match(desired...)
            if conf != NO {
                return (tag, index)
            }
        }
    }
    (tag, index, _) = m.match()
    return (tag, index)
}

// Matcher is the interface that wraps the Match method.
// Match returns the best match for any of the given tags, along with
// a unique index associated with the returned tag and a confidence
// score.
export interface Matcher {
    function match(t: [Tag]...) -> (Tag, integer, Confidence)
}

// comprehends reports the confidence score for a speaker of a given language
// to being able to comprehend the written form of an alternative language.
export function comprehends(speaker: Tag, alternative: Tag) -> Confidence {
    let (_, _, c) = new_matcher([alternative]).match(speaker)
    return c
}

// new_matcher returns a Matcher that matches an ordered list of preferred tags
// against a list of supported tags based on written intelligibility, closeness
// of dialect, equivalence of subtags and various other rules. It is initialized
// with the list of supported tags. The first element is used as the default
// value in case no match is found.
// Its Match method matches the first of the given Tags to reach a certain
// confidence threshold. The tags passed to Match should therefore be specified
// in order of preference. Extensions are ignored for matching.
// The index returned by the Match method corresponds to the index of the
// matched tag in t, but is augmented with the Unicode extension ('u')of the
// corresponding preferred tag. This allows user locale options to be passed
// transparently.
export function new_matcher(t: [Tag], options: [MatchOption]...) -> Matcher {
    return new_matcher_inner(t, options)
}

export function (mutable m: &Matcher_inner).match(want: [Tag]...) -> (Tag, integer, Confidence) {
    let mutable index: integer = 0
    let mutable c: Confidence = 0
    let mutable tt = language::Tag {}
    let mutable match: &HaveTag = nil
    let mutable w = language::Tag {}
    (match, w, c) = m.get_best(want...)
    if match != nil {
        (tt, index) = (match.tag, match.index)
    } else {
        tt = m.default_.tag
        if m.prefer_same_script {
            label 'outer:
            for w in want {
                let (script, _) = w.script()
                if script.script_id == 0 {
                    continue
                }
                for (i, h) in m.supported {
                    if script.script_id == h.max_script {
                        (tt, index) = (h.tag, i)
                        break 'outer
                    }
                }
            }
        }
    }
    if w.region_id != tt.region_id and w.region_id != 0 {
        if w.region_id != 0 and tt.region_id != 0 and tt.region_id.contains(w.region_id) {
            tt.region_id = w.region_id
            tt.remake_string()
        } else {
            {
                let r = w.region_id.string()
                if r.length() == 2 {
                    (tt, _) = tt.set_type_for_key("rg", strings::to_lower(r) + "zzzz")
                }
            }
        }
    }
    {
        let e = w.extensions()
        if e.length() > 0 {
            let mutable b = language::Builder {}
            b.set_tag(tt)
            for e in e {
                b.add_ext(e)
            }
            tt = b.make()
        }
    }
    return (make_tag(tt), index, c)
}

// err_missing_likely_tags_data indicates no information was available
// to compute likely values of missing tags.
export let err_missing_likely_tags_data = errors::new("missing likely tags data")

// Matcher_inner keeps a set of supported language tags, indexed by language.
struct Matcher_inner {
    default_: &HaveTag,
    supported: [&HaveTag],
    index: {language::Language: &MatchHeader},
    pass_settings: boolean,
    prefer_same_script: boolean,
}

// MatchHeader has the lists of tags for exact matches and matches based on
// maximized and canonicalized tags for a given language.
struct MatchHeader {
    have_tags: [&HaveTag],
    original: boolean,
}

// HaveTag holds a supported Tag and its maximized script and region. The maximized
// or canonicalized language is not stored as it is not needed during matching.
struct HaveTag {
    tag: language::Tag,
    index: integer,
    conf: Confidence,
    max_region: language::Region,
    max_script: language::Script,
    alt_script: language::Script,
    next_max: uint16,
}

function make_have_tag(tag: language::Tag, index: integer) -> (HaveTag, language::Language) {
    let mutable max = tag
    if tag.lang_id != 0 or tag.region_id != 0 or tag.script_id != 0 {
        (max, _) = canonicalize(ALL, max)
        (max, _) = max.maximize()
        max.remake_string()
    }
    return (HaveTag {
        tag: tag,
        index: index,
        conf: EXACT,
        max_region: max.region_id,
        max_script: max.script_id,
        alt_script: alt_script(max.lang_id, max.script_id),
        next_max: 0,
    }, max.lang_id)
}

// alt_script returns an alternative script that may match the given script with
// a low confidence.  At the moment, the langMatch data allows for at most one
// script to map to another and we rely on this to keep the code simple.
function alt_script(l: language::Language, s: language::Script) -> language::Script {
    for alt in match_script {
        if (alt.want_lang as language::Language == l or alt.have_lang as language::Language == l) and alt.have_script as language::Script == s {
            return alt.want_script as language::Script
        }
    }
    return 0
}

// MatchHeader.add_if_new adds a haveTag to the list of tags only if it is a unique tag.
// Tags that have the same maximized values are linked by index.
function (mutable h: &MatchHeader).add_if_new(mutable n: HaveTag, exact: boolean) {
    h.original = h.original or exact
    for v in h.have_tags {
        if equals_rest(v.tag, n.tag) {
            return
        }
    }
    for (i, v) in h.have_tags {
        if v.max_script == n.max_script and v.max_region == n.max_region and v.tag.variant_or_private_use_tags() == n.tag.variant_or_private_use_tags() {
            while h.have_tags[i].next_max != 0 {
                i = h.have_tags[i].next_max as integer
            }
            h.have_tags[i].next_max = h.have_tags.length() as uint16
            break
        }
    }
    h.have_tags = h.have_tags.appending(&n)
}

// Matcher.header returns the matchHeader for the given language. It creates one if
// it doesn't already exist.
function (mutable m: &Matcher_inner).header(l: language::Language) -> &MatchHeader {
    {
        let h = m.index[l]
        if h != nil {
            return h
        }
    }
    let h = &MatchHeader {}
    m.index[l] = h
    return h
}

function to_conf(d: uint8) -> Confidence {
    if d <= 10 {
        return HIGH
    }
    if d < 30 {
        return LOW
    }
    return NO
}

// new_matcher_inner builds an index for the given supported tags and returns it as
// a matcher. It also expands the index by considering various equivalence classes
// for a given tag.
function new_matcher_inner(mutable supported: [Tag], options: [MatchOption]) -> &Matcher_inner {
    let mutable m = &Matcher_inner { index: ({language::Language: &MatchHeader})::new(), prefer_same_script: true }
    for o in options {
        o(m)
    }
    if supported.length() == 0 {
        m.default_ = &HaveTag {}
        return m
    }
    for (i, tag) in supported {
        let tt = tag.tag()
        let (mutable pair, _) = make_have_tag(tt, i)
        m.header(tt.lang_id).add_if_new(pair, true)
        m.supported = m.supported.appending(&pair)
    }
    m.default_ = m.header(supported[0].lang()).have_tags[0]
    for (i, tag) in supported {
        let tt = tag.tag()
        let (pair, max) = make_have_tag(tt, i)
        if max != tt.lang_id {
            m.header(max).add_if_new(pair, true)
        }
    }
    let update = function(want: uint16, have: uint16, conf: Confidence) {
        {
            let hh = m.index[have as language::Language]
            if hh != nil {
                if not hh.original {
                    return
                }
                let mutable hw = m.header(want as language::Language)
                for ht in hh.have_tags {
                    let mutable v = *ht
                    if conf < v.conf {
                        v.conf = conf
                    }
                    v.next_max = 0
                    if v.alt_script != 0 {
                        v.alt_script = alt_script(want as language::Language, v.max_script)
                    }
                    hw.add_if_new(v, conf == EXACT and hh.original)
                }
            }
        }
    }
    for ml in match_lang {
        update(ml.want, ml.have, to_conf(ml.distance))
        if not ml.oneway {
            update(ml.have, ml.want, to_conf(ml.distance))
        }
    }
    for (i, lm) in language::alias_map {
        let mutable conf = EXACT
        if language::alias_types[i] != language::MACRO {
            if not is_exact_equivalent(lm.from as language::Language) {
                conf = HIGH
            }
            update(lm.to, lm.from, conf)
        }
        update(lm.from, lm.to, conf)
    }
    return m
}

// Matcher.get_best gets the best matching tag in m for any of the given tags, taking into
// account the order of preference of the given tags.
function (m: &Matcher_inner).get_best(mutable want: [Tag]...) -> (&HaveTag, language::Tag, Confidence) {
    let mutable best = BestMatch {}
    for (i, ww) in want {
        let mutable w = ww.tag()
        let mutable max = language::Tag {}
        let mutable h = m.index[w.lang_id]
        if w.lang_id != 0 {
            if h == nil {
                continue
            }
            (max, _) = canonicalize(LEGACY | DEPRECATED | MACRO, w)
            if w.region_id != max.region_id {
                w.region_id = max.region_id
            }
            (max, _) = max.maximize()
        } else {
            if h != nil {
                for i in 0..<h.have_tags.length() {
                    let have = h.have_tags[i]
                    if equals_rest(have.tag, w) {
                        return (have, w, EXACT)
                    }
                }
            }
            if w.script_id == 0 and w.region_id == 0 {
                continue
            }
            (max, _) = w.maximize()
            {
                h = m.index[max.lang_id]
                if h == nil {
                    continue
                }
            }
        }
        let mutable pin = true
        for t in want[i + 1..] {
            if w.lang_id == t.lang() {
                pin = false
                break
            }
        }
        for i in 0..<h.have_tags.length() {
            let mutable have = h.have_tags[i]
            best.update(have, w, max.script_id, max.region_id, pin)
            if best.conf == EXACT {
                while have.next_max != 0 {
                    have = h.have_tags[have.next_max]
                    best.update(have, w, max.script_id, max.region_id, pin)
                }
                return (best.have, best.want, best.conf)
            }
        }
    }
    if best.conf <= NO {
        if want.length() != 0 {
            return (nil, want[0].tag(), NO)
        }
        return (nil, language::Tag {}, NO)
    }
    return (best.have, best.want, best.conf)
}

// BestMatch accumulates the best match so far.
struct BestMatch {
    have: &HaveTag,
    want: language::Tag,
    conf: Confidence,
    pinned_region: language::Region,
    pin_language: boolean,
    same_region_group: boolean,
    orig_lang: boolean,
    orig_reg: boolean,
    paradigm_reg: boolean,
    reg_group_dist: uint8,
    orig_script: boolean,
}

// BestMatch.update updates the existing best match if the new pair is considered to be a
// better match. To determine if the given pair is a better match, it first
// computes the rough confidence level. If this surpasses the current match, it
// will replace it and update the tie-breaker rule cache. If there is a tie, it
// proceeds with applying a series of tie-breaker rules. If there is no
// conclusive winner after applying the tie-breaker rules, it leaves the current
// match as the preferred match.
// If pin is true and have and tag are a strong match, it will henceforth only
// consider matches for this language. This corresponds to the idea that most
// users have a strong preference for the first defined language. A user can
// still prefer a second language over a dialect of the preferred language by
// explicitly specifying dialects, e.g. "en, nl, en-GB". In this case pin should
// be false.
function (mutable m: &BestMatch).update(have: &HaveTag, tag: language::Tag, max_script: language::Script, max_region: language::Region, pin: boolean) {
    let mutable c = have.conf
    if c < m.conf {
        return
    }
    if m.pin_language and tag.lang_id != m.want.lang_id {
        return
    }
    if tag.lang_id == m.want.lang_id and m.same_region_group {
        let (_, same_group) = region_group_dist(m.pinned_region, have.max_region, have.max_script, m.want.lang_id)
        if not same_group {
            return
        }
    }
    if c == EXACT and have.max_script == max_script {
        m.pin_language = pin
    }
    if equals_rest(have.tag, tag) {
    } else if have.max_script != max_script {
        if LOW < m.conf or have.alt_script != max_script {
            return
        }
        c = LOW
    } else if have.max_region != max_region {
        if HIGH < c {
            c = HIGH
        }
    }
    let mutable beaten = false
    if c != m.conf {
        if c < m.conf {
            return
        }
        beaten = true
    }
    let orig_lang = have.tag.lang_id == tag.lang_id and tag.lang_id != 0
    if not beaten and m.orig_lang != orig_lang {
        if m.orig_lang {
            return
        }
        beaten = true
    }
    let orig_reg = have.tag.region_id == tag.region_id and tag.region_id != 0
    if not beaten and m.orig_reg != orig_reg {
        if m.orig_reg {
            return
        }
        beaten = true
    }
    let (reg_group_dist, same_group) = region_group_dist(have.max_region, max_region, max_script, tag.lang_id)
    if not beaten and m.reg_group_dist != reg_group_dist {
        if reg_group_dist > m.reg_group_dist {
            return
        }
        beaten = true
    }
    let paradigm_reg = is_paradigm_locale(tag.lang_id, have.max_region)
    if not beaten and m.paradigm_reg != paradigm_reg {
        if not paradigm_reg {
            return
        }
        beaten = true
    }
    let orig_script = have.tag.script_id == tag.script_id and tag.script_id != 0
    if not beaten and m.orig_script != orig_script {
        if m.orig_script {
            return
        }
        beaten = true
    }
    if beaten {
        m.have = have
        m.want = tag
        m.conf = c
        m.pinned_region = max_region
        m.same_region_group = same_group
        m.orig_lang = orig_lang
        m.orig_reg = orig_reg
        m.paradigm_reg = paradigm_reg
        m.orig_script = orig_script
        m.reg_group_dist = reg_group_dist
    }
}

function is_paradigm_locale(lang: language::Language, r: language::Region) -> boolean {
    for e in paradigm_locales {
        if e[0] as language::Language == lang and (r == e[1] as language::Region or r == e[2] as language::Region) {
            return true
        }
    }
    return false
}

// region_group_dist computes the distance between two regions based on their
// CLDR grouping.
function region_group_dist(a: language::Region, b: language::Region, script: language::Script, lang: language::Language) -> (uint8, boolean) {
    const DEFAULT_DISTANCE = 4
    let a_group = (region_to_groups[a] as uint) << 1
    let b_group = (region_to_groups[b] as uint) << 1
    for ri in match_region {
        if ri.lang as language::Language == lang and (ri.script == 0 or ri.script as language::Script == script) {
            let group = (1 << (ri.group & ~(0x80 as byte))) as uint
            if 0x80 & ri.group == 0 {
                if a_group & b_group & group != 0 {
                    return (ri.distance, ri.distance == DEFAULT_DISTANCE)
                }
            } else {
                if (a_group | b_group) & group == 0 {
                    return (ri.distance, ri.distance == DEFAULT_DISTANCE)
                }
            }
        }
    }
    return (DEFAULT_DISTANCE, true)
}

// equals_rest compares everything except the language.
function equals_rest(a: language::Tag, b: language::Tag) -> boolean {
    return a.script_id == b.script_id and a.region_id == b.region_id and a.variant_or_private_use_tags() == b.variant_or_private_use_tags()
}

// is_exact_equivalent returns true if canonicalizing the language will not alter
// the script or region of a tag.
function is_exact_equivalent(l: language::Language) -> boolean {
    for o in not_equivalent {
        if o == l {
            return false
        }
    }
    return true
}

let mutable not_equivalent: [language::Language] = nil

function init() {
    for lm in language::alias_map {
        let mutable tag = language::Tag { lang_id: lm.from as language::Language }
        {
            (tag, _) = canonicalize(ALL, tag)
            if tag.script_id != 0 or tag.region_id != 0 {
                not_equivalent = not_equivalent.appending(lm.from as language::Language)
            }
        }
    }
    for (i, v) in paradigm_locales {
        let t = language::Tag { lang_id: v[0] as language::Language }
        let (max, _) = t.maximize()
        if v[1] == 0 {
            paradigm_locales[i][1] = max.region_id as uint16
        }
        if v[2] == 0 {
            paradigm_locales[i][2] = max.region_id as uint16
        }
    }
}
