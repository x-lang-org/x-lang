// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/modinfo/info.x
module modinfo

import cmd.go.internal.modfetch.codehost
import encoding.json
import time

export struct ModulePublic {
    export path: string `json:",omitempty"`,
    export version: string `json:",omitempty"`,
    export query: string `json:",omitempty"`,
    export versions: [string] `json:",omitempty"`,
    export replace: &ModulePublic `json:",omitempty"`,
    export time: &time::Time `json:",omitempty"`,
    export update: &ModulePublic `json:",omitempty"`,
    export main: boolean `json:",omitempty"`,
    export indirect: boolean `json:",omitempty"`,
    export dir: string `json:",omitempty"`,
    export go_mod: string `json:",omitempty"`,
    export go_version: string `json:",omitempty"`,
    export retracted: [string] `json:",omitempty"`,
    export deprecated: string `json:",omitempty"`,
    export error: &ModuleError `json:",omitempty"`,
    export sum: string `json:",omitempty"`,
    export go_mod_sum: string `json:",omitempty"`,
    export origin: &codehost::Origin `json:",omitempty"`,
    export reuse: boolean `json:",omitempty"`,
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
