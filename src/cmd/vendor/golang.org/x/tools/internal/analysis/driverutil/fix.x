// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package driverutil defines implementation helper functions for
// analysis drivers such as unitchecker, {single,multi}checker, and
// analysistest.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/analysis/driverutil/fix.go
module driverutil

import bytes
import fmt
import go.ast
import go.parser
import go.printer
import go.token
import go.types
import log
import maps
import os
import sort
import strconv
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/ast/astutil"
import "golang.org/x/tools/internal/astutil/free"
import "golang.org/x/tools/internal/diff"

// FixAction abstracts a checker action (running one analyzer on one
// package) for the purposes of applying its diagnostics' fixes.
export struct FixAction {
    export name: string,
    export pkg: &types::Package,
    export files: [&ast::File],
    export file_set: &token::FileSet,
    export read_file_func: ReadFileFunc,
    export diagnostics: [analysis::Diagnostic],
}

// apply_fixes attempts to apply the first suggested fix associated
// with each diagnostic reported by the specified actions.
// All fixes must have been validated by `validate_fixes`.
// Each fix is treated as an independent change; fixes are merged in
// an arbitrary deterministic order as if by a three-way diff tool
// such as the UNIX diff3 command or 'git merge'. Any fix that cannot be
// cleanly merged is discarded, in which case the final summary tells
// the user to re-run the tool.
// TODO(adonovan): make the checker tool re-run the analysis itself.
// When the same file is analyzed as a member of both a primary
// package "p" and a test-augmented package "p [p.test]", there may be
// duplicate diagnostics and fixes. One set of fixes will be applied
// and the other will be discarded; but re-running the tool may then
// show zero fixes, which may cause the confused user to wonder what
// happened to the other ones.
// TODO(adonovan): consider pre-filtering completely identical fixes.
// A common reason for overlapping fixes is duplicate additions of the
// same import. The merge algorithm may often cleanly resolve such
// fixes, coalescing identical edits, but the merge may sometimes be
// confused by nearby changes.
// Even when merging succeeds, there is no guarantee that the
// composition of the two fixes is semantically correct. Coalescing
// identical edits is appropriate for imports, but not for, say,
// increments to a counter variable; the correct resolution in that
// case might be to increment it twice.
// Or consider two fixes that each delete the penultimate reference to
// a local variable: each fix is sound individually, and they may be
// textually distant from each other, but when both are applied, the
// program is no longer valid because it has an unreferenced local
// variable. (ApplyFixes solves the analogous problem for imports by
// eliminating imports whose name is unreferenced in the remainder of
// the fixed file.)
// Merging depends on both the order of fixes and they order of edits
// within them. For example, if three fixes add import "a" twice and
// import "b" once, the two imports of "a" may be combined if they
// appear in order [a, a, b], or not if they appear as [a, b, a].
// TODO(adonovan): investigate an algebraic approach to imports;
// that is, for fixes to Go source files, convert changes within the
// import(...) portion of the file into semantic edits, compose those
// edits algebraically, then convert the result back to edits.
// applyFixes returns success if all fixes are valid, could be cleanly
// merged, and the corresponding files were successfully updated.
// If printDiff (from the -diff flag) is set, instead of updating the
// files it display the final patch composed of all the cleanly merged
// fixes. (It is tempting to factor printDiff as just a variant of
// writeFile that is provided the old and new content, but it's hard
// to generate a good summary that way.)
// TODO(adonovan): handle file-system level aliases such as symbolic
// links using robustio.FileID.
export function apply_fixes(actions: [FixAction], write_file: (string, [byte]) -> Error, print_diff: boolean, verbose: boolean) -> Error {
    let mutable generated = ({&token::File: boolean})::new()
    // Select fixes to apply.
    // If there are several for a given Diagnostic, choose the first.
    // Preserve the order of iteration, for determinism.
    struct Fixact {
        fix: &analysis::SuggestedFix,
        act: FixAction,
    }
    let mutable fixes: [&Fixact] = nil
    for act in actions {
        for file in act.files {
            let tok_file = act.file_set.file(file.file_start)
            {
                let (_, seen) = generated[tok_file]
                if not seen {
                    generated[tok_file] = ast::is_generated(file)
                }
            }
        }
        for diag in act.diagnostics {
            for i in 0..<diag.suggested_fixes.length() {
                let fix = &diag.suggested_fixes[i]
                if i == 0 {
                    fixes = fixes.appending(&Fixact { fix: fix, act: act })
                } else {
                    log::printf("%s: ignoring alternative fix %q", act.name, fix.message)
                }
            }
        }
    }
    let mutable baseline_content = ({string: [byte]})::new()
    let get_baseline = function(read_file: ReadFileFunc, filename: string) -> ([byte], Error) {
        let (mutable content, ok) = baseline_content[filename]
        if not ok {
            let mutable err: Error = nil
            (content, err) = read_file(filename)
            if err != nil {
                return (nil, err)
            }
            baseline_content[filename] = content
        }
        return (content, nil)
    }
    let accumulated_edits = ({string: [diff::Edit]})::new()
    let mutable file_pkgs = ({string: &types::Package})::new()
    let mutable good_fixes = 0
    let mutable skipped_fixes = 0
    label 'fixloop:
    for fixact in fixes {
        for edit in fixact.fix.text_edits {
            let file = fixact.act.file_set.file(edit.pos)
            if generated[file] {
                skipped_fixes += 1
                continue 'fixloop
            }
        }
        let mutable file_edits = ({string: [diff::Edit]})::new()
        for edit in fixact.fix.text_edits {
            let mutable file = fixact.act.file_set.file(edit.pos)
            file_pkgs[file.name()] = fixact.act.pkg
            let (baseline, err) = get_baseline(fixact.act.read_file_func, file.name())
            if err != nil {
                log::printf("skipping fix to file %s: %v", file.name(), err)
                continue 'fixloop
            }
            if file.size() != baseline.length() {
                return fmt::errorf("concurrent file modification detected in file %s (size changed from %d -> %d bytes); aborting fix", file.name(), file.size(), baseline.length())
            }
            file_edits[file.name()] = file_edits[file.name()].appending(diff::Edit { start: file.offset(edit.pos), end: file.offset(edit.end), new: edit.new_text as string })
        }
        let mutable after = ({string: [diff::Edit]})::new()
        for (file, edits) in file_edits {
            {
                let prev = accumulated_edits[file]
                if prev.length() > 0 {
                    let (merged, ok) = diff::merge(prev, edits)
                    if not ok {
                        if false {
                            log::printf("%s: fix %s conflicts", fixact.act.name, fixact.fix.message)
                        }
                        continue 'fixloop
                    }
                    edits = merged
                }
            }
            after[file] = edits
        }
        good_fixes += 1
        maps::copy(accumulated_edits, after)
        if false {
            log::printf("%s: fix %s applied", fixact.act.name, fixact.fix.message)
        }
    }
    let bad_fixes = fixes.length() - good_fixes - skipped_fixes
    let mutable files: [string] = nil
    for file in accumulated_edits.keys() {
        files = files.appending(file)
    }
    sort::strings(files)
    let mutable files_updated: integer = 0
    let mutable total_files: integer = 0
    for file in files {
        let edits = accumulated_edits[file]
        if edits.length() == 0 {
            continue
        }
        let baseline = baseline_content[file]
        let (mutable final, err) = diff::apply_bytes(baseline, edits)
        if err != nil {
            log::fatalf("internal error in diff.ApplyBytes: %v", err)
        }
        {
            let (formatted, err) = format_source_remove_imports(file_pkgs[file], final)
            if err == nil {
                final = formatted
            }
        }
        if print_diff {
            let unified = diff::unified(file + " (old)", file + " (new)", baseline as string, final as string)
            os::stdout.write_string(unified)
        } else {
            total_files += 1
            {
                let err = write_file(file, final)
                if err != nil {
                    log::println(err)
                    continue
                }
            }
            files_updated += 1
        }
    }
    if bad_fixes > 0 or files_updated < total_files {
        if print_diff {
            return fmt::errorf("%d of %s skipped (e.g. due to conflicts)", bad_fixes, plural(fixes.length(), "fix", "fixes"))
        } else {
            return fmt::errorf("applied %d of %s; %s updated. (Re-run the command to apply more.)", good_fixes, plural(fixes.length(), "fix", "fixes"), plural(files_updated, "file", "files"))
        }
    }
    if verbose {
        if skipped_fixes > 0 {
            log::printf("skipped %s that would edit generated files", plural(skipped_fixes, "fix", "fixes"))
        }
        log::printf("applied %s, updated %s", plural(fixes.length(), "fix", "fixes"), plural(files_updated, "file", "files"))
    }
    return nil
}

// format_source_remove_imports is a variant of [format.Source] that
// removes imports that became redundant when fixes were applied.
// Import removal is necessarily heuristic since we do not have type
// information for the fixed file and thus cannot accurately tell
// whether k is among the free names of T{k: 0}, which requires
// knowledge of whether T is a struct type.
// Like [imports.Process] (the core of x/tools/cmd/goimports), it also
// merges import decls.
export function format_source_remove_imports(pkg: &types::Package, src: [byte]) -> ([byte], Error) {
    let fset = token::new_file_set()
    let (file, err) = parser::parse_file(fset, "fixed.go", src, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        return (nil, err)
    }
    ast::sort_imports(fset, file)
    remove_unneeded_imports(fset, pkg, file)
    // PRINTER_NORMALIZE_NUMBERS means to canonicalize number literal prefixes
    // and exponents while printing. See https://golang.org/doc/go1.13#gofmt.
    // This value is defined in go/printer specifically for go/format and cmd/gofmt.
    const PRINTER_NORMALIZE_NUMBERS = 1 << 30
    let mutable cfg = &printer::Config { mode: printer::USE_SPACES | printer::TAB_INDENT | PRINTER_NORMALIZE_NUMBERS, tabwidth: 8 }
    let mutable buf = bytes::Buffer {}
    {
        let err = cfg.fprint(&buf, fset, file)
        if err != nil {
            return (nil, err)
        }
    }
    return (buf.bytes(), nil)
}

// remove_unneeded_imports removes import specs that are not referenced
// within the fixed file. It uses `free::names` to heuristically
// approximate the set of imported names needed by the body of the
// file based only on syntax.
// pkg provides type information about the unmodified package, in
// particular the name that would implicitly be declared by a
// non-renaming import of a given existing dependency.
function remove_unneeded_imports(fset: &token::FileSet, mutable pkg: &types::Package, file: &ast::File) {
    let mutable package_names = ({string: string})::new()
    let mutable visit: (&types::Package) -> unit = nil
    visit = function(mutable pkg: &types::Package) {
        if package_names[pkg.path()] == "" {
            package_names[pkg.path()] = pkg.name()
            for imp in pkg.imports() {
                visit(imp)
            }
        }
    }
    for imp in pkg.imports() {
        visit(imp)
    }
    let freenames = ({string: boolean})::new()
    for decl in file.decls {
        {
            let (decl, ok) = try_as<&ast::GenDecl>(decl)
            if ok and decl.tok == token::IMPORT {
                continue
            }
        }
        // TODO(adonovan): we could do better than includeComplitIdents=false
        // since we have type information about the unmodified package,
        // which is a good source of heuristics.
        const INCLUDE_COMPLIT_IDENTS = false
        maps::copy(freenames, free::names(decl, INCLUDE_COMPLIT_IDENTS))
    }
    let mutable deletions: [() -> unit] = nil
    for spec in file.imports {
        let (path, err) = strconv::unquote(spec.path.value)
        if err != nil {
            continue
        }
        let mutable explicit = ""
        if spec.name != nil {
            explicit = spec.name.name
        }
        let mutable name = explicit
        if name == "" {
            name = package_names[path]
        }
        when name is {
            "" => {
                continue
            }
            "." => {
                continue
            }
            "_" => {
                continue
            }
        }
        if not freenames[name] {
            deletions = deletions.appending(function() {
                astutil::delete_named_import(fset, file, explicit, path)
            })
        }
    }
    for del in deletions {
        del()
    }
}

// plural returns "n nouns", selecting the plural form as approriate.
function plural(n: integer, singular: string, plural: string) -> string {
    if n == 1 {
        return "1 " + singular
    } else {
        return fmt::sprintf("%d %s", n, plural)
    }
}
