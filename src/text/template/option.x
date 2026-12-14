// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file contains the code to handle template options.

// Translated from go1.27.5 src/text/template/option.go
module template

import strings

// MissingKeyAction defines how to respond to indexing a map with a key that is not present.
type MissingKeyAction = integer

const MAP_INVALID: MissingKeyAction = 0

const MAP_ZERO_VALUE: MissingKeyAction = 1

const MAP_ERROR: MissingKeyAction = 2

struct Option {
    missing_key: MissingKeyAction,
}

// Template.option sets options for the template. Options are described by
// strings, either a simple string or "key=value". There can be at
// most one equals sign in an option string. If the option string
// is unrecognized or otherwise invalid, Option panics.
// Known options:
// missingkey: Control the behavior during execution if a map is
// indexed with a key that is not present in the map.
// "missingkey=default" or "missingkey=invalid"
// The default behavior: Do nothing and continue execution.
// If printed, the result of the index operation is the string
// "<no value>".
// "missingkey=zero"
// The operation returns the zero value for the map type's element.
// "missingkey=error"
// Execution stops immediately with an error.
export function (mutable t: &Template).option(opt: [string]...) -> &Template {
    t.init()
    for s in opt {
        t.set_option(s)
    }
    return t
}

function (mutable t: &Template).set_option(opt: string) {
    if opt == "" {
        panic("empty option string")
    }
    {
        let (key, value, ok) = strings::cut(opt, "=")
        if ok {
            when key is {
                "missingkey" => {
                    when value is {
                        "invalid" | "default" => {
                            t.common.option.missing_key = MAP_INVALID
                            return
                        }
                        "zero" => {
                            t.common.option.missing_key = MAP_ZERO_VALUE
                            return
                        }
                        "error" => {
                            t.common.option.missing_key = MAP_ERROR
                            return
                        }
                    }
                }
            }
        }
    }
    panic("unrecognized option: " + opt)
}
