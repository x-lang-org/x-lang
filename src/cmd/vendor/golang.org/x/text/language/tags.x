// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/language/tags.go
module language

import "golang.org/x/text/internal/language/compact"

// must_parse is like Parse, but panics if the given BCP 47 tag cannot be parsed.
// It simplifies safe initialization of Tag values.
export function must_parse(s: string) -> Tag {
    let (t, err) = parse(s)
    if err != nil {
        panic(err)
    }
    return t
}

// CanonType.must_parse is like Parse, but panics if the given BCP 47 tag cannot be parsed.
// It simplifies safe initialization of Tag values.
export function (c: CanonType).must_parse(s: string) -> Tag {
    let (t, err) = c.parse(s)
    if err != nil {
        panic(err)
    }
    return t
}

// must_parse_base is like ParseBase, but panics if the given base cannot be parsed.
// It simplifies safe initialization of Base values.
export function must_parse_base(s: string) -> Base {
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

let und_inner = Tag {}

export let und = Tag {}

export let afrikaans: Tag = compact::afrikaans as Tag

export let amharic: Tag = compact::amharic as Tag

export let arabic: Tag = compact::arabic as Tag

export let modern_standard_arabic: Tag = compact::modern_standard_arabic as Tag

export let azerbaijani: Tag = compact::azerbaijani as Tag

export let bulgarian: Tag = compact::bulgarian as Tag

export let bengali: Tag = compact::bengali as Tag

export let catalan: Tag = compact::catalan as Tag

export let czech: Tag = compact::czech as Tag

export let danish: Tag = compact::danish as Tag

export let german: Tag = compact::german as Tag

export let greek: Tag = compact::greek as Tag

export let english: Tag = compact::english as Tag

export let american_english: Tag = compact::american_english as Tag

export let british_english: Tag = compact::british_english as Tag

export let spanish: Tag = compact::spanish as Tag

export let european_spanish: Tag = compact::european_spanish as Tag

export let latin_american_spanish: Tag = compact::latin_american_spanish as Tag

export let estonian: Tag = compact::estonian as Tag

export let persian: Tag = compact::persian as Tag

export let finnish: Tag = compact::finnish as Tag

export let filipino: Tag = compact::filipino as Tag

export let french: Tag = compact::french as Tag

export let canadian_french: Tag = compact::canadian_french as Tag

export let gujarati: Tag = compact::gujarati as Tag

export let hebrew: Tag = compact::hebrew as Tag

export let hindi: Tag = compact::hindi as Tag

export let croatian: Tag = compact::croatian as Tag

export let hungarian: Tag = compact::hungarian as Tag

export let armenian: Tag = compact::armenian as Tag

export let indonesian: Tag = compact::indonesian as Tag

export let icelandic: Tag = compact::icelandic as Tag

export let italian: Tag = compact::italian as Tag

export let japanese: Tag = compact::japanese as Tag

export let georgian: Tag = compact::georgian as Tag

export let kazakh: Tag = compact::kazakh as Tag

export let khmer: Tag = compact::khmer as Tag

export let kannada: Tag = compact::kannada as Tag

export let korean: Tag = compact::korean as Tag

export let kirghiz: Tag = compact::kirghiz as Tag

export let lao: Tag = compact::lao as Tag

export let lithuanian: Tag = compact::lithuanian as Tag

export let latvian: Tag = compact::latvian as Tag

export let macedonian: Tag = compact::macedonian as Tag

export let malayalam: Tag = compact::malayalam as Tag

export let mongolian: Tag = compact::mongolian as Tag

export let marathi: Tag = compact::marathi as Tag

export let malay: Tag = compact::malay as Tag

export let burmese: Tag = compact::burmese as Tag

export let nepali: Tag = compact::nepali as Tag

export let dutch: Tag = compact::dutch as Tag

export let norwegian: Tag = compact::norwegian as Tag

export let punjabi: Tag = compact::punjabi as Tag

export let polish: Tag = compact::polish as Tag

export let portuguese: Tag = compact::portuguese as Tag

export let brazilian_portuguese: Tag = compact::brazilian_portuguese as Tag

export let european_portuguese: Tag = compact::european_portuguese as Tag

export let romanian: Tag = compact::romanian as Tag

export let russian: Tag = compact::russian as Tag

export let sinhala: Tag = compact::sinhala as Tag

export let slovak: Tag = compact::slovak as Tag

export let slovenian: Tag = compact::slovenian as Tag

export let albanian: Tag = compact::albanian as Tag

export let serbian: Tag = compact::serbian as Tag

export let serbian_latin: Tag = compact::serbian_latin as Tag

export let swedish: Tag = compact::swedish as Tag

export let swahili: Tag = compact::swahili as Tag

export let tamil: Tag = compact::tamil as Tag

export let telugu: Tag = compact::telugu as Tag

export let thai: Tag = compact::thai as Tag

export let turkish: Tag = compact::turkish as Tag

export let ukrainian: Tag = compact::ukrainian as Tag

export let urdu: Tag = compact::urdu as Tag

export let uzbek: Tag = compact::uzbek as Tag

export let vietnamese: Tag = compact::vietnamese as Tag

export let chinese: Tag = compact::chinese as Tag

export let simplified_chinese: Tag = compact::simplified_chinese as Tag

export let traditional_chinese: Tag = compact::traditional_chinese as Tag

export let zulu: Tag = compact::zulu as Tag
