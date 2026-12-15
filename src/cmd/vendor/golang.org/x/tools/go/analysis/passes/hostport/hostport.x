// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package hostport defines an analyzer for calls to net.Dial with
// addresses of the form "%s:%d" or "%s:%s", which work only with IPv4.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/analysis/passes/hostport/hostport.x
module hostport

import fmt
import go.ast
import go.constant
import go.token
import go.types
import strconv
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/typesinternal/typeindex"

export const DOC = "check format of addresses passed to net.Dial\n\nThis analyzer flags code that produce network address strings using\nfmt.Sprintf, as in this example:\n\n    addr := fmt.Sprintf(\"%s:%d\", host, 12345) // \"will not work with IPv6\"\n    ...\n    conn, err := net.Dial(\"tcp\", addr)       // \"when passed to dial here\"\n\nThe analyzer suggests a fix to use the correct approach, a call to\nnet.JoinHostPort:\n\n    addr := net.JoinHostPort(host, \"12345\")\n    ...\n    conn, err := net.Dial(\"tcp\", addr)\n\nA similar diagnostic and fix are produced for a format string of \"%s:%s\".\n"

export let analyzer = &analysis::Analyzer {
    name: "hostport",
    doc: DOC,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/hostport",
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: run,
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    let mutable index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    let info = pass.types_info
    let fmt_sprintf = index.object("fmt", "Sprintf")
    if not index.used(fmt_sprintf) {
        return (nil, nil)
    }
    let check_addr = function(e: ast::Expr, mutable dial_call: &ast::CallExpr) {
        {
            let (call, ok) = try_as<&ast::CallExpr>(e)
            if ok and call.args.length() == 3 and typeutil::callee(info, call) == fmt_sprintf {
                let format_arg = call.args[0]
                {
                    let tv = info.types[format_arg]
                    if tv.value != nil {
                        let mutable numeric_port = false
                        let format = constant::string_val(tv.value)
                        when format is {
                            "%s:%d" => {
                                numeric_port = true
                            }
                            "%s:%s" => {
                            }
                            _ => {
                                return
                            }
                        }
                        let mutable edits: [analysis::TextEdit] = [analysis::TextEdit { pos: call.fun.pos(), end: call.fun.end(), new_text: "net.JoinHostPort" as [byte] }, analysis::TextEdit { pos: format_arg.pos(), end: call.args[1].pos() }]
                        if numeric_port {
                            let port = call.args[2]
                            let mutable k_port: int64 = -1
                            {
                                let (lit, ok) = try_as<&ast::BasicLit>(port)
                                if ok and lit.kind == token::INT {
                                    {
                                        let (v, err) = strconv::parse_int(lit.value, 0, 64)
                                        if err == nil {
                                            k_port = v
                                        }
                                    }
                                }
                            }
                            if k_port >= 0 {
                                edits = edits.appending(analysis::TextEdit { pos: port.pos(), end: port.end(), new_text: fmt::appendf(nil, "\"%d\"", k_port) })
                            } else {
                                edits = edits.extend(([analysis::TextEdit]) { analysis::TextEdit { pos: port.pos(), end: port.pos(), new_text: "fmt.Sprintf(\"%d\", " as [byte] }, analysis::TextEdit { pos: port.end(), end: port.end(), new_text: ")" as [byte] } })
                            }
                        }
                        let mutable suffix = ""
                        if dial_call != nil {
                            suffix = fmt::sprintf(" (passed to net.Dial at L%d)", pass.fset.position(dial_call.pos()).line)
                        }
                        pass.report(analysis::Diagnostic {
                            pos: format_arg.pos(),
                            end: format_arg.end(),
                            message: fmt::sprintf("address format %q does not work with IPv6%s", format, suffix),
                            suggested_fixes: [analysis::SuggestedFix { message: "Replace fmt.Sprintf with net.JoinHostPort", text_edits: edits }],
                        })
                    }
                }
            }
        }
    }
    for callee in (([types::Object]) { index.object("net", "Dial"), index.object("net", "DialTimeout"), index.selection("net", "Dialer", "Dial") }) {
        for cur_call in index.calls(callee) {
            let call = assert_as<&ast::CallExpr>(cur_call.node())
            when call.args[1] is {
                &ast::CallExpr as address => {
                    if call.args.length() == 2 {
                        check_addr(address, nil)
                    }
                }
                &ast::Ident as address => {
                    {
                        let (addr_var, ok) = try_as<&types::Var>(info.uses[address])
                        if ok {
                            {
                                let (cur_id, ok) = index.def(addr_var)
                                if ok {
                                    when cur_id.parent().node() is {
                                        &ast::AssignStmt as parent => {
                                            if parent.rhs.length() == 1 {
                                                check_addr(parent.rhs[0], call)
                                            }
                                        }
                                        &ast::ValueSpec as parent => {
                                            if parent.values.length() == 1 {
                                                check_addr(parent.values[0], call)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return (nil, nil)
}
