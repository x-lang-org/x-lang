// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/imports/tags.x
module imports

import cmd.go.internal.cfg
import sync

// tags returns a set of build tags that are true for the target platform.
// It includes GOOS, GOARCH, the compiler, possibly "cgo",
// release tags like "go1.13", and user-specified build tags.
export function tags() -> {string: boolean} {
    return load_tags_once()
}

let load_tags_once = sync::once_value(load_tags)

function load_tags() -> {string: boolean} {
    let mutable tags: {string: boolean} = {
        cfg::build_context.goos: true,
        cfg::build_context.goarch: true,
        cfg::build_context.compiler: true,
    }
    if cfg::build_context.cgo_enabled {
        tags["cgo"] = true
    }
    for tag in cfg::build_context.build_tags {
        tags[tag] = true
    }
    for tag in cfg::build_context.tool_tags {
        tags[tag] = true
    }
    for tag in cfg::build_context.release_tags {
        tags[tag] = true
    }
    return tags
}

// any_tags returns a special set of build tags that satisfy nearly all
// build tag expressions. Only "ignore" and malformed build tag requirements
// are considered false.
export function any_tags() -> {string: boolean} {
    return any_tags_once()
}

let any_tags_once = sync::once_value(function() -> {string: boolean} {
    return { "*": true }
})
