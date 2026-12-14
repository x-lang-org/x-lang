// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types/goversion.go
module types

import fmt
import internal.goversion
import internal.lazyregexp
import log
import strconv
import cmd.compile.internal.base

// A lang is a language version broken into major and minor numbers.
struct Lang {
    major: integer,
    minor: integer,
}

// lang_want is the desired language version set by the -lang flag.
// If the -lang flag is not set, this is the zero value, meaning that
// any language version is supported.
let mutable lang_want = Lang {}

// allows_go_version reports whether local package is allowed
// to use Go version major.minor.
export function allows_go_version(major: integer, minor: integer) -> boolean {
    if lang_want.major == 0 and lang_want.minor == 0 {
        return true
    }
    return lang_want.major > major or (lang_want.major == major and lang_want.minor >= minor)
}

// parse_lang_flag verifies that the -lang flag holds a valid value, and
// exits if not. It initializes data used by AllowsGoVersion.
export function parse_lang_flag() {
    if base::flag.lang == "" {
        return
    }
    let mutable err: Error = nil
    (lang_want, err) = parse_lang(base::flag.lang)
    if err != nil {
        log::fatalf("invalid value %q for -lang: %v", base::flag.lang, err)
    }
    {
        let def = current_lang()
        if base::flag.lang != def {
            let (def_vers, err) = parse_lang(def)
            if err != nil {
                log::fatalf("internal error parsing default lang %q: %v", def, err)
            }
            if lang_want.major > def_vers.major or (lang_want.major == def_vers.major and lang_want.minor > def_vers.minor) {
                log::fatalf("invalid value %q for -lang: max known version is %q", base::flag.lang, def)
            }
        }
    }
}

// parse_lang parses a -lang option into a langVer.
function parse_lang(mutable s: string) -> (Lang, Error) {
    if s == "go1" {
        s = "go1.0"
    }
    let matches = go_version_re.find_string_submatch(s)
    if matches == nil {
        return (Lang {}, fmt::errorf("should be something like \"go1.12\""))
    }
    let (major, mutable err) = strconv::atoi(matches[1])
    if err != nil {
        return (Lang {}, err)
    }
    let mutable minor: integer = 0
    (minor, err) = strconv::atoi(matches[2])
    if err != nil {
        return (Lang {}, err)
    }
    return (Lang { major: major, minor: minor }, nil)
}

// current_lang returns the current language version.
function current_lang() -> string {
    return fmt::sprintf("go1.%d", goversion::VERSION)
}

// go_version_re is a regular expression that matches the valid
// arguments to the -lang flag.
let mutable go_version_re = lazyregexp::new("^go([1-9]\\d*)\\.(0|[1-9]\\d*)$")
