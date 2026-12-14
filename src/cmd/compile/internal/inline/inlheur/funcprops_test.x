// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/funcprops_test.go
module inlheur

import bufio
import encoding.json
import flag
import fmt
import internal.testenv
import os
import path.filepath
import regexp
import strconv
import strings
import testing
import time

let remasterflag = flag::bool("update-expected", false, "if true, generate updated golden results in testcases for all props tests")

export function test_func_properties(mutable t: &testing::T) {
    let td = t.common.temp_dir()
    testenv::must_have_go_build(t)
    let testcases = ["funcflags", "returns", "params", "acrosscall", "calls", "returns2"]
    for tc in testcases {
        let (dumpfile, err) = gather_props_dump_for_file(t, tc, td)
        if err != nil {
            t.common.fatalf("dumping func props for %q: error %v", tc, err)
        }
        let (dentries, dcsites, derr) = read_dump(t, dumpfile)
        if derr != nil {
            t.common.fatalf("reading func prop dump: %v", derr)
        }
        if *remasterflag {
            update_expected(t, tc, dentries, dcsites)
            continue
        }
        let (epath, egerr) = gen_expected(td, tc)
        if egerr != nil {
            t.common.fatalf("generating expected func prop dump: %v", egerr)
        }
        let (eentries, ecsites, eerr) = read_dump(t, epath)
        if eerr != nil {
            t.common.fatalf("reading expected func prop dump: %v", eerr)
        }
        let n = dentries.length()
        let mutable eidx = 0
        {
            let mutable i = 0
            while i < n {
                let mutable dentry = dentries[i]
                let dcst = dcsites[i]
                if not interesting_to_compare(dentry.fname) {
                    i += 1
                    continue
                }
                if eidx >= eentries.length() {
                    t.common.errorf("testcase %s missing expected entry for %s, skipping", tc, dentry.fname)
                    i += 1
                    continue
                }
                let mutable eentry = eentries[eidx]
                let ecst = ecsites[eidx]
                eidx += 1
                if dentry.fname != eentry.fname {
                    t.common.errorf("got fn %q wanted %q, skipping checks", dentry.fname, eentry.fname)
                    i += 1
                    continue
                }
                compare_entries(t, tc, &dentry, dcst, &eentry, ecst)
                i += 1
            }
        }
    }
}

function prop_bits_to_string<T: interface { function string() -> string }>(sl: [T]) -> string {
    let mutable sb = strings::Builder {}
    for (i, f) in sl {
        fmt::fprintf(&sb, "%d: %s\n", i, f.string())
    }
    return sb.string()
}

function compare_entries(mutable t: &testing::T, tc: string, dentry: &FnInlHeur, dcsites: EncodedCallSiteTab, eentry: &FnInlHeur, ecsites: EncodedCallSiteTab) {
    let dfp = dentry.props
    let efp = eentry.props
    let dfn = dentry.fname
    if dfp.flags != efp.flags {
        t.common.errorf("testcase %q: Flags mismatch for %q: got %s, wanted %s", tc, dfn, dfp.flags.string(), efp.flags.string())
    }
    let rgot = prop_bits_to_string<ResultPropBits>(dfp.result_flags)
    let rwant = prop_bits_to_string<ResultPropBits>(efp.result_flags)
    if rgot != rwant {
        t.common.errorf("testcase %q: Results mismatch for %q: got:\n%swant:\n%s", tc, dfn, rgot, rwant)
    }
    let pgot = prop_bits_to_string<ParamPropBits>(dfp.param_flags)
    let pwant = prop_bits_to_string<ParamPropBits>(efp.param_flags)
    if pgot != pwant {
        t.common.errorf("testcase %q: Params mismatch for %q: got:\n%swant:\n%s", tc, dfn, pgot, pwant)
    }
    for (k, ve) in ecsites {
        {
            let (vd, ok) = dcsites[k]
            if not ok {
                t.common.errorf("testcase %q missing expected callsite %q in func %q", tc, k, dfn)
                continue
            } else {
                if vd != ve {
                    t.common.errorf("testcase %q callsite %q in func %q: got %+v want %+v", tc, k, dfn, vd.string(), ve.string())
                }
            }
        }
    }
    for k in dcsites.keys() {
        {
            let (_, ok) = ecsites[k]
            if not ok {
                t.common.errorf("testcase %q unexpected extra callsite %q in func %q", tc, k, dfn)
            }
        }
    }
}

struct DumpReader {
    s: &bufio::Scanner,
    t: &testing::T,
    p: string,
    ln: integer,
}

// read_dump reads in the contents of a dump file produced
// by the "-d=dumpinlfuncprops=..." command line flag by the Go
// compiler. It breaks the dump down into separate sections
// by function, then deserializes each func section into a
// fnInlHeur object and returns a slice of those objects.
function read_dump(mutable t: &testing::T, path: string) -> ([FnInlHeur], [EncodedCallSiteTab], Error) {
    let (content, err) = os::read_file(path)
    if err != nil {
        return (nil, nil, err)
    }
    let mutable dr = &DumpReader { s: bufio::new_scanner(strings::new_reader(content as string)), t: t, p: path, ln: 1 }
    let mutable found = false
    while dr.scan() {
        if dr.cur_line() == PREAMBLE_DELIMITER {
            found = true
            break
        }
    }
    if not found {
        return (nil, nil, fmt::errorf("malformed testcase file %s, missing preamble delimiter", path))
    }
    let mutable res = []
    let mutable csres = []
    loop {
        let (dentry, dcst, err) = dr.read_entry()
        if err != nil {
            t.common.fatalf("reading func prop dump: %v", err)
        }
        if dentry.fname == "" {
            break
        }
        res = res.appending(dentry)
        csres = csres.appending(dcst)
    }
    return (res, csres, nil)
}

function (mutable dr: &DumpReader).scan() -> boolean {
    let v = dr.s.scan()
    if v {
        dr.ln += 1
    }
    return v
}

function (mutable dr: &DumpReader).cur_line() -> string {
    let res = strings::trim_space(dr.s.text())
    if not strings::has_prefix(res, "// ") {
        dr.t.common.fatalf("malformed line %s:%d, no comment: %s", dr.p, dr.ln, res)
    }
    return res[3..]
}

// DumpReader.read_obj_blob reads in a series of commented lines until
// it hits a delimiter, then returns the contents of the comments.
function (mutable dr: &DumpReader).read_obj_blob(delim: string) -> (string, Error) {
    let mutable sb = strings::Builder {}
    let mutable found_delim = false
    while dr.scan() {
        let line = dr.cur_line()
        if delim == line {
            found_delim = true
            break
        }
        sb.write_string(line + "\n")
    }
    {
        let err = dr.s.err()
        if err != nil {
            return ("", err)
        }
    }
    if not found_delim {
        return ("", fmt::errorf("malformed input %s, missing delimiter %q", dr.p, delim))
    }
    return (sb.string(), nil)
}

// DumpReader.read_entry reads a single function's worth of material from
// a file produced by the "-d=dumpinlfuncprops=..." command line
// flag. It deserializes the json for the func properties and
// returns the resulting properties and function name. EOF is
// signaled by a nil FuncProps return (with no error
function (mutable dr: &DumpReader).read_entry() -> (FnInlHeur, EncodedCallSiteTab, Error) {
    let mutable func_inl_heur = FnInlHeur {}
    let mutable callsites: EncodedCallSiteTab = nil
    if not dr.scan() {
        return (func_inl_heur, callsites, nil)
    }
    let info = dr.cur_line()
    let chunks = strings::fields(info)
    func_inl_heur.file = chunks[0]
    func_inl_heur.fname = chunks[1]
    {
        let (_, err) = fmt::sscanf(chunks[2], "%d", &func_inl_heur.line)
        if err != nil {
            return (func_inl_heur, callsites, fmt::errorf("scanning line %q: %v", info, err))
        }
    }
    loop {
        if not dr.scan() {
            break
        }
        if dr.cur_line() == COM_DELIMITER {
            break
        }
    }
    dr.scan()
    let mutable line = dr.cur_line()
    let fp = &FuncProps {}
    {
        let err = json::unmarshal(line as [byte], fp)
        if err != nil {
            return (func_inl_heur, callsites, err)
        }
    }
    func_inl_heur.props = fp
    callsites = EncodedCallSiteTab::new()
    while dr.scan() {
        let line = dr.cur_line()
        if line == CS_DELIMITER {
            break
        }
        let fields = strings::fields(line)
        if fields.length() != 12 {
            return (func_inl_heur, nil, fmt::errorf("malformed callsite (nf=%d) %s line %d: %s", fields.length(), dr.p, dr.ln, line))
        }
        if fields[2] != "flagstr" or fields[4] != "flagval" or fields[6] != "score" or fields[8] != "mask" or fields[10] != "maskstr" {
            return (func_inl_heur, nil, fmt::errorf("malformed callsite %s line %d: %s", dr.p, dr.ln, line))
        }
        let tag = fields[1]
        let flagstr = fields[5]
        let (flags, err) = strconv::atoi(flagstr)
        if err != nil {
            return (func_inl_heur, nil, fmt::errorf("bad flags val %s line %d: %q err=%v", dr.p, dr.ln, line, err))
        }
        let scorestr = fields[7]
        let (score, err2) = strconv::atoi(scorestr)
        if err2 != nil {
            return (func_inl_heur, nil, fmt::errorf("bad score val %s line %d: %q err=%v", dr.p, dr.ln, line, err2))
        }
        let maskstr = fields[9]
        let (mask, err3) = strconv::atoi(maskstr)
        if err3 != nil {
            return (func_inl_heur, nil, fmt::errorf("bad mask val %s line %d: %q err=%v", dr.p, dr.ln, line, err3))
        }
        callsites[tag] = PropsAndScore { props: flags as CSPropBits, score: score, mask: mask as ScoreAdjustTyp }
    }
    dr.scan()
    line = dr.cur_line()
    if line != FN_DELIMITER {
        return (func_inl_heur, nil, fmt::errorf("malformed testcase file %q, missing delimiter %q", dr.p, FN_DELIMITER))
    }
    return (func_inl_heur, callsites, nil)
}

// gather_props_dump_for_file builds the specified testcase 'testcase' from
// testdata/props passing the "-d=dumpinlfuncprops=..." compiler option,
// to produce a properties dump, then returns the path of the newly
// created file. NB: we can't use "go tool compile" here, since
// some of the test cases import stdlib packages (such as "os").
// This means using "go build", which is problematic since the
// Go command can potentially cache the results of the compile step,
// causing the test to fail when being run interactively. E.g.
// $ rm -f dump.txt
// $ go build -o foo.a -gcflags=-d=dumpinlfuncprops=dump.txt foo.go
// $ rm -f dump.txt foo.a
// $ go build -o foo.a -gcflags=-d=dumpinlfuncprops=dump.txt foo.go
// $ ls foo.a dump.txt > /dev/null
// ls : cannot access 'dump.txt': No such file or directory
// $
// For this reason, pick a unique filename for the dump, so as to
// defeat the caching.
function gather_props_dump_for_file(mutable t: &testing::T, testcase: string, td: string) -> (string, Error) {
    t.common.helper()
    let gopath = "testdata/props/" + testcase + ".go"
    let outpath = filepath::join(td, testcase + ".a")
    let salt = fmt::sprintf(".p%dt%d", os::getpid(), time::now().unix_nano())
    let dumpfile = filepath::join(td, testcase + salt + ".dump.txt")
    let run = [
        testenv::go_tool_path(t), "build", "-gcflags=-d=dumpinlfuncprops=" + dumpfile, "-o",
        outpath, gopath
    ]
    let (out, err) = testenv::command(t, run[0], run[1..]...).combined_output()
    if err != nil {
        t.common.logf("compile command: %+v", run)
    }
    if strings::trim_space(out as string) != "" {
        t.common.logf("%s", out)
    }
    return (dumpfile, err)
}

// gen_expected reads in a given Go testcase file, strips out all the
// unindented (column 0) commands, writes them out to a new file, and
// returns the path of that new file. By picking out just the comments
// from the Go file we wind up with something that resembles the
// output from a "-d=dumpinlfuncprops=..." compilation.
function gen_expected(td: string, testcase: string) -> (string, Error) {
    let epath = filepath::join(td, testcase + ".expected")
    let (mutable outf, mutable err) = os::open_file(epath, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, 0o644)
    if err != nil {
        return ("", err)
    }
    let gopath = "testdata/props/" + testcase + ".go"
    let mutable content: [byte] = nil
    (content, err) = os::read_file(gopath)
    if err != nil {
        return ("", err)
    }
    let lines = strings::split(content as string, "\n")
    for line in lines[3..] {
        if not strings::has_prefix(line, "// ") {
            continue
        }
        fmt::fprintf(outf, "%s\n", line)
    }
    {
        let err = outf.close()
        if err != nil {
            return ("", err)
        }
    }
    return (epath, nil)
}

struct UpexState {
    dentries: [FnInlHeur],
    newgolines: [string],
    atline: {uint: uint},
}

function mk_upex_state(dentries: [FnInlHeur]) -> &UpexState {
    let mutable atline = ({uint: uint})::new()
    for e in dentries {
        atline[e.line] = atline[e.line] + 1
    }
    return &UpexState { dentries: dentries, atline: atline }
}

// update_expected takes a given Go testcase file X.go and writes out a
// new/updated version of the file to X.go.new, where the column-0
// "expected" comments have been updated using fresh data from
// "dentries".
// Writing of expected results is complicated by closures and by
// generics, where you can have multiple functions that all share the
// same starting line. Currently we combine up all the dups and
// closures into the single pre-func comment.
function update_expected(mutable t: &testing::T, testcase: string, mutable dentries: [FnInlHeur], dcsites: [EncodedCallSiteTab]) {
    let nd = dentries.length()
    let mutable ues = mk_upex_state(dentries)
    let gopath = "testdata/props/" + testcase + ".go"
    let newgopath = "testdata/props/" + testcase + ".go.new"
    let (content, mutable err) = os::read_file(gopath)
    if err != nil {
        t.common.fatalf("opening %s: %v", gopath, err)
    }
    let mutable golines = strings::split(content as string, "\n")
    ues.newgolines = ues.newgolines.extend(golines[..<4])
    if not strings::has_prefix(golines[0], "// Copyright") {
        t.common.fatalf("missing copyright from existing testcase")
    }
    golines = golines[4..]
    let mutable clore = regexp::must_compile(".+\\.func\\d+[\\.\\d]*$")
    let emit_func = function(e: &FnInlHeur, dcsites: EncodedCallSiteTab, instance: uint, atl: uint) {
        let mutable sb = strings::Builder {}
        dump_fn_preamble(&sb, e, dcsites, instance, atl)
        ues.newgolines = ues.newgolines.extend(strings::split(strings::trim_space(sb.string()), "\n"))
    }
    let mutable sb = strings::Builder {}
    dump_file_preamble(&sb)
    ues.newgolines = ues.newgolines.extend(strings::split(strings::trim_space(sb.string()), "\n"))
    let process_clump = function(mutable idx: integer, emit: boolean) -> integer {
        let atl = ues.atline[dentries[idx].line]
        {
            let mutable k = 0 as uint
            while k < atl {
                if emit {
                    emit_func(&dentries[idx], dcsites[idx], k, atl)
                }
                idx += 1
                k += 1
            }
        }
        let mutable ncl = 0
        while idx < nd {
            let nfn = dentries[idx].fname
            if not clore.match_string(nfn) {
                break
            }
            ncl += 1
            if emit {
                emit_func(&dentries[idx], dcsites[idx], 0, 1)
            }
            idx += 1
        }
        return idx
    }
    let mutable didx = 0
    for line in golines {
        if strings::has_prefix(line, "func ") {
            let dentry = dentries[didx]
            let emit = interesting_to_compare(dentry.fname)
            didx = process_clump(didx, emit)
        }
        if strings::has_prefix(line, "//") {
            continue
        }
        ues.newgolines = ues.newgolines.appending(line)
    }
    if didx != nd {
        t.common.logf("didx=%d wanted %d", didx, nd)
    }
    let mutable of: &os::File = nil
    (of, err) = os::open_file(newgopath, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, 0o644)
    if err != nil {
        t.common.fatalf("opening %s: %v", newgopath, err)
    }
    fmt::fprintf(of, "%s", strings::join(ues.newgolines, "\n"))
    {
        let err = of.close()
        if err != nil {
            t.common.fatalf("closing %s: %v", newgopath, err)
        }
    }
    t.common.logf("update-expected: emitted updated file %s", newgopath)
    t.common.logf("please compare the two files, then overwrite %s with %s\n", gopath, newgopath)
}

// interesting_to_compare returns TRUE if we want to compare results
// for function 'fname'.
function interesting_to_compare(fname: string) -> boolean {
    if strings::has_prefix(fname, "init.") {
        return true
    }
    if strings::has_prefix(fname, "T_") {
        return true
    }
    let f = strings::split(fname, ".")
    if f.length() == 2 and strings::has_prefix(f[1], "T_") {
        return true
    }
    return false
}
