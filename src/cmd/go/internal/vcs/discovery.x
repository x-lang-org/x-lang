// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/vcs/discovery.go
module vcs

import encoding.xml
import fmt
import io
import strings

// charset_reader returns a reader that converts from the given charset to UTF-8.
// Currently it only supports UTF-8 and ASCII. Otherwise, it returns a meaningful
// error which is printed by go get, so the user can find why the package
// wasn't downloaded if the encoding is not supported. Note that, in
// order to reduce potential errors, ASCII is treated as UTF-8 (i.e. characters
// greater than 0x7f are not rejected).
function charset_reader(charset: string, input: io::Reader) -> (io::Reader, Error) {
    when strings::to_lower(charset) is {
        "utf-8" | "ascii" => {
            return (input, nil)
        }
        _ => {
            return (nil, fmt::errorf("can't decode XML document using charset %q", charset))
        }
    }
}

// parse_meta_go_imports returns meta imports from the HTML in r.
// Parsing ends at the end of the <head> section or the beginning of the <body>.
function parse_meta_go_imports(r: io::Reader, mod: ModuleMode) -> ([MetaImport], Error) {
    let mutable d = xml::new_decoder(r)
    d.charset_reader = charset_reader
    d.strict = false
    let mutable imports: [MetaImport] = nil
    loop {
        let (t, err) = d.raw_token()
        if err != nil {
            if err != io::eof and imports.length() == 0 {
                return (nil, err)
            }
            break
        }
        {
            let (e, ok) = try_as<xml::StartElement>(t)
            if ok and strings::equal_fold(e.name.local, "body") {
                break
            }
        }
        {
            let (e, ok) = try_as<xml::EndElement>(t)
            if ok and strings::equal_fold(e.name.local, "head") {
                break
            }
        }
        let (e, ok) = try_as<xml::StartElement>(t)
        if not ok or not strings::equal_fold(e.name.local, "meta") {
            continue
        }
        if attr_value(e.attr, "name") != "go-import" {
            continue
        }
        {
            let f = strings::fields(attr_value(e.attr, "content"))
            if f.length() == 3 or f.length() == 4 {
                let mutable mi = MetaImport { prefix: f[0], vcs: f[1], repo_root: f[2] }
                if f.length() == 4 {
                    mi.sub_dir = f[3]
                }
                imports = imports.appending(mi)
            }
        }
    }
    let mutable list: [MetaImport] = nil
    let mutable have: {string: boolean} = nil
    if mod == PREFER_MOD {
        have = ({string: boolean})::new()
        for m in imports {
            if m.vcs == "mod" {
                have[m.prefix] = true
                list = list.appending(m)
            }
        }
    }
    for m in imports {
        if m.vcs != "mod" and not have[m.prefix] {
            list = list.appending(m)
        }
    }
    return (list, nil)
}

// attr_value returns the attribute value for the case-insensitive key
// `name`, or the empty string if nothing is found.
function attr_value(attrs: [xml::Attr], name: string) -> string {
    for a in attrs {
        if strings::equal_fold(a.name.local, name) {
            return a.value
        }
    }
    return ""
}
