// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/test/roundtrip_test.go
module test

import fmt
import internal.coverage
import internal.coverage.decodemeta
import internal.coverage.encodemeta
import internal.coverage.slicewriter
import io
import os
import path.filepath
import testing

function cmp_func_desc(want: coverage::FuncDesc, got: coverage::FuncDesc) -> string {
    let swant = fmt::sprintf("%+v", want)
    let sgot = fmt::sprintf("%+v", got)
    if swant == sgot {
        return ""
    }
    return fmt::sprintf("wanted %q got %q", swant, sgot)
}

export function test_meta_data_empty_package(mutable t: &testing::T) {
    let p = "empty/package"
    let pn = "package"
    let mp = "m"
    let (mutable b, mutable err) = encodemeta::new_coverage_meta_data_builder(p, pn, mp)
    if err != nil {
        t.common.fatalf("making builder: %v", err)
    }
    let mutable drws = &slicewriter::WriteSeeker {}
    b.emit(drws)
    drws.seek(0, io::SEEK_START)
    let mutable dec: &decodemeta::CoverageMetaDataDecoder = nil
    (dec, err) = decodemeta::new_coverage_meta_data_decoder(drws.bytes_written(), false)
    if err != nil {
        t.common.fatalf("making decoder: %v", err)
    }
    let nf = dec.num_funcs()
    if nf != 0 {
        t.common.errorf("dec.NumFuncs(): got %d want %d", nf, 0)
    }
    let pp = dec.package_path()
    if pp != p {
        t.common.errorf("dec.PackagePath(): got %s want %s", pp, p)
    }
    let ppn = dec.package_name()
    if ppn != pn {
        t.common.errorf("dec.PackageName(): got %s want %s", ppn, pn)
    }
    let pmp = dec.module_path()
    if pmp != mp {
        t.common.errorf("dec.ModulePath(): got %s want %s", pmp, mp)
    }
}

export function test_meta_data_encoder_decoder(mutable t: &testing::T) {
    let pp = "foo/bar/pkg"
    let pn = "pkg"
    let mp = "barmod"
    let (mutable b, mutable err) = encodemeta::new_coverage_meta_data_builder(pp, pn, mp)
    if err != nil {
        t.common.fatalf("making builder: %v", err)
    }
    let f1 = coverage::FuncDesc { funcname: "func", srcfile: "foo.go", units: [coverage::CoverableUnit { st_line: 1, st_col: 2, en_line: 3, en_col: 4, nx_stmts: 5 }, coverage::CoverableUnit { st_line: 6, st_col: 7, en_line: 8, en_col: 9, nx_stmts: 10 }] }
    let mutable idx = b.add_func(f1)
    if idx != 0 {
        t.common.errorf("b.AddFunc(f1) got %d want %d", idx, 0)
    }
    let f2 = coverage::FuncDesc { funcname: "xfunc", srcfile: "bar.go", units: [coverage::CoverableUnit { st_line: 1, st_col: 2, en_line: 3, en_col: 4, nx_stmts: 5 }, coverage::CoverableUnit { st_line: 6, st_col: 7, en_line: 8, en_col: 9, nx_stmts: 10 }, coverage::CoverableUnit { st_line: 11, st_col: 12, en_line: 13, en_col: 14, nx_stmts: 15 }] }
    idx = b.add_func(f2)
    if idx != 1 {
        t.common.errorf("b.AddFunc(f2) got %d want %d", idx, 0)
    }
    let mutable drws = &slicewriter::WriteSeeker {}
    b.emit(drws)
    drws.seek(0, io::SEEK_START)
    let mutable dec: &decodemeta::CoverageMetaDataDecoder = nil
    (dec, err) = decodemeta::new_coverage_meta_data_decoder(drws.bytes_written(), false)
    if err != nil {
        t.common.fatalf("NewCoverageMetaDataDecoder error: %v", err)
    }
    let nf = dec.num_funcs()
    if nf != 2 {
        t.common.errorf("dec.NumFuncs(): got %d want %d", nf, 2)
    }
    let gotpp = dec.package_path()
    if gotpp != pp {
        t.common.errorf("packagepath: got %s want %s", gotpp, pp)
    }
    let gotpn = dec.package_name()
    if gotpn != pn {
        t.common.errorf("packagename: got %s want %s", gotpn, pn)
    }
    let cases: [coverage::FuncDesc] = [f1, f2]
    {
        let mutable i = 0 as uint32
        while i < cases.length() as uint32 {
            let mutable fn = coverage::FuncDesc {}
            {
                let err = dec.read_func(i, &fn)
                if err != nil {
                    t.common.fatalf("err reading function %d: %v", i, err)
                }
            }
            let res = cmp_func_desc(cases[i], fn)
            if res != "" {
                t.common.errorf("ReadFunc(%d): %s", i, res)
            }
            i += 1
        }
    }
}

function create_funcs(i: integer) -> [coverage::FuncDesc] {
    let mutable res = []
    let mutable lc = 1 as uint32
    {
        let mutable fi = 0
        while fi < i + 1 {
            let mutable units = []
            {
                let mutable ui = 0
                while ui < (fi + 1) * (i + 1) {
                    units = units.appending(coverage::CoverableUnit { st_line: lc, st_col: lc + 1, en_line: lc + 2, en_col: lc + 3, nx_stmts: lc + 4 })
                    lc += 5
                    ui += 1
                }
            }
            let f = coverage::FuncDesc { funcname: fmt::sprintf("func_%d_%d", i, fi), srcfile: fmt::sprintf("foo_%d.go", i), units: units }
            res = res.appending(f)
            fi += 1
        }
    }
    return res
}

function create_blob(mutable t: &testing::T, i: integer) -> [byte] {
    let nomodule = ""
    let (mutable b, err) = encodemeta::new_coverage_meta_data_builder("foo/pkg", "pkg", nomodule)
    if err != nil {
        t.common.fatalf("making builder: %v", err)
    }
    let funcs = create_funcs(i)
    for f in funcs {
        b.add_func(f)
    }
    let mutable drws = &slicewriter::WriteSeeker {}
    b.emit(drws)
    return drws.bytes_written()
}

function create_meta_data_blobs(t: &testing::T, nb: integer) -> [[byte]] {
    let mutable res = []
    {
        let mutable i = 0
        while i < nb {
            res = res.appending(create_blob(t, i))
            i += 1
        }
    }
    return res
}

export function test_meta_data_writer_reader(mutable t: &testing::T) {
    let d = t.common.temp_dir()
    let mfpath = filepath::join(d, "covmeta.hash.0")
    let (mutable of, mutable err) = os::open_file(mfpath, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, 0o666)
    if err != nil {
        t.common.fatalf("opening covmeta: %v", err)
    }
    let blobs = create_meta_data_blobs(t, 7)
    let gran = coverage::CTR_GRANULARITY_PER_BLOCK
    let mutable mfw = encodemeta::new_coverage_meta_file_writer(mfpath, of)
    let final_hash: [byte; 16] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]
    err = mfw.write(final_hash, blobs, coverage::CTR_MODE_ATOMIC, gran)
    if err != nil {
        t.common.fatalf("writing meta-file: %v", err)
    }
    {
        err = of.close()
        if err != nil {
            t.common.fatalf("closing meta-file: %v", err)
        }
    }
    {
        let mutable k = 0
        while k < 2 {
            let mutable file_view: [byte] = nil
            let (mutable inf, mutable err) = os::open(mfpath)
            if err != nil {
                t.common.fatalf("open() on meta-file: %v", err)
            }
            if k != 0 {
                let (fi, err) = os::stat(mfpath)
                if err != nil {
                    t.common.fatalf("stat() on meta-file: %v", err)
                }
                file_view = ([byte])::with_length(fi.size())
                {
                    let (_, err) = inf.read(file_view)
                    if err != nil {
                        t.common.fatalf("read() on meta-file: %v", err)
                    }
                }
                {
                    let (_, err) = inf.seek(0 as int64, io::SEEK_START)
                    if err != nil {
                        t.common.fatalf("seek() on meta-file: %v", err)
                    }
                }
            }
            let mutable mfr: &decodemeta::CoverageMetaFileReader = nil
            (mfr, err) = decodemeta::new_coverage_meta_file_reader(inf, file_view)
            if err != nil {
                t.common.fatalf("k=%d NewCoverageMetaFileReader failed with: %v", k, err)
            }
            let np = mfr.num_packages()
            if np != 7 {
                t.common.fatalf("k=%d wanted 7 packages got %d", k, np)
            }
            let md = mfr.counter_mode()
            let wmd = coverage::CTR_MODE_ATOMIC
            if md != wmd {
                t.common.fatalf("k=%d wanted mode %d got %d", k, wmd, md)
            }
            let gran = mfr.counter_granularity()
            let wgran = coverage::CTR_GRANULARITY_PER_BLOCK
            if gran != wgran {
                t.common.fatalf("k=%d wanted gran %d got %d", k, wgran, gran)
            }
            let mutable payload = []
            {
                let mutable pi = 0
                while pi < np as integer {
                    let mutable pd: &decodemeta::CoverageMetaDataDecoder = nil
                    let mutable err: Error = nil
                    (pd, payload, err) = mfr.get_package_decoder(pi as uint32, payload)
                    if err != nil {
                        t.common.fatalf("GetPackageDecoder(%d) failed with: %v", pi, err)
                    }
                    let efuncs = create_funcs(pi)
                    let nf = pd.num_funcs()
                    if efuncs.length() != nf as integer {
                        t.common.fatalf("decoding pk %d wanted %d funcs got %d", pi, efuncs.length(), nf)
                    }
                    let mutable f = coverage::FuncDesc {}
                    {
                        let mutable fi = 0
                        while fi < nf as integer {
                            {
                                let err = pd.read_func(fi as uint32, &f)
                                if err != nil {
                                    t.common.fatalf("ReadFunc(%d) pk %d got error %v", fi, pi, err)
                                }
                            }
                            let res = cmp_func_desc(efuncs[fi], f)
                            if res != "" {
                                t.common.errorf("ReadFunc(%d) pk %d: %s", fi, pi, res)
                            }
                            fi += 1
                        }
                    }
                    pi += 1
                }
            }
            inf.close()
            k += 1
        }
    }
}

export function test_meta_data_decode_lit_flag_issue57942(mutable t: &testing::T) {
    let pp = "foo/bar/pkg"
    let pn = "pkg"
    let mp = "barmod"
    let (mutable b, mutable err) = encodemeta::new_coverage_meta_data_builder(pp, pn, mp)
    if err != nil {
        t.common.fatalf("making builder: %v", err)
    }
    const NF = 6
    const NCU = 1
    let ln = 10 as uint32
    let mutable wantfds = []
    {
        let mutable fi = 0 as uint32
        while fi < NF {
            let fis = fmt::sprintf("%d", fi)
            let fd = coverage::FuncDesc {
                funcname: "func" + fis,
                srcfile: "foo" + fis + ".go",
                units: [coverage::CoverableUnit { st_line: ln + 1, st_col: 2, en_line: ln + 3, en_col: 4, nx_stmts: fi + 2 }],
                lit: fi % 2 == 0,
            }
            wantfds = wantfds.appending(fd)
            b.add_func(fd)
            fi += 1
        }
    }
    let mutable drws = &slicewriter::WriteSeeker {}
    b.emit(drws)
    drws.seek(0, io::SEEK_START)
    let mutable dec: &decodemeta::CoverageMetaDataDecoder = nil
    (dec, err) = decodemeta::new_coverage_meta_data_decoder(drws.bytes_written(), false)
    if err != nil {
        t.common.fatalf("making decoder: %v", err)
    }
    let nf = dec.num_funcs()
    if nf != NF {
        t.common.fatalf("decoder number of functions: got %d want %d", nf, NF)
    }
    let mutable fn = coverage::FuncDesc {}
    {
        let mutable i = 0 as uint32
        while i < NF as uint32 {
            {
                let err = dec.read_func(i, &fn)
                if err != nil {
                    t.common.fatalf("err reading function %d: %v", i, err)
                }
            }
            let res = cmp_func_desc(wantfds[i], fn)
            if res != "" {
                t.common.errorf("ReadFunc(%d): %s", i, res)
            }
            i += 1
        }
    }
}
