// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/validate.go
module analysis

import fmt
import reflect
import strings
import unicode

// validate reports an error if any of the analyzers are misconfigured.
// Checks include:
// that the name is a valid identifier;
// that the Doc is not empty;
// that the Run is non-nil;
// that the Requires graph is acyclic;
// that analyzer fact types are unique;
// that each fact type is a pointer.
// Analyzer names need not be unique, though this may be confusing.
export function validate(analyzers: [&Analyzer]) -> Error {
    let mutable fact_types = ({reflect::Type: &Analyzer})::new()
    const WHITE = 0
    const GREY = 1
    const BLACK = 2
    const FINISHED = 3
    let mutable color = ({&Analyzer: uint8})::new()
    let mutable visit: (&Analyzer) -> Error = nil
    visit = function(a: &Analyzer) -> Error {
        if a == nil {
            return fmt::errorf("nil *Analyzer")
        }
        if color[a] == WHITE {
            color[a] = GREY
            if not valid_ident(a.name) {
                return fmt::errorf("invalid analyzer name %q", a)
            }
            if a.doc == "" {
                return fmt::errorf("analyzer %q is undocumented", a)
            }
            if a.run == nil {
                return fmt::errorf("analyzer %q has nil Run", a)
            }
            for f in a.fact_types {
                if f == nil {
                    return fmt::errorf("analyzer %s has nil FactType", a)
                }
                let t = reflect::type_of(f)
                {
                    let prev = fact_types[t]
                    if prev != nil {
                        return fmt::errorf("fact type %s registered by two analyzers: %v, %v", t, a, prev)
                    }
                }
                if t.kind() != reflect::POINTER {
                    return fmt::errorf("%s: fact type %s is not a pointer", a, t)
                }
                fact_types[t] = a
            }
            for req in a.requires {
                {
                    let err = visit(req)
                    if err != nil {
                        return err
                    }
                }
            }
            color[a] = BLACK
        }
        if color[a] == GREY {
            let mutable stack: [&Analyzer] = [a]
            let mutable in_cycle = ({string: boolean})::new()
            while stack.length() > 0 {
                let current = stack[stack.length() - 1]
                stack = stack[..<stack.length() - 1]
                if color[current] == GREY and not in_cycle[current.name] {
                    in_cycle[current.name] = true
                    stack = stack.extend(current.requires)
                }
            }
            return &CycleInRequiresGraphError { analyzer_names: in_cycle }
        }
        return nil
    }
    for a in analyzers {
        {
            let err = visit(a)
            if err != nil {
                return err
            }
        }
    }
    for a in analyzers {
        if color[a] == FINISHED {
            return fmt::errorf("duplicate analyzer: %s", a.name)
        }
        color[a] = FINISHED
    }
    return nil
}

function valid_ident(name: string) -> boolean {
    for (i, r) in name {
        if not (r == '_' or unicode::is_letter(r) or (i > 0 and unicode::is_digit(r))) {
            return false
        }
    }
    return name != ""
}

export struct CycleInRequiresGraphError {
    export analyzer_names: {string: boolean},
}

export function (e: &CycleInRequiresGraphError).error() -> string {
    let mutable b = strings::Builder {}
    b.write_string("cycle detected involving the following analyzers:")
    for n in e.analyzer_names.keys() {
        b.write_byte(' ')
        b.write_string(n)
    }
    return b.string()
}
