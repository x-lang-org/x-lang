// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/load/godebug.x
module load

import errors
import fmt
import go.build
import internal.godebugs
import maps
import sort
import strconv
import strings
import cmd.go.internal.fips140
import cmd.go.internal.gover
import cmd.go.internal.modload

export let err_not_go_debug = errors::new("not //go:debug line")

export function parse_go_debug(text: string) -> (string, string, Error) {
    if not strings::has_prefix(text, "//go:debug") {
        return ("", "", err_not_go_debug)
    }
    let i = strings::index_any(text, " \t")
    if i < 0 {
        if strings::trim_space(text) == "//go:debug" {
            return ("", "", fmt::errorf("missing key=value"))
        }
        return ("", "", err_not_go_debug)
    }
    let (k, v, ok) = strings::cut(strings::trim_space(text[i..]), "=")
    if not ok {
        return ("", "", fmt::errorf("missing key=value"))
    }
    {
        let err = modload::check_godebug("//go:debug setting", k, v)
        if err != nil {
            return ("", "", err)
        }
    }
    return (k, v, nil)
}

function default_godebug_go_version(mutable ld: &modload::Loader, p: &Package) -> string {
    if not ld.enabled() {
        return "1.20"
    }
    if ld.root_mode == modload::NO_ROOT and p.package_public.module != nil {
        {
            let go_version = p.package_public.module.go_version
            if go_version != "" {
                return go_version
            }
        }
        return "1.20"
    }
    return ld.main_modules.go_version(ld)
}

// default_godebug returns the default GODEBUG setting for the main package p.
// When building a test binary, directives, testDirectives, and xtestDirectives
// list additional directives from the package under test.
function default_godebug(mutable ld: &modload::Loader, p: &Package, directives: [build::Directive], test_directives: [build::Directive], xtest_directives: [build::Directive]) -> string {
    if p.package_public.name != "main" {
        return ""
    }
    let mutable go_version = default_godebug_go_version(ld, p)
    let mutable m: {string: string} = nil
    if fips140::enabled() {
        m = { "fips140": "on" }
    }
    for g in ld.main_modules.godebugs(ld) {
        if m == nil {
            m = ({string: string})::new()
        }
        m[g.key] = g.value
    }
    for list in (([[build::Directive]]) { p.internal.build.directives, directives, test_directives, xtest_directives }) {
        for d in list {
            let (k, v, err) = parse_go_debug(d.text)
            if err != nil {
                continue
            }
            if m == nil {
                m = ({string: string})::new()
            }
            m[k] = v
        }
    }
    {
        let (mutable v, ok) = m["default"]
        if ok {
            m.remove("default")
            v = strings::trim_prefix(v, "go")
            if gover::is_valid(v) {
                go_version = v
            }
        }
    }
    let defaults = godebug_for_go_version(go_version)
    if defaults != nil {
        maps::copy(defaults, m)
        m = defaults
    }
    let mutable keys = ([string])::with_capacity(m.length())
    for k in m.keys() {
        keys = keys.appending(k)
    }
    sort::strings(keys)
    let mutable b = strings::Builder {}
    for k in keys {
        if b.len() > 0 {
            b.write_string(",")
        }
        b.write_string(k)
        b.write_string("=")
        b.write_string(m[k])
    }
    return b.string()
}

function godebug_for_go_version(mutable v: string) -> {string: string} {
    if strings::count(v, ".") >= 2 {
        let i = strings::index(v, ".")
        let j = i + 1 + strings::index(v[i + 1..], ".")
        v = v[..<j]
    }
    if not strings::has_prefix(v, "1.") {
        return nil
    }
    let (n, err) = strconv::atoi(v["1.".length()..])
    if err != nil {
        return nil
    }
    let mutable def = ({string: string})::new()
    for info in godebugs::all {
        if n < info.changed {
            def[info.name] = info.old
        }
    }
    return def
}
