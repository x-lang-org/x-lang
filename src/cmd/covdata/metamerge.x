// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/covdata/metamerge.go
module main

import fmt
import hash.fnv
import internal.coverage
import internal.coverage.calloc
import internal.coverage.cmerge
import internal.coverage.decodecounter
import internal.coverage.decodemeta
import internal.coverage.encodecounter
import internal.coverage.encodemeta
import internal.coverage.slicewriter
import io
import os
import path.filepath
import sort
import time
import unsafe

// MetaMerge provides state and methods to help manage the process
// of selecting or merging meta data files. There are three cases
// of interest here: the "-pcombine" flag provided by merge, the
// "-pkg" option provided by all merge/subtract/intersect, and
// a regular vanilla merge with no package selection
// In the -pcombine case, we're essentially glomming together all the
// meta-data for all packages and all functions, meaning that
// everything we see in a given package needs to be added into the
// meta-data file builder; we emit a single meta-data file at the end
// of the run.
// In the -pkg case, we will typically emit a single meta-data file
// per input pod, where that new meta-data file contains entries for
// just the selected packages.
// In the third case (vanilla merge with no combining or package
// selection) we can carry over meta-data files without touching them
// at all (only counter data files will be merged).
struct MetaMerge {
    export batch_counter_alloc: calloc::BatchCounterAlloc,
    export merger: cmerge::Merger,
    pkm: {string: &Pkstate},
    pkgs: [&Pkstate],
    p: &Pkstate,
    pod: &Podstate,
    astate: &Argstate,
}

export function (self_recv: &MetaMerge).allocate_counters(n: integer) -> [uint32] {
    return self_recv.batch_counter_alloc.allocate_counters(n)
}

export function (self_recv: &MetaMerge).granularity() -> coverage::CounterGranularity {
    return self_recv.merger.granularity()
}

export function (self_recv: &MetaMerge).merge_counters(dst: [uint32], src: [uint32]) -> (Error, boolean) {
    return self_recv.merger.merge_counters(dst, src)
}

export function (self_recv: &MetaMerge).mode() -> coverage::CounterMode {
    return self_recv.merger.mode()
}

export function (self_recv: &MetaMerge).reset_mode_and_granularity() {
    self_recv.merger.reset_mode_and_granularity()
}

export function (self_recv: &MetaMerge).saturating_add(dst: uint32, src: uint32) -> uint32 {
    return self_recv.merger.saturating_add(dst, src)
}

export function (self_recv: &MetaMerge).set_mode_and_granularity(mdf: string, cmode: coverage::CounterMode, cgran: coverage::CounterGranularity) -> Error {
    return self_recv.merger.set_mode_and_granularity(mdf, cmode, cgran)
}

export function (self_recv: &MetaMerge).set_mode_merge_policy(policy: cmerge::ModeMergePolicy) {
    self_recv.merger.set_mode_merge_policy(policy)
}

// Pkstate
struct Pkstate {
    pkg_idx: uint32,
    ctab: {uint32: decodecounter::FuncPayload},
    mdblob: [byte],
    pcombinestate: &Pcombinestate,
}

struct Podstate {
    pmm: {Pkfunc: decodecounter::FuncPayload},
    mdf: string,
    mfr: &decodemeta::CoverageMetaFileReader,
    file_hash: [byte; 16],
}

struct Pkfunc {
    pk: uint32,
    fcn: uint32,
}

// Pcombinestate
struct Pcombinestate {
    cmdb: &encodemeta::CoverageMetaDataBuilder,
    ftab: {[byte; 16]: uint32},
}

function new_meta_merge() -> &MetaMerge {
    return &MetaMerge { pkm: ({string: &Pkstate})::new(), astate: &Argstate {} }
}

function (mutable mm: &MetaMerge).visit_meta_data_file(mdf: string, mutable mfr: &decodemeta::CoverageMetaFileReader) {
    dbgtrace(2, "visitMetaDataFile(mdf=%s)", mdf)
    mm.pod.mdf = mdf
    mm.pod.mfr = mfr
    mm.pod.file_hash = mfr.file_hash()
    let newgran = mfr.counter_granularity()
    let newmode = mfr.counter_mode()
    {
        let err = mm.merger.set_mode_and_granularity(mdf, newmode, newgran)
        if err != nil {
            fatal("%v", err)
        }
    }
}

function (mutable mm: &MetaMerge).begin_counter_data_file(mutable cdr: &decodecounter::CounterDataReader) {
    let state = Argvalues { osargs: cdr.os_args(), goos: cdr.goos(), goarch: cdr.goarch() }
    mm.astate.merge(state)
}

function copy_meta_data_file(inpath: string, outpath: string) {
    let (mutable inf, mutable err) = os::open(inpath)
    if err != nil {
        fatal("opening input meta-data file %s: %v", inpath, err)
    }
    defer inf.close()
    let mutable fi: os::FileInfo = nil
    (fi, err) = inf.stat()
    if err != nil {
        fatal("accessing input meta-data file %s: %v", inpath, err)
    }
    let mutable outf: &os::File = nil
    (outf, err) = os::open_file(outpath, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, fi.mode())
    if err != nil {
        fatal("opening output meta-data file %s: %v", outpath, err)
    }
    (_, err) = io::copy(outf, inf)
    outf.close()
    if err != nil {
        fatal("writing output meta-data file %s: %v", outpath, err)
    }
}

function (mutable mm: &MetaMerge).begin_pod() {
    mm.pod = &Podstate { pmm: ({Pkfunc: decodecounter::FuncPayload})::new() }
}

// metaEndPod handles actions needed when we're done visiting all of
// the things in a pod -- counter files and meta-data file. There are
// three cases of interest here:
// Case 1: in an unconditional merge (we're not selecting a specific set of
// packages using "-pkg", and the "-pcombine" option is not in use),
// we can simply copy over the meta-data file from input to output.
// Case 2: if this is a select merge (-pkg is in effect), then at
// this point we write out a new smaller meta-data file that includes
// only the packages of interest. At this point we also emit a merged
// counter data file as well.
// Case 3: if "-pcombine" is in effect, we don't write anything at
// this point (all writes will happen at the end of the run).
function (mutable mm: &MetaMerge).end_pod(pcombine: boolean) {
    if pcombine {
        mm.pod = nil
        return
    }
    let mutable final_hash = mm.pod.file_hash
    if matchpkg != nil {
        final_hash = mm.emit_meta(*outdirflag, pcombine)
    } else {
        let inpath = mm.pod.mdf
        let mdfbase = filepath::base(mm.pod.mdf)
        let outpath = filepath::join(*outdirflag, mdfbase)
        copy_meta_data_file(inpath, outpath)
    }
    mm.emit_counters(*outdirflag, final_hash)
    mm.pkm = ({string: &Pkstate})::new()
    mm.pkgs = nil
    mm.pod = nil
    mm.merger.reset_mode_and_granularity()
}

// MetaMerge.emit_meta encodes and writes out a new coverage meta-data file as
// part of a merge operation, specifically a merge with the
// "-pcombine" flag.
function (mutable mm: &MetaMerge).emit_meta(outdir: string, pcombine: boolean) -> [byte; 16] {
    let fh = fnv::new128a()
    let fh_sum = fnv::new128a()
    let mutable blobs: [[byte]] = []
    let mutable tlen = unsafe::sizeof(coverage::MetaFileHeader {}) as uint64
    for p in mm.pkgs {
        let mutable blob: [byte] = nil
        if pcombine {
            let mutable mdw = &slicewriter::WriteSeeker {}
            p.pcombinestate.cmdb.emit(mdw)
            blob = mdw.bytes_written()
        } else {
            blob = p.mdblob
        }
        fh_sum.reset()
        fh_sum.write(blob)
        let ph = fh_sum.sum(nil)
        blobs = blobs.appending(blob)
        {
            let (_, err) = fh.write(ph[..])
            if err != nil {
                panic(fmt::sprintf("internal error: md5 sum failed: %v", err))
            }
        }
        tlen += blob.length() as uint64
    }
    let final_hash: [byte; 16] = ([byte; 16])::zero()
    let fhh = fh.sum(nil)
    final_hash[..].copy_from(fhh)
    let fn = fmt::sprintf("%s.%x", coverage::META_FILE_PREF, final_hash)
    let fpath = filepath::join(outdir, fn)
    let (mutable mf, mutable err) = os::open_file(fpath, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, 0o666)
    if err != nil {
        fatal("unable to open output meta-data file %s: %v", fpath, err)
    }
    defer function() {
        {
            let err = mf.close()
            if err != nil {
                fatal("error closing output meta-data file %s: %v", fpath, err)
            }
        }
    }()
    let mutable mfw = encodemeta::new_coverage_meta_file_writer(fpath, mf)
    err = mfw.write(final_hash, blobs, mm.merger.mode(), mm.merger.granularity())
    if err != nil {
        fatal("error writing %s: %v\n", fpath, err)
    }
    return final_hash
}

function (mutable mm: &MetaMerge).emit_counters(outdir: string, meta_hash: [byte; 16]) {
    let dummy_pid: integer = 0
    let fn = fmt::sprintf(coverage::COUNTER_FILE_TEMPL, coverage::COUNTER_FILE_PREF, meta_hash, dummy_pid, time::now().unix_nano())
    let fpath = filepath::join(outdir, fn)
    let (mutable cf, err) = os::open_file(fpath, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, 0o666)
    if err != nil {
        fatal("opening counter data file %s: %v", fpath, err)
    }
    defer function() {
        {
            let err = cf.close()
            if err != nil {
                fatal("error closing output meta-data file %s: %v", fpath, err)
            }
        }
    }()
    let args = mm.astate.args_summary()
    let mutable cfw = encodecounter::new_coverage_data_writer(cf, coverage::CTR_U_LEB128)
    {
        let err = cfw.write(meta_hash, args, mm)
        if err != nil {
            fatal("counter file write failed: %v", err)
        }
    }
    mm.astate = &Argstate {}
}

// MetaMerge.visit_funcs is used while writing the counter data files; it
// implements the 'VisitFuncs' method required by the interface
// internal/coverage/encodecounter/CounterVisitor.
export function (mm: &MetaMerge).visit_funcs(f: encodecounter::CounterVisitorFn) -> Error {
    if *verbflag >= 4 {
        fmt::printf("counterVisitor invoked\n")
    }
    for (pidx, p) in mm.pkgs {
        let mutable fids = ([integer])::with_capacity(p.ctab.length())
        for fid in p.ctab.keys() {
            fids = fids.appending(fid as integer)
        }
        sort::ints(fids)
        if *verbflag >= 4 {
            fmt::printf("fids for pk=%d: %+v\n", pidx, fids)
        }
        for fid in fids {
            let fp = p.ctab[fid as uint32]
            if *verbflag >= 4 {
                fmt::printf("counter write for pk=%d fid=%d len(ctrs)=%d\n", pidx, fid, fp.counters.length())
            }
            {
                let err = f(pidx as uint32, fid as uint32, fp.counters)
                if err != nil {
                    return err
                }
            }
        }
    }
    return nil
}

function (mutable mm: &MetaMerge).visit_package(mutable pd: &decodemeta::CoverageMetaDataDecoder, pkg_idx: uint32, pcombine: boolean) {
    let (mutable p, ok) = mm.pkm[pd.package_path()]
    if not ok {
        p = &Pkstate { pkg_idx: mm.pkgs.length() as uint32 }
        mm.pkgs = mm.pkgs.appending(p)
        mm.pkm[pd.package_path()] = p
        if pcombine {
            p.pcombinestate = &Pcombinestate {}
            let (cmdb, err) = encodemeta::new_coverage_meta_data_builder(pd.package_path(), pd.package_name(), pd.module_path())
            if err != nil {
                fatal("fatal error creating meta-data builder: %v", err)
            }
            dbgtrace(2, "install new pkm entry for package %s pk=%d", pd.package_path(), pkg_idx)
            p.pcombinestate.cmdb = cmdb
            p.pcombinestate.ftab = ({[byte; 16]: uint32})::new()
        } else {
            let mutable err: Error = nil
            (p.mdblob, err) = mm.pod.mfr.get_package_payload(pkg_idx, nil)
            if err != nil {
                fatal("error extracting package %d payload from %s: %v", pkg_idx, mm.pod.mdf, err)
            }
        }
        p.ctab = ({uint32: decodecounter::FuncPayload})::new()
    }
    mm.p = p
}

function (mutable mm: &MetaMerge).visit_func_counter_data(data: decodecounter::FuncPayload) {
    let key = Pkfunc { pk: data.pkg_idx, fcn: data.func_idx }
    let mutable val = mm.pod.pmm[key]
    if *verbflag > 4 {
        fmt::printf("visit pk=%d fid=%d len(counters)=%d\n", data.pkg_idx, data.func_idx, data.counters.length())
    }
    if val.counters.length() < data.counters.length() {
        let t = val.counters
        val.counters = mm.batch_counter_alloc.allocate_counters(data.counters.length())
        val.counters.copy_from(t)
    }
    let (err, overflow) = mm.merger.merge_counters(val.counters, data.counters)
    if err != nil {
        fatal("%v", err)
    }
    if overflow {
        warn("uint32 overflow during counter merge")
    }
    mm.pod.pmm[key] = val
}

function (mutable mm: &MetaMerge).visit_func(pkg_idx: uint32, mutable fn_idx: uint32, fd: &coverage::FuncDesc, verb: string, pcombine: boolean) {
    if *verbflag >= 3 {
        fmt::printf("visit pk=%d fid=%d func %s\n", pkg_idx, fn_idx, fd.funcname)
    }
    let mutable counters: [uint32] = nil
    let key = Pkfunc { pk: pkg_idx, fcn: fn_idx }
    let (v, have_counters) = mm.pod.pmm[key]
    if have_counters {
        counters = v.counters
    }
    if pcombine {
        let fnhash = encodemeta::hash_func_desc(fd)
        let (mutable gfidx, ok) = mm.p.pcombinestate.ftab[fnhash]
        if not ok {
            gfidx = mm.p.pcombinestate.cmdb.add_func(*fd) as uint32
            mm.p.pcombinestate.ftab[fnhash] = gfidx
            if *verbflag >= 3 {
                fmt::printf("new meta entry for fn %s fid=%d\n", fd.funcname, gfidx)
            }
        }
        fn_idx = gfidx
    }
    if not have_counters {
        return
    }
    let (gfp, ok) = mm.p.ctab[fn_idx]
    if ok {
        if verb == "subtract" or verb == "intersect" {
            panic("should never see this for intersect/subtract")
        }
        if *verbflag >= 3 {
            fmt::printf("counter merge for %s fidx=%d\n", fd.funcname, fn_idx)
        }
        let (err, overflow) = mm.merger.merge_counters(gfp.counters, counters)
        if err != nil {
            fatal("%v", err)
        }
        if overflow {
            warn("uint32 overflow during counter merge")
        }
        mm.p.ctab[fn_idx] = gfp
    } else {
        if *verbflag >= 3 {
            fmt::printf("null merge for %s fidx %d\n", fd.funcname, fn_idx)
        }
        let mutable gfp = v
        gfp.pkg_idx = mm.p.pkg_idx
        gfp.func_idx = fn_idx
        mm.p.ctab[fn_idx] = gfp
    }
}
