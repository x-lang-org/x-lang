// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package vet implements the “go vet” and “go fix” commands.

// X 0.0.1 — src/cmd/go/internal/vet/vet.x
module vet

import archive.zip
import bytes
import context
import encoding.json
import errors
import fmt
import io
import os
import slices
import strconv
import strings
import sync
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.load
import cmd.go.internal.modload
import cmd.go.internal.trace
import cmd.go.internal.work

export let mutable cmd_vet = &base::Command {
    custom_flags: true,
    usage_line: "x vet [build flags] [-vettool prog] [vet flags] [packages]",
    short: "report likely mistakes in packages",
    long: "\nVet runs the Go vet tool (cmd/vet) on the named packages\nand reports diagnostics.\n\nIt supports these flags:\n\n  -c int\n\tdisplay offending line with this many lines of context (default -1)\n  -json\n\temit JSON output\n  -fix\n\tinstead of printing each diagnostic, apply its first fix (if any)\n  -diff\n\tinstead of applying each fix, print the patch as a unified diff;\n\texit with a non-zero status if the diff is not empty\n\nThe -vettool=prog flag selects a different analysis tool with\nalternative or additional checks. For example, the 'shadow' analyzer\ncan be built and run using these commands:\n\n  go install golang.org/x/tools/go/analysis/passes/shadow/cmd/shadow@latest\n  go vet -vettool=$(which shadow)\n\nAlternative vet tools should be built atop golang.org/x/tools/go/analysis/unitchecker,\nwhich handles the interaction with go vet.\n\nThe default vet tool is 'go tool vet' or cmd/vet.\nFor help on its checkers and their flags, run 'go tool vet help'.\nFor details of a specific checker such as 'printf', see 'go tool vet help printf'.\n\nFor more about specifying packages, see 'go help packages'.\n\nThe build flags supported by go vet are those that control package resolution\nand execution, such as -C, -n, -x, -v, -tags, and -toolexec.\nFor more about these flags, see 'go help build'.\n\nSee also: go fmt, go fix.\n\t",
}

export let mutable cmd_fix = &base::Command {
    custom_flags: true,
    usage_line: "x fix [build flags] [-fixtool prog] [fix flags] [packages]",
    short: "apply fixes suggested by static checkers",
    long: "\nFix runs the Go fix tool (cmd/fix) on the named packages\nand applies suggested fixes.\n\nIt supports these flags:\n\n  -diff\n\tinstead of applying each fix, print the patch as a unified diff;\n\texit with a non-zero status if the diff is not empty\n\nThe -fixtool=prog flag selects a different analysis tool with\nalternative or additional fixers; see the documentation for go vet's\n-vettool flag for details.\n\nThe default fix tool is 'go tool fix' or cmd/fix.\nFor help on its fixers and their flags, run 'go tool fix help'.\nFor details of a specific fixer such as 'hostport', see 'go tool fix help hostport'.\n\nFor more about specifying packages, see 'go help packages'.\n\nThe build flags supported by go fix are those that control package resolution\nand execution, such as -C, -n, -x, -v, -tags, and -toolexec.\nFor more about these flags, see 'go help build'.\n\nSee also: go fmt, go vet.\n\t",
}

function init() {
    cmd_vet.run = run
    cmd_fix.run = run
    add_flags(cmd_vet)
    add_flags(cmd_fix)
}

// "go vet -fix" causes fixes to be applied.
let vet_fix_flag = cmd_vet.flag.bool("fix", false, "apply the first fix (if any) for each diagnostic")

// The "go fix -fix=name,..." flag is an obsolete flag formerly
// used to pass a list of names to the old "cmd/fix -r".
let fix_fix_flag = cmd_fix.flag.string("fix", "", "obsolete; no effect")

function run(mutable ctx: context::Context, mutable cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    let (mutable tool_flags_1, pkg_args) = tool_flags(cmd, args)
    module_loader.init_workfile()
    if cfg::debug_trace != "" {
        let mutable close: () -> Error = nil
        let mutable err: Error = nil
        (ctx, close, err) = trace::start(ctx, cfg::debug_trace)
        if err != nil {
            base::fatalf("failed to start trace: %v", err)
        }
        defer function() {
            {
                let err = close()
                if err != nil {
                    base::fatalf("failed to stop trace: %v", err)
                }
            }
        }()
    }
    let (_re_0_0, mutable span) = trace::start_span(ctx, fmt::sprint("Running ", cmd.name(), " command"))
    ctx = _re_0_0
    defer span.done()
    work::build_init(module_loader)
    work::vet_explicit = tool_flags_1.length() > 0
    let mutable apply_fixes = false
    if cmd.name() == "fix" or *vet_fix_flag {
        if json_flag {
            if diff_flag {
                base::fatalf("-json and -diff cannot be used together")
            }
        } else {
            tool_flags_1 = tool_flags_1.appending("-fix")
            if diff_flag {
                tool_flags_1 = tool_flags_1.appending("-diff")
                work::vet_handle_stdout = copy_and_detect_diff
            } else {
                apply_fixes = true
            }
        }
        if context_flag != -1 {
            base::fatalf("-c flag cannot be used when applying fixes")
        }
    } else {
        if not json_flag {
            tool_flags_1 = tool_flags_1.appending("-json")
            work::vet_handle_stdout = print_json_diagnostics
        }
        if diff_flag {
            base::fatalf("go vet -diff flag requires -fix")
        }
    }
    if *fix_fix_flag != "" {
        fmt::fprintf(os::stderr, "go %s: the -fix=%s flag is obsolete and has no effect\n", cmd.name(), *fix_fix_flag)
        if slices::contains(strings::split(*fix_fix_flag, ","), "buildtag") {
            fmt::fprintf(os::stderr, "go %s: to enable the buildtag check, use -buildtag\n", cmd.name())
        }
    }
    work::vet_flags = tool_flags_1
    let pkg_opts = load::PackageOpts { mod_resolve_tests: true }
    let pkgs = load::packages_and_errors(module_loader, ctx, pkg_opts, pkg_args)
    load::check_package_errors(pkgs)
    if pkgs.length() == 0 {
        base::fatalf("no packages to %s", cmd.name())
    }
    let mutable b = work::new_builder("", module_loader.vendor_dir_or_empty)
    defer function() {
        {
            let err = b.close()
            if err != nil {
                base::fatal(err)
            }
        }
    }()
    let mutable root = &work::Action { mode: "go " + cmd.name() }
    let add_vet_action = function(p: &load::Package) {
        let act = b.vet_action(module_loader, work::MODE_BUILD, work::MODE_BUILD, apply_fixes, p)
        root.deps = root.deps.appending(act)
    }
    for p in pkgs {
        if apply_fixes {
            if (p.package_public.standard and strings::has_prefix(p.package_public.import_path, "vendor/")) or (p.package_public.module != nil and not p.package_public.module.main) {
                continue
            }
        }
        let (_, ptest, pxtest, perr) = load::test_packages_for(module_loader, ctx, pkg_opts, p, nil)
        if perr != nil {
            base::errorf("%v", perr.package_public.error)
            continue
        }
        if ptest.package_public.go_files.length() == 0 and ptest.package_public.cgo_files.length() == 0 and pxtest == nil {
            base::errorf("go: can't %s %s: no Go files in %s", cmd.name(), p.package_public.import_path, p.package_public.dir)
            continue
        }
        if ptest.package_public.go_files.length() > 0 or ptest.package_public.cgo_files.length() > 0 {
            add_vet_action(ptest)
        }
        if pxtest != nil {
            add_vet_action(pxtest)
        }
    }
    b.do(ctx, root)
    if apply_fixes {
        let contents = ({string: [byte]})::new()
        for act in root.deps {
            if act.fix_archive != "" {
                {
                    let err = read_zip(act.fix_archive, contents)
                    if err != nil {
                        base::errorf("reading archive of fixes: %v", err)
                        return
                    }
                }
            }
        }
        for (filename, content) in contents {
            {
                let err = os::write_file(filename, content, 0o644)
                if err != nil {
                    base::errorf("applying fix: %v", err)
                }
            }
        }
    }
}

// read_zip reads the zipfile entries into the provided map.
// It reports an error if updating the map would change an existing entry.
function read_zip(zipfile: string, mutable out: {string: [byte]}) -> Error {
    let (mutable r, err) = zip::open_reader(zipfile)
    if err != nil {
        return err
    }
    defer r.close()
    for f in r.reader.file {
        let (rc, mutable err) = f.open()
        if err != nil {
            return err
        }
        let (content, _re_1_1) = io::read_all(rc)
        err = _re_1_1
        rc.close()
        if err != nil {
            return err
        }
        {
            let (prev, ok) = out[f.file_header.name]
            if ok and not bytes::equal(prev, content) {
                return fmt::errorf("inconsistent fixes to file %v", f.file_header.name)
            }
        }
        out[f.file_header.name] = content
    }
    return nil
}

// copy_and_detect_diff copies the tool's stdout to the go command's stdout
// and sets exit status 1 if any output was produced (meaning diffs exist).
// This is used in -diff mode to implement the convention that "go fix -diff"
// exits non-zero when the diff is not empty, consistent with gofmt -d
// and go mod tidy -diff.
function copy_and_detect_diff(r: io::Reader) -> Error {
    stdouterr_mu.lock()
    defer stdouterr_mu.unlock()
    let (n, err) = io::copy(os::stdout, r)
    if err != nil {
        return fmt::errorf("copying diff output: %w", err)
    }
    if n > 0 {
        base::set_exit_status(1)
    }
    return nil
}

// print_json_diagnostics parses JSON (from the tool's stdout) and
// prints it (to stderr) in "file:line: message" form.
// It also ensures that we exit nonzero if there were diagnostics.
function print_json_diagnostics(r: io::Reader) -> Error {
    let (stdout, err) = io::read_all(r)
    if err != nil {
        return err
    }
    if stdout.length() > 0 {
        let mutable tree: JsonTree = nil
        {
            let err = json::unmarshal(stdout, &tree)
            if err != nil {
                return fmt::errorf("parsing JSON: %v", err)
            }
        }
        for (_, units) in tree {
            for (analyzer, msg) in units {
                if msg[0] == '[' {
                    let mutable diags: [JsonDiagnostic] = nil
                    {
                        let err = json::unmarshal(msg as [byte], &diags)
                        if err != nil {
                            return fmt::errorf("parsing JSON diagnostics: %v", err)
                        }
                    }
                    for diag in diags {
                        base::set_exit_status(1)
                        print_json_diagnostic(analyzer, diag)
                    }
                } else {
                    let mutable e = JsonError {}
                    {
                        let err = json::unmarshal(msg as [byte], &e)
                        if err != nil {
                            return fmt::errorf("parsing JSON error: %v", err)
                        }
                    }
                    base::set_exit_status(1)
                    return errors::new(e.err)
                }
            }
        }
    }
    return nil
}

let mutable stdouterr_mu: sync::Mutex

function print_json_diagnostic(analyzer: string, diag: JsonDiagnostic) {
    stdouterr_mu.lock()
    defer stdouterr_mu.unlock()
    struct Posn {
        file: string,
        line: integer,
        col: integer,
    }
    let parse_posn = function(s: string) -> (Posn, boolean) {
        let colon2 = strings::last_index_byte(s, ':')
        if colon2 < 0 {
            return (Posn {}, false)
        }
        let colon1 = strings::last_index_byte(s[..<colon2], ':')
        if colon1 < 0 {
            return (Posn {}, false)
        }
        let (line, mutable err) = strconv::atoi(s[colon1 + ":".length()..<colon2])
        if err != nil {
            return (Posn {}, false)
        }
        let (col, _re_2_1) = strconv::atoi(s[colon2 + ":".length()..])
        err = _re_2_1
        if err != nil {
            return (Posn {}, false)
        }
        return (Posn { file: s[..<colon1], line: line, col: col }, true)
    }
    let print = function(start: string, mutable end: string, message: string) {
        {
            let (posn, ok) = parse_posn(start)
            if ok {
                fmt::fprintf(os::stderr, "%s:%d:%d: %v\n", base::short_path(posn.file), posn.line, posn.col, message)
            } else {
                fmt::fprintf(os::stderr, "%s: %v\n", start, message)
            }
        }
        if context_flag >= 0 {
            if end == "" {
                end = start
            }
            let (start_posn, ok1) = parse_posn(start)
            let (end_posn, ok2) = parse_posn(end)
            if ok1 and ok2 {
                let (data, _) = os::read_file(start_posn.file)
                let lines = strings::split(data as string, "\n")
                {
                    let mutable i = start_posn.line - context_flag
                    while i <= end_posn.line + context_flag {
                        if 1 <= i and i <= lines.length() {
                            fmt::fprintf(os::stderr, "%d\t%s\n", i, lines[i - 1])
                        }
                        i += 1
                    }
                }
            }
        }
    }
    _ = analyzer
    print(diag.posn, diag.end, diag.message)
    for rel in diag.related {
        print(rel.posn, rel.end, "\t" + rel.message)
    }
}

// A jsonTree is a mapping from package ID to analysis name to result.
// Each result is either a jsonError or a list of jsonDiagnostic.
type JsonTree = {string: {string: json::RawMessage}}

struct JsonError {
    export err: string `json:"error"`,
}

// A jsonTextEdit describes the replacement of a portion of a file.
// Start and End are zero-based half-open indices into the original byte
// sequence of the file, and New is the new text.
struct JsonTextEdit {
    export filename: string `json:"filename"`,
    export start: integer `json:"start"`,
    export end: integer `json:"end"`,
    export new: string `json:"new"`,
}

// A jsonSuggestedFix describes an edit that should be applied as a whole or not
// at all. It might contain multiple TextEdits/text_edits if the SuggestedFix
// consists of multiple non-contiguous edits.
struct JsonSuggestedFix {
    export message: string `json:"message"`,
    export edits: [JsonTextEdit] `json:"edits"`,
}

// A jsonDiagnostic describes the json schema of an analysis.Diagnostic.
struct JsonDiagnostic {
    export category: string `json:"category,omitempty"`,
    export posn: string `json:"posn"`,
    export end: string `json:"end"`,
    export message: string `json:"message"`,
    export suggested_fixes: [JsonSuggestedFix] `json:"suggested_fixes,omitempty"`,
    export related: [JsonRelatedInformation] `json:"related,omitempty"`,
}

// A jsonRelatedInformation describes a secondary position and message related to
// a primary diagnostic.
struct JsonRelatedInformation {
    export posn: string `json:"posn"`,
    export end: string `json:"end"`,
    export message: string `json:"message"`,
}
