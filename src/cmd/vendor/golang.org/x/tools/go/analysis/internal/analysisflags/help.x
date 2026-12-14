// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/internal/analysisflags/help.go
module analysisflags

import flag
import fmt
import log
import os
import sort
import strings
import "golang.org/x/tools/go/analysis"

const HELP = "PROGNAME is a tool for static analysis of Go programs.\n\nPROGNAME examines Go source code and reports diagnostics for\nsuspicious constructs or opportunities for improvement.\nDiagnostics may include suggested fixes.\n\nAn example of a suspicious construct is a Printf call whose arguments\ndo not align with the format string. Analyzers may use heuristics that\ndo not guarantee all reports are genuine problems, but can find\nmistakes not caught by the compiler.\n\nAn example of an opportunity for improvement is a loop over\nstrings.Split(doc, \"\\n\"), which may be replaced by a loop over the\nstrings.SplitSeq iterator, avoiding an array allocation.\nDiagnostics in such cases may report non-problems,\nbut should carry fixes that may be safely applied.\n\nFor analyzers of the first kind, use \"go vet -vettool=PROGRAM\"\nto run the tool and report diagnostics.\n\nFor analyzers of the second kind, use \"go fix -fixtool=PROGRAM\"\nto run the tool and apply the fixes it suggests.\n"

// help implements the help subcommand for a multichecker or unitchecker
// style command. The optional args specify the analyzers to describe.
// Help calls log.Fatal if no such analyzer exists.
export function help(progname: string, analyzers: [&analysis::Analyzer], args: [string]) {
    if args.length() == 0 {
        fmt::println(strings::replace_all(HELP, "PROGNAME", progname))
        fmt::println("Registered analyzers:")
        fmt::println()
        sort::slice(analyzers, function(i: integer, j: integer) -> boolean {
            return analyzers[i].name < analyzers[j].name
        })
        for a in analyzers {
            let title = strings::split(a.doc, "\n\n")[0]
            fmt::printf("    %-12s %s\n", a.name, title)
        }
        fmt::println("\nBy default all analyzers are run.")
        fmt::println("To select specific analyzers, use the -NAME flag for each one,")
        fmt::println(" or -NAME=false to run all analyzers not explicitly disabled.")
        fmt::println("\nCore flags:")
        fmt::println()
        let mutable fs = flag::new_flag_set("", flag::EXIT_ON_ERROR)
        flag::visit_all(function(f: &flag::Flag) {
            if not strings::contains(f.name, ".") {
                fs.var(f.value, f.name, f.usage)
            }
        })
        fs.set_output(os::stdout)
        fs.print_defaults()
        fmt::printf("\nTo see details and flags of a specific analyzer, run '%s help name'.\n", progname)
        return
    }
    label 'outer:
    for arg in args {
        for a in analyzers {
            if a.name == arg {
                let paras = strings::split(a.doc, "\n\n")
                let title = paras[0]
                fmt::printf("%s: %s\n", a.name, title)
                let mutable first = true
                let mutable fs = flag::new_flag_set(a.name, flag::EXIT_ON_ERROR)
                a.flags.visit_all(function(f: &flag::Flag) {
                    if first {
                        first = false
                        fmt::println("\nAnalyzer flags:")
                        fmt::println()
                    }
                    fs.var(f.value, a.name + "." + f.name, f.usage)
                })
                fs.set_output(os::stdout)
                fs.print_defaults()
                if paras.length() > 1 {
                    fmt::printf("\n%s\n", strings::join(paras[1..], "\n\n"))
                }
                continue 'outer
            }
        }
        log::fatalf("Analyzer %q not registered", arg)
    }
}
