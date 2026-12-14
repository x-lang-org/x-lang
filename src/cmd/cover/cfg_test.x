// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cover/cfg_test.go
module main_test

import cmd.internal.cov.covcmd
import encoding.json
import fmt
import internal.testenv
import os
import path.filepath
import strings
import testing

function write_file(mutable t: &testing::T, path: string, contents: [byte]) {
    {
        let err = os::write_file(path, contents, 0o666)
        if err != nil {
            t.common.fatalf("os.WriteFile(%s) failed: %v", path, err)
        }
    }
}

function write_pkg_config(mutable t: &testing::T, outdir: string, tag: string, ppath: string, pname: string, gran: string, mpath: string) -> string {
    let incfg = filepath::join(outdir, tag + "incfg.txt")
    let outcfg = filepath::join(outdir, "outcfg.txt")
    let p = covcmd::CoverPkgConfig {
        pkg_path: ppath,
        pkg_name: pname,
        granularity: gran,
        out_config: outcfg,
        emit_meta_file: mpath,
    }
    let (data, err) = json::marshal(p)
    if err != nil {
        t.common.fatalf("json.Marshal failed: %v", err)
    }
    write_file(t, incfg, data)
    return incfg
}

function write_out_file_list(mutable t: &testing::T, infiles: [string], outdir: string, tag: string) -> ([string], string) {
    let outfilelist = filepath::join(outdir, tag + "outfilelist.txt")
    let mutable sb = strings::Builder {}
    let cv = filepath::join(outdir, "covervars.go")
    let mutable outfs = [cv]
    fmt::fprintf(&sb, "%s\n", cv)
    for inf in infiles {
        let base = filepath::base(inf)
        let of = filepath::join(outdir, tag + ".cov." + base)
        outfs = outfs.appending(of)
        fmt::fprintf(&sb, "%s\n", of)
    }
    {
        let err = os::write_file(outfilelist, sb.string() as [byte], 0o666)
        if err != nil {
            t.common.fatalf("writing %s: %v", outfilelist, err)
        }
    }
    return (outfs, outfilelist)
}

function run_pkg_cover(t: &testing::T, outdir: string, tag: string, incfg: string, mode: string, infiles: [string], err_expected: boolean) -> ([string], string, string) {
    let outcfg = filepath::join(outdir, "outcfg.txt")
    let (outfiles, outfilelist) = write_out_file_list(t, infiles, outdir, tag)
    let mutable args = ["-pkgcfg", incfg, "-mode=" + mode, "-var=var" + tag, "-outfilelist", outfilelist]
    args = args.extend(infiles)
    let cmd = testenv::command(t, testcover(t), args...)
    if err_expected {
        let errmsg = run_expecting_error(cmd, t)
        return (nil, "", errmsg)
    } else {
        run(cmd, t)
        return (outfiles, outcfg, "")
    }
}

export function test_cover_with_cfg(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    t.parallel()
    let tpath = filepath::join("testdata", "pkgcfg")
    let dir = temp_dir(t)
    let instdira = filepath::join(dir, "insta")
    {
        let err = os::mkdir(instdira, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let scenarios: [struct { mode: string, gran: string }] = [struct { mode: string, gran: string } { mode: "count", gran: "perblock" }, struct { mode: string, gran: string } { mode: "set", gran: "perfunc" }, struct { mode: string, gran: string } { mode: "regonly", gran: "perblock" }]
    let mutable incfg: string = ""
    let apkgfiles = [filepath::join(tpath, "a", "a.go")]
    for scenario in scenarios {
        let ppath = "cfg/a"
        let pname = "a"
        let mode = scenario.mode
        let gran = scenario.gran
        let tag = mode + "_" + gran
        incfg = write_pkg_config(t, instdira, tag, ppath, pname, gran, "")
        let (ofs, outcfg, _) = run_pkg_cover(t, instdira, tag, incfg, mode, apkgfiles, false)
        t.common.logf("outfiles: %+v\n", ofs)
        let mutable bargs = ["tool", "compile", "-p", "a", "-coveragecfg", outcfg]
        bargs = bargs.extend(ofs)
        let mutable cmd = testenv::command(t, testenv::go_tool_path(t), bargs...)
        cmd.dir = instdira
        run(cmd, t)
    }
    let mode = "atomic"
    let err_expected = true
    let tag = "errors"
    let (_, _, mutable errmsg) = run_pkg_cover(t, instdira, tag, "/not/a/file", mode, apkgfiles, err_expected)
    let mutable want = "error reading pkgconfig file"
    if not strings::contains(errmsg, want) {
        t.common.errorf("'bad config file' test: wanted %s got %s", want, errmsg)
    }
    t.common.logf("mangling in config")
    write_file(t, incfg, "blah=foo\n" as [byte])
    (_, _, errmsg) = run_pkg_cover(t, instdira, tag, incfg, mode, apkgfiles, err_expected)
    want = "error reading pkgconfig file"
    if not strings::contains(errmsg, want) {
        t.common.errorf("'bad config file' test: wanted %s got %s", want, errmsg)
    }
    t.common.logf("writing empty config")
    write_file(t, incfg, "\n" as [byte])
    (_, _, errmsg) = run_pkg_cover(t, instdira, tag, incfg, mode, apkgfiles, err_expected)
    if not strings::contains(errmsg, want) {
        t.common.errorf("'bad config file' test: wanted %s got %s", want, errmsg)
    }
}

export function test_cover_on_package_with_no_test_files(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    t.run("YesFuncsNoTests", function(t: &testing::T) {
        test_cover_no_tests_yes_funcs(t)
    })
    t.run("NoFuncsNoTests", function(t: &testing::T) {
        test_cover_no_tests_no_funcs(t)
    })
}

function test_cover_no_tests_yes_funcs(mutable t: &testing::T) {
    t.parallel()
    let dir = temp_dir(t)
    let tpath = filepath::join("testdata", "pkgcfg")
    let pkg1files = [filepath::join(tpath, "yesFuncsNoTests", "yfnt.go")]
    let ppath = "cfg/yesFuncsNoTests"
    let pname = "yesFuncsNoTests"
    let mode = "count"
    let gran = "perblock"
    let tag = mode + "_" + gran
    let instdir = filepath::join(dir, "inst")
    {
        let err = os::mkdir(instdir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mdir = filepath::join(dir, "meta")
    {
        let err = os::mkdir(mdir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mpath = filepath::join(mdir, "covmeta.xxx")
    let incfg = write_pkg_config(t, instdir, tag, ppath, pname, gran, mpath)
    let (_, _, errmsg) = run_pkg_cover(t, instdir, tag, incfg, mode, pkg1files, false)
    if errmsg != "" {
        t.common.fatalf("runPkgCover err: %q", errmsg)
    }
    {
        let (mutable inf, err) = os::open(mpath)
        if err != nil {
            t.common.fatalf("meta-data file not created: %v", err)
        } else {
            inf.close()
        }
    }
    let cdargs = ["tool", "covdata", "percent", "-i", mdir]
    let cmd = testenv::command(t, testenv::go_tool_path(t), cdargs...)
    run(cmd, t)
}

function test_cover_no_tests_no_funcs(mutable t: &testing::T) {
    t.parallel()
    let dir = temp_dir(t)
    let tpath = filepath::join("testdata", "pkgcfg")
    let pkgfiles = [filepath::join(tpath, "noFuncsNoTests", "nfnt.go")]
    let pname = "noFuncsNoTests"
    let mode = "count"
    let gran = "perblock"
    let ppath = "cfg/" + pname
    let tag = mode + "_" + gran
    let instdir = filepath::join(dir, "inst2")
    {
        let err = os::mkdir(instdir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mdir = filepath::join(dir, "meta2")
    {
        let err = os::mkdir(mdir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mpath = filepath::join(mdir, "covmeta.yyy")
    let incfg = write_pkg_config(t, instdir, tag, ppath, pname, gran, mpath)
    let (_, _, errmsg) = run_pkg_cover(t, instdir, tag, incfg, mode, pkgfiles, false)
    if errmsg != "" {
        t.common.fatalf("runPkgCover err: %q", errmsg)
    }
    {
        let (mutable inf, err) = os::open(mpath)
        if err != nil {
            t.common.fatalf("opening meta-data file: error %v", err)
        } else {
            defer inf.close()
            let (fi, err) = inf.stat()
            if err != nil {
                t.common.fatalf("stat meta-data file: %v", err)
            }
            if fi.size() != 0 {
                t.common.fatalf("want zero-sized meta-data file got size %d", fi.size())
            }
        }
    }
}
