// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/gover/gomod.go
module gover

import bytes
import strings

let nl = "\n" as [byte]

// go_mod_lookup takes go.mod or go.work content,
// finds the first line in the file starting with the given key,
// and returns the value associated with that key.
// Lookup should only be used with non-factored verbs
// such as "go" and "toolchain", usually to find versions
// or version-like strings.
export function go_mod_lookup(mutable gomod: [byte], key: string) -> string {
    while gomod.length() > 0 {
        let mutable line: [byte] = nil
        (line, gomod, _) = bytes::cut(gomod, nl)
        line = bytes::trim_space(line)
        {
            let (v, ok) = parse_key(line, key)
            if ok {
                return v
            }
        }
    }
    return ""
}

function parse_key(line: [byte], key: string) -> (string, boolean) {
    if not strings::has_prefix(line as string, key) {
        return ("", false)
    }
    let mutable s = strings::trim_prefix(line as string, key)
    if s.length() == 0 or (s[0] != ' ' and s[0] != '\t') {
        return ("", false)
    }
    (s, _, _) = strings::cut(s, "//")
    return (strings::trim_space(s), true)
}
