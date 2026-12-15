// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The unitchecker package defines the main function for an analysis
// driver that analyzes a single compilation unit during a build.
// It is invoked by a build system such as "go vet":
//
//	$ go vet -vettool=$(which vet)
//
// It supports the following command-line protocol:
//
//	-V=full         describe executable               (to the build tool)
//	-flags          describe flags                    (to the build tool)
//	foo.cfg         description of compilation unit (from the build tool)
//
// This package does not depend on go/packages.
// If you need a standalone tool, use multichecker,
// which supports this mode but can also load packages
// from source using go/packages.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/analysis/unitchecker/unitchecker.x
module unitchecker

import archive.zip
import encoding.gob
import encoding.json
import flag
import fmt
import go.ast
import go.build
import go.importer
import go.parser
import go.token
import go.types
import io
import log
import os
import path.filepath
import reflect
import sort
import strings
import sync
import time
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/internal/analysisflags"
import "golang.org/x/tools/internal/analysis/driverutil"
import "golang.org/x/tools/internal/facts"

// A Config describes a compilation unit to be analyzed.
// It is provided to the tool in a JSON-encoded file
// whose name ends with ".cfg".
export struct Config {
    export id: string `json:"ID"`,
    export compiler: string `json:"Compiler"`,
    export dir: string `json:"Dir"`,
    export import_path: string `json:"ImportPath"`,
    export go_version: string `json:"GoVersion"`,
    export go_files: [string] `json:"GoFiles"`,
    export non_go_files: [string] `json:"NonGoFiles"`,
    export ignored_files: [string] `json:"IgnoredFiles"`,
    export module_path: string `json:"ModulePath"`,
    export module_version: string `json:"ModuleVersion"`,
    export module: &analysis::Module `json:"Module"`,
    export import_map: {string: string} `json:"ImportMap"`,
    export package_file: {string: string} `json:"PackageFile"`,
    export standard: {string: boolean} `json:"Standard"`,
    export package_vetx: {string: string} `json:"PackageVetx"`,
    export vetx_only: boolean `json:"VetxOnly"`,
    export vetx_output: string `json:"VetxOutput"`,
    export stdout: string `json:"Stdout"`,
    export fix_archive: string `json:"FixArchive"`,
    export succeed_on_typecheck_failure: boolean `json:"SucceedOnTypecheckFailure"`,
}

// main is the main function of a vet-like analysis tool that must be
// invoked by a build system to analyze a single package.
// The protocol required by 'go vet -vettool=...' is that the tool must support:
// -flags          describe flags in JSON
// -V=full         describe executable for build caching
// foo.cfg         perform separate modular analyze on the single
// unit described by a JSON config file foo.cfg.
// -fix		don't print each diagnostic, apply its first fix
// -diff		don't apply a fix, print the diff (requires -fix)
// -json		print diagnostics and fixes in JSON form
export function main(mutable analyzers: [&analysis::Analyzer]...) {
    let progname = filepath::base(os::args[0])
    log::set_flags(0)
    log::set_prefix(progname + ": ")
    {
        let err = analysis::validate(analyzers)
        if err != nil {
            log::fatal(err)
        }
    }
    flag::usage = function() {
        fmt::fprintf(os::stderr, "%[1]s is a tool for static analysis of Go programs.\n\nUsage of %[1]s:\n\t%.16[1]s unit.cfg\t# execute analysis specified by config file\n\t%.16[1]s help    \t# general help, including listing analyzers and flags\n\t%.16[1]s help name\t# help on specific analyzer and its flags\n", progname)
        os::exit(1)
    }
    analyzers = analysisflags::parse(analyzers, true)
    let args = flag::args()
    if args.length() == 0 {
        flag::usage()
    }
    if args[0] == "help" {
        analysisflags::help(progname, analyzers, args[1..])
        os::exit(0)
    }
    if args.length() != 1 or not strings::has_suffix(args[0], ".cfg") {
        log::fatalf("invoking \"go tool %[1]s\" directly is unsupported; use \"go %[1]s\"", progname)
    }
    run(args[0], analyzers)
}

// run reads the *.cfg file, runs the analysis,
// and calls os.Exit with an appropriate error code.
// It assumes flags have already been set.
export function run(config_file: string, analyzers: [&analysis::Analyzer]) {
    let (cfg, mutable err) = read_config(config_file)
    if err != nil {
        log::fatal(err)
    }
    if cfg.stdout != "" {
        let (f, err) = os::create(cfg.stdout)
        if err != nil {
            log::fatal(err)
        }
        os::stdout = f
    }
    let fset = token::new_file_set()
    let (results, _re_0_1) = run_inner(fset, cfg, analyzers)
    err = _re_0_1
    if err != nil {
        log::fatal(err)
    }
    let mutable code = 0
    if not cfg.vetx_only {
        code = process_results(fset, cfg.id, cfg.fix_archive, results)
    }
    os::exit(code)
}

function read_config(filename: string) -> (&Config, Error) {
    let (data, err) = os::read_file(filename)
    if err != nil {
        return (nil, err)
    }
    let cfg = &Config {}
    {
        let err = json::unmarshal(data, cfg)
        if err != nil {
            return (nil, fmt::errorf("cannot decode JSON config file %s: %v", filename, err))
        }
    }
    if cfg.go_files.length() == 0 {
        return (nil, fmt::errorf("package has no files: %s", cfg.import_path))
    }
    return (cfg, nil)
}

function process_results(fset: &token::FileSet, id: string, fix_archive: string, results: [Result]) -> integer {
    let mutable exit: integer = 0
    if analysisflags::fix {
        let mutable fix_actions = ([driverutil::FixAction])::with_length(results.length())
        for (i, res) in results {
            fix_actions[i] = driverutil::FixAction {
                name: res.a.name,
                pkg: res.pkg,
                files: res.files,
                file_set: fset,
                read_file_func: os::read_file,
                diagnostics: res.diagnostics,
            }
        }
        let mutable write = function(filename: string, content: [byte]) -> Error {
            return os::write_file(filename, content, 0o644)
        }
        if fix_archive != "" {
            let (mutable f, err) = os::create(fix_archive)
            if err != nil {
                log::fatalf("can't create -fix archive: %v", err)
            }
            let mutable zw = zip::new_writer(f)
            zw.set_comment(id)
            defer function() {
                {
                    let err = zw.close()
                    if err != nil {
                        log::fatalf("closing -fix archive zip writer: %v", err)
                    }
                }
                {
                    let err = f.close()
                    if err != nil {
                        log::fatalf("closing -fix archive file: %v", err)
                    }
                }
            }()
            write = function(filename: string, content: [byte]) -> Error {
                let (f, mutable err) = zw.create(filename)
                if err != nil {
                    return err
                }
                (_, err) = f.write(content)
                return err
            }
        }
        {
            let err = driverutil::apply_fixes(fix_actions, write, analysisflags::diff, false)
            if err != nil {
                log::print(err)
                exit = 1
            }
        }
        return exit
    }
    if analysisflags::json {
        let tree = driverutil::JSONTree::new()
        for res in results {
            tree.add(fset, id, res.a.name, res.diagnostics, res.err)
        }
        tree.print(os::stdout)
    } else {
        for res in results {
            if res.err != nil {
                log::println(res.err)
                exit = 1
            }
        }
        for res in results {
            for diag in res.diagnostics {
                driverutil::print_plain(os::stderr, fset, analysisflags::context, diag)
                exit = 1
            }
        }
    }
    return exit
}

alias FactImporter = (string) -> ([byte], Error)

let make_types_importer = function(cfg: &Config, fset: &token::FileSet) -> types::Importer {
    let compiler_importer = importer::for_compiler(fset, cfg.compiler, function(path: string) -> (io::ReadCloser, Error) {
        let (file, ok) = cfg.package_file[path]
        if not ok {
            if cfg.compiler == "gccgo" and cfg.standard[path] {
                return (nil, nil)
            }
            return (nil, fmt::errorf("no package file for %q", path))
        }
        return os::open(file)
    })
    return function(import_path: string) -> (&types::Package, Error) {
        let (path, ok) = cfg.import_map[import_path]
        if not ok {
            return (nil, fmt::errorf("can't resolve import %q", path))
        }
        return compiler_importer.import(path)
    } as ImporterFunc
}

let export_types = function(_: &Config, _: &token::FileSet, _: &types::Package) -> Error {
    return nil
}

let make_fact_importer = function(cfg: &Config) -> FactImporter {
    return function(pkg_path: string) -> ([byte], Error) {
        {
            let (vetx, ok) = cfg.package_vetx[pkg_path]
            if ok {
                return os::read_file(vetx)
            }
        }
        return (nil, nil)
    }
}

let export_facts = function(cfg: &Config, data: [byte]) -> Error {
    return os::write_file(cfg.vetx_output, data, 0o666)
}

function run_inner(fset: &token::FileSet, cfg: &Config, mutable analyzers: [&analysis::Analyzer]) -> ([Result], Error) {
    let mutable files: [&ast::File] = nil
    for name in cfg.go_files {
        let (f, mutable err) = parser::parse_file(fset, name, nil, parser::PARSE_COMMENTS)
        if err != nil {
            if cfg.succeed_on_typecheck_failure {
                err = nil
            }
            return (nil, err)
        }
        files = files.appending(f)
    }
    let mutable tc = &types::Config { importer: make_types_importer(cfg, fset), sizes: types::sizes_for("gc", build::default.goarch), go_version: cfg.go_version }
    let info = &types::Info {
        types: ({ast::Expr: types::TypeAndValue})::new(),
        defs: ({&ast::Ident: types::Object})::new(),
        uses: ({&ast::Ident: types::Object})::new(),
        implicits: ({ast::Node: types::Object})::new(),
        instances: ({&ast::Ident: types::Instance})::new(),
        scopes: ({ast::Node: &types::Scope})::new(),
        selections: ({&ast::SelectorExpr: &types::Selection})::new(),
        file_versions: ({&ast::File: string})::new(),
    }
    let (pkg, mutable err) = tc.check(cfg.import_path, fset, files, info)
    if err != nil {
        if cfg.succeed_on_typecheck_failure {
            err = nil
        }
        return (nil, err)
    }
    // Register fact types with gob.
    // In VetxOnly mode, analyzers are only for their facts,
    // so we can skip any analysis that neither produces facts
    // nor depends on any analysis that produces facts.
    // TODO(adonovan): fix: the command (and logic!) here are backwards.
    // It should say "...nor is required by any...". (Issue 443099)
    // Also build a map to hold working state and result.
    struct Action {
        once: sync::Once,
        result: any,
        err: Error,
        uses_facts: boolean,
        diagnostics: [analysis::Diagnostic],
    }
    let mutable actions = ({&analysis::Analyzer: &Action})::new()
    let mutable register_facts: (&analysis::Analyzer) -> boolean = nil
    register_facts = function(a: &analysis::Analyzer) -> boolean {
        let (mutable act, ok) = actions[a]
        if not ok {
            act = &Action {}
            let mutable uses_facts: boolean = false
            for f in a.fact_types {
                uses_facts = true
                gob::register(f)
            }
            for req in a.requires {
                if register_facts(req) {
                    uses_facts = true
                }
            }
            act.uses_facts = uses_facts
            actions[a] = act
        }
        return act.uses_facts
    }
    let mutable filtered: [&analysis::Analyzer] = nil
    for a in analyzers {
        if register_facts(a) or not cfg.vetx_only {
            filtered = filtered.appending(a)
        }
    }
    analyzers = filtered
    let (mutable facts, _re_1_1) = facts::new_decoder(pkg).decode(make_fact_importer(cfg))
    err = _re_1_1
    if err != nil {
        return (nil, err)
    }
    let mutable exec: (&analysis::Analyzer) -> &Action = nil
    let mutable exec_all: ([&analysis::Analyzer]) -> unit = nil
    exec = function(a: &analysis::Analyzer) -> &Action {
        let mutable act = actions[a]
        act.once.do(function() {
            exec_all(a.requires)
            let mutable inputs = ({&analysis::Analyzer: any})::new()
            let mutable failed: [string] = nil
            for req in a.requires {
                let reqact = exec(req)
                if reqact.err != nil {
                    failed = failed.appending(req.string())
                    continue
                }
                inputs[req] = reqact.result
            }
            if failed != nil {
                sort::strings(failed)
                act.err = fmt::errorf("failed prerequisites: %s", strings::join(failed, ", "))
                return
            }
            let mutable fact_filter = ({reflect::Type: boolean})::new()
            for f in a.fact_types {
                fact_filter[reflect::type_of(f)] = true
            }
            let mutable module_val = cfg.module
            if module_val == nil and cfg.module_path != "" {
                module_val = &analysis::Module { path: cfg.module_path, version: cfg.module_version, go_version: cfg.go_version }
            }
            let mutable pass = &analysis::Pass {
                analyzer: a,
                fset: fset,
                files: files,
                other_files: cfg.non_go_files,
                ignored_files: cfg.ignored_files,
                pkg: pkg,
                types_info: info,
                types_sizes: tc.sizes,
                type_errors: nil,
                result_of: inputs,
                report: function(mutable d: analysis::Diagnostic) {
                    {
                        let err = driverutil::validate_fixes(fset, a, d.suggested_fixes)
                        if err != nil {
                            log::println(err)
                            d.suggested_fixes = nil
                        }
                    }
                    act.diagnostics = act.diagnostics.appending(d)
                },
                import_object_fact: facts.import_object_fact,
                export_object_fact: facts.export_object_fact,
                all_object_facts: function() -> [analysis::ObjectFact] {
                    return facts.all_object_facts(fact_filter)
                },
                import_package_fact: facts.import_package_fact,
                export_package_fact: facts.export_package_fact,
                all_package_facts: function() -> [analysis::PackageFact] {
                    return facts.all_package_facts(fact_filter)
                },
                module: module_val,
            }
            pass.read_file = driverutil::checked_read_file(pass, os::read_file)
            let t0 = time::now()
            (act.result, act.err) = a.run(pass)
            if act.err == nil {
                for i in 0..<act.diagnostics.length() {
                    {
                        let (url, uerr) = driverutil::resolve_url(a, act.diagnostics[i])
                        if uerr == nil {
                            act.diagnostics[i].url = url
                        } else {
                            act.err = uerr
                        }
                    }
                }
            }
            if false {
                log::printf("analysis %s = %s", pass, time::since(t0))
            }
        })
        return act
    }
    exec_all = function(analyzers: [&analysis::Analyzer]) {
        let mutable wg = sync::WaitGroup {}
        for a in analyzers {
            wg.add(1)
            concurrently { function(a: &analysis::Analyzer) {
                _ = exec(a)
                wg.done()
            }(a) }
        }
        wg.wait()
    }
    exec_all(analyzers)
    let mutable results = ([Result])::with_length(analyzers.length())
    for (i, a) in analyzers {
        let act = actions[a]
        results[i] = Result { pkg: pkg, files: files, a: a, diagnostics: act.diagnostics, err: act.err }
    }
    let data = facts.encode()
    {
        let err = export_facts(cfg, data)
        if err != nil {
            return (nil, fmt::errorf("failed to export analysis facts: %v", err))
        }
    }
    {
        let err = export_types(cfg, fset, pkg)
        if err != nil {
            return (nil, fmt::errorf("failed to export type information: %v", err))
        }
    }
    return (results, nil)
}

struct Result {
    pkg: &types::Package,
    files: [&ast::File],
    a: &analysis::Analyzer,
    diagnostics: [analysis::Diagnostic],
    err: Error,
}

type ImporterFunc = (string) -> (&types::Package, Error)

export function (f: ImporterFunc).import(path: string) -> (&types::Package, Error) {
    return f(path)
}
