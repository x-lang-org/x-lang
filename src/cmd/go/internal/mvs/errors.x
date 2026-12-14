// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/mvs/errors.go
module mvs

import fmt
import strings
import "golang.org/x/mod/module" as module_val

// BuildListError decorates an error that occurred gathering requirements
// while constructing a build list. BuildListError prints the chain
// of requirements to the module where the error occurred.
export struct BuildListError {
    export err: Error,
    stack: [BuildListErrorElem],
}

struct BuildListErrorElem {
    m: module_val::Version,
    next_reason: string,
}

// new_build_list_error returns a new BuildListError wrapping an error that
// occurred at a module found along the given path of requirements and/or
// upgrades, which must be non-empty.
// The isVersionChange function reports whether a path step is due to an
// explicit upgrade or downgrade (as opposed to an existing requirement in a
// go.mod file). A nil isVersionChange function indicates that none of the path
// steps are due to explicit version changes.
export function new_build_list_error(err: Error, mutable path: [module_val::Version], is_version_change: (module_val::Version, module_val::Version) -> boolean) -> &BuildListError {
    let mutable stack = ([BuildListErrorElem])::with_capacity(path.length())
    while path.length() > 1 {
        let mutable reason = "requires"
        if is_version_change != nil and is_version_change(path[0], path[1]) {
            reason = "updating to"
        }
        stack = stack.appending(BuildListErrorElem { m: path[0], next_reason: reason })
        path = path[1..]
    }
    stack = stack.appending(BuildListErrorElem { m: path[0] })
    return &BuildListError { err: err, stack: stack }
}

// BuildListError.module returns the module where the error occurred. If the module stack
// is empty, this returns a zero value.
export function (e: &BuildListError).module() -> module_val::Version {
    if e.stack.length() == 0 {
        return module_val::Version {}
    }
    return e.stack[e.stack.length() - 1].m
}

export function (e: &BuildListError).error() -> string {
    let mutable b = &strings::Builder {}
    let mutable stack = e.stack
    while stack.length() > 0 and stack[0].m.version == "" {
        stack = stack[1..]
    }
    if stack.length() == 0 {
        b.write_string(e.err.error())
    } else {
        for elem in stack[..<stack.length() - 1] {
            fmt::fprintf(b, "%s %s\n\t", elem.m, elem.next_reason)
        }
        let m = stack[stack.length() - 1].m
        {
            let (m_err, ok) = try_as<&module_val::ModuleError>(e.err)
            if ok {
                let mutable actual = module_val::Version { path: m_err.path, version: m_err.version }
                {
                    let (v, ok) = try_as<&module_val::InvalidVersionError>(m_err.err)
                    if ok {
                        actual.version = v.version
                    }
                }
                if actual == m {
                    fmt::fprintf(b, "%v", e.err)
                } else {
                    fmt::fprintf(b, "%s (replaced by %s): %v", m, actual, m_err.err)
                }
            } else {
                fmt::fprintf(b, "%v", module_val::version_error(m, e.err))
            }
        }
    }
    return b.string()
}

export function (e: &BuildListError).unwrap() -> Error {
    return e.err
}
