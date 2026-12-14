// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modinfo/info.go
module modinfo

import cmd.go.internal.modfetch.codehost
import encoding.json
import time

export struct ModulePublic {
    export path: string,
    export version: string,
    export query: string,
    export versions: [string],
    export replace: &ModulePublic,
    export time: &time::Time,
    export update: &ModulePublic,
    export main: boolean,
    export indirect: boolean,
    export dir: string,
    export go_mod: string,
    export go_version: string,
    export retracted: [string],
    export deprecated: string,
    export error: &ModuleError,
    export sum: string,
    export go_mod_sum: string,
    export origin: &codehost::Origin,
    export reuse: boolean,
}

export struct ModuleError {
    export err: string,
}

type ModuleErrorNoMethods = ModuleError

// ModuleError.unmarshal_json accepts both {"Err":"text"} and "text",
// so that the output of go mod download -json can still
// be unmarshaled into a ModulePublic during -reuse processing.
export function (mutable e: &ModuleError).unmarshal_json(data: [byte]) -> Error {
    if data.length() > 0 and data[0] == '"' {
        return json::unmarshal(data, &e.err)
    }
    return json::unmarshal(data, e as &ModuleErrorNoMethods)
}

export function (m: &ModulePublic).string() -> string {
    let mutable s = m.path
    let version_string = function(mm: &ModulePublic) -> string {
        let v = mm.version
        if mm.retracted.length() == 0 {
            return v
        }
        return v + " (retracted)"
    }
    if m.version != "" {
        s += " " + version_string(m)
        if m.update != nil {
            s += " [" + version_string(m.update) + "]"
        }
    }
    if m.deprecated != "" {
        s += " (deprecated)"
    }
    if m.replace != nil {
        s += " => " + m.replace.path
        if m.replace.version != "" {
            s += " " + version_string(m.replace)
            if m.replace.update != nil {
                s += " [" + version_string(m.replace.update) + "]"
            }
        }
        if m.replace.deprecated != "" {
            s += " (deprecated)"
        }
    }
    return s
}
