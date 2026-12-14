// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Action graph execution methods related to coverage.

// Translated from go1.27.5 src/cmd/go/internal/work/cover.go
module work

import cmd.go.internal.cfg
import cmd.go.internal.str
import cmd.internal.cov.covcmd
import context
import encoding.json
import fmt
import internal.coverage
import io
import os
import path.filepath

// Builder.cov_data invokes "go tool covdata" with the specified arguments
// as part of the execution of action 'a'.
export function (mutable b: &Builder).cov_data(a: &Action, cmdargs: [any]...) -> ([byte], Error) {
    let cmdline = str::string_list(cmdargs...)
    let mutable args = ([string])::with_length(0).extend(cfg::build_toolexec)
    args = args.appending_all([filepath::join(cfg::goroo_tbin, "go"), "tool", "covdata"])
    args = args.extend(cmdline)
    return b.shell(a).run_out(a.objdir, nil, args)
}

// build_action_cover_meta_file locates and returns the path of the
// meta-data file written by the "go tool cover" step as part of the
// build action for the "go test -cover" run action 'runAct'. Note
// that if the package has no functions the meta-data file will exist
// but will be empty; in this case the return is an empty string.
export function build_action_cover_meta_file(run_act: &Action) -> (string, Error) {
    let p = run_act.package
    let barrier_act = run_act.deps[0]
    for i in 0..<barrier_act.deps.length() {
        let pred = barrier_act.deps[i]
        if pred.mode != "build" or pred.package == nil {
            continue
        }
        if pred.package.package_public.import_path == p.package_public.import_path {
            let meta_file = pred.objdir + covcmd::meta_file_for_package(p.package_public.import_path)
            if cfg::build_n {
                return (meta_file, nil)
            }
            let (mutable f, err) = os::open(meta_file)
            if err != nil {
                return ("", err)
            }
            defer f.close()
            let (fi, err2) = f.stat()
            if err2 != nil {
                return ("", err2)
            }
            if fi.size() == 0 {
                return ("", nil)
            }
            return (meta_file, nil)
        }
    }
    return ("", fmt::errorf("internal error: unable to locate build action for package %q run action", p.package_public.import_path))
}

// write_coverage_percent writes out to the writer 'w' a "percent
// statements covered" for the package whose test-run action is
// 'runAct', based on the meta-data file 'mf'. This helper is used in
// cases where a user runs "go test -cover" on a package that has
// functions but no tests; in the normal case (package has tests)
// the percentage is written by the test binary when it runs.
export function write_coverage_percent(mutable b: &Builder, run_act: &Action, mf: string, w: io::Writer) -> Error {
    let dir = filepath::dir(mf)
    let (output, cerr) = b.cov_data(run_act, "percent", "-i", dir)
    if cerr != nil {
        return b.shell(run_act).report_cmd("", "", output, cerr)
    }
    let (_, werr) = w.write(output)
    return werr
}

// write_coverage_profile writes out a coverage profile fragment for the
// package whose test-run action is 'runAct'; content is written to
// the file 'outf' based on the coverage meta-data info found in
// 'mf'. This helper is used in cases where a user runs "go test
// -cover" on a package that has functions but no tests.
export function write_coverage_profile(mutable b: &Builder, run_act: &Action, mf: string, outf: string, w: io::Writer) -> Error {
    let dir = filepath::dir(mf)
    let (output, err) = b.cov_data(run_act, "textfmt", "-i", dir, "-o", outf)
    if err != nil {
        return b.shell(run_act).report_cmd("", "", output, err)
    }
    let (_, werr) = w.write(output)
    return werr
}

// write_cover_meta_files_file writes out a summary file ("meta-files
// file") as part of the action function for the "writeCoverMeta"
// pseudo action employed during "go test -coverpkg" runs where there
// are multiple tests and multiple packages covered. It builds up a
// table mapping package import path to meta-data file fragment and
// writes it out to a file where it can be read by the various test
// run actions. Note that this function has to be called A) after the
// build actions are complete for all packages being tested, and B)
// before any of the "run test" actions for those packages happen.
// This requirement is enforced by adding making this action ("a")
// dependent on all test package build actions, and making all test
// run actions dependent on this action.
export function write_cover_meta_files_file(mutable b: &Builder, ctx: context::Context, a: &Action) -> Error {
    let mutable sh = b.shell(a)
    let mutable collection = coverage::MetaFileCollection {}
    for i in 0..<a.deps.length() {
        let dep = a.deps[i]
        if dep.mode != "build" {
            panic("unexpected mode " + dep.mode)
        }
        let meta_files_file = dep.objdir + covcmd::meta_file_for_package(dep.package.package_public.import_path)
        {
            let (fi, err) = os::stat(meta_files_file)
            if err != nil {
                continue
            } else if fi.size() == 0 {
                continue
            }
        }
        collection.import_paths = collection.import_paths.appending(dep.package.package_public.import_path)
        collection.meta_file_fragments = collection.meta_file_fragments.appending(meta_files_file)
    }
    let (mutable data, err) = json::marshal(collection)
    if err != nil {
        return fmt::errorf("marshal MetaFileCollection: %v", err)
    }
    data = data.appending('\n')
    {
        let err = sh.mkdir(a.objdir)
        if err != nil {
            return err
        }
    }
    let mfpath = a.objdir + coverage::META_FILES_FILE_NAME
    {
        let err = sh.write_file(mfpath, data)
        if err != nil {
            return fmt::errorf("writing metafiles file: %v", err)
        }
    }
    return nil
}
