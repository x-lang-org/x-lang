// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/unmarshal/unmarshal.go
module unmarshal

import embed as _
import go.ast
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/typesinternal"

//go:embed doc.go
let mutable doc: string = ""

export let analyzer = &analysis::Analyzer {
    name: "unmarshal",
    doc: analyzerutil::must_extract_doc(doc, "unmarshal"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/unmarshal",
    requires: [inspect::analyzer],
    run: run,
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    when pass.pkg.path() is {
        "encoding/gob" | "encoding/json" | "encoding/xml" | "encoding/asn1" => {
            return (nil, nil)
        }
    }
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::CallExpr]
    inspect.preorder(node_filter, function(n: ast::Node) {
        let call = assert_as<&ast::CallExpr>(n)
        let mutable fn = typeutil::static_callee(pass.types_info, call)
        if fn == nil {
            return
        }
        let mutable argidx = -1
        let recv = fn.signature().recv()
        if fn.object.name() == "Unmarshal" and recv == nil {
            when fn.pkg().path() is {
                "encoding/json" | "encoding/xml" | "encoding/asn1" => {
                    argidx = 1
                }
            }
        } else if fn.object.name() == "Decode" and recv != nil {
            let (_, mutable named) = typesinternal::receiver_named(recv)
            {
                let mutable tname = named.obj()
                if tname.object.name() == "Decoder" {
                    when tname.object.pkg().path() is {
                        "encoding/json" | "encoding/xml" | "encoding/gob" => {
                            argidx = 0
                        }
                    }
                }
            }
        }
        if argidx < 0 {
            return
        }
        if call.args.length() < argidx + 1 {
            return
        }
        let t = pass.types_info.types[call.args[argidx]].type
        when t.underlying() is {
            &types::Pointer | &types::Interface | &types::TypeParam => {
                return
            }
        }
        when argidx is {
            0 => {
                pass.reportf(call.lparen, "call of %s passes non-pointer", fn.object.name())
            }
            1 => {
                pass.reportf(call.lparen, "call of %s passes non-pointer as second argument", fn.object.name())
            }
        }
    })
    return (nil, nil)
}
