// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/cfile/testsupport.go
module cfile

import encoding.json
import fmt
import internal.coverage
import internal.coverage.calloc
import internal.coverage.cformat
import internal.coverage.cmerge
import internal.coverage.decodecounter
import internal.coverage.decodemeta
import internal.coverage.pods
import internal.coverage.rtcov
import internal.runtime.atomic
import io
import os
import path.filepath
import strings
import unsafe

// process_cover_test_dir is called from
// testmain code when "go test -cover" is in effect. It is not
// intended to be used other than internally by the Go command's
// generated code.
export function process_cover_test_dir(dir: string, cfile: string, cm: string, cpkg: string, w: io::Writer, selpkgs: [string]) -> Error {
    let cmode = coverage::parse_counter_mode(cm)
    if cmode == coverage::CTR_MODE_INVALID {
        return fmt::errorf("invalid counter mode %q", cm)
    }
    let ml = rtcov::meta.list
    if ml.length() == 0 {
    } else {
        {
            let err = emit_meta_data_to_directory(dir, ml)
            if err != nil {
                return err
            }
        }
        {
            let err = emit_counter_data_to_directory(dir)
            if err != nil {
                return err
            }
        }
    }
    let (podlist, err) = pods::collect_pods([dir], false)
    if err != nil {
        return fmt::errorf("reading from %s: %v", dir, err)
    }
    let mutable tf: &os::File = nil
    let mutable tf_closed: boolean = false
    if cfile != "" {
        let mutable err: Error = nil
        (tf, err) = os::create(cfile)
        if err != nil {
            return fmt::errorf("internal error: opening coverage data output file %q: %v", cfile, err)
        }
        defer function() {
            if not tf_closed {
                tf_closed = true
                tf.close()
            }
        }()
    }
    let mutable ts = &Tstate { cm: &cmerge::Merger {}, cf: cformat::new_formatter(cmode), cmode: cmode }
    let hashstring = fmt::sprintf("%x", final_hash)
    let importpaths = ({string: struct {}})::new()
    for p in podlist {
        if not strings::contains(p.meta_file, hashstring) {
            continue
        }
        {
            let err = ts.process_pod(p, importpaths)
            if err != nil {
                return err
            }
        }
    }
    let metafilespath = filepath::join(dir, coverage::META_FILES_FILE_NAME)
    {
        let (_, err) = os::stat(metafilespath)
        if err == nil {
            {
                let err = ts.read_aux_meta_files(metafilespath, importpaths)
                if err != nil {
                    return err
                }
            }
        }
    }
    {
        let err = ts.cf.emit_percent(w, selpkgs, cpkg, true, true)
        if err != nil {
            return err
        }
    }
    if tf != nil {
        {
            let err = ts.cf.emit_textual(selpkgs, tf)
            if err != nil {
                return err
            }
        }
        tf_closed = true
        {
            let err = tf.close()
            if err != nil {
                return fmt::errorf("closing %s: %v", cfile, err)
            }
        }
    }
    return nil
}

struct Tstate {
    export batch_counter_alloc: calloc::BatchCounterAlloc,
    cm: &cmerge::Merger,
    cf: &cformat::Formatter,
    cmode: coverage::CounterMode,
}

export function (self_recv: &Tstate).allocate_counters(n: integer) -> [uint32] {
    return self_recv.batch_counter_alloc.allocate_counters(n)
}

// Tstate.process_pod reads coverage counter data for a specific pod.
function (mutable ts: &Tstate).process_pod(p: pods::Pod, mutable importpaths: {string: struct {}}) -> Error {
    let (mutable f, mutable err) = os::open(p.meta_file)
    if err != nil {
        return fmt::errorf("unable to open meta-data file %s: %v", p.meta_file, err)
    }
    defer function() {
        f.close()
    }()
    let mutable mfr: &decodemeta::CoverageMetaFileReader = nil
    (mfr, err) = decodemeta::new_coverage_meta_file_reader(f, nil)
    if err != nil {
        return fmt::errorf("error reading meta-data file %s: %v", p.meta_file, err)
    }
    let newmode = mfr.counter_mode()
    if newmode != ts.cmode {
        return fmt::errorf("internal error: counter mode clash: %q from test harness, %q from data file %s", ts.cmode.string(), newmode.string(), p.meta_file)
    }
    let newgran = mfr.counter_granularity()
    {
        let err = ts.cm.set_mode_and_granularity(p.meta_file, cmode, newgran)
        if err != nil {
            return err
        }
    }
    let mutable pmm = ({Pkfunc: [uint32]})::new()
    let readcdf = function(cdf: string) -> Error {
        let (mutable cf, mutable err) = os::open(cdf)
        if err != nil {
            return fmt::errorf("opening counter data file %s: %s", cdf, err)
        }
        defer cf.close()
        let mutable cdr: &decodecounter::CounterDataReader = nil
        (cdr, err) = decodecounter::new_counter_data_reader(cdf, cf)
        if err != nil {
            return fmt::errorf("reading counter data file %s: %s", cdf, err)
        }
        let mutable data = decodecounter::FuncPayload {}
        loop {
            let (ok, err) = cdr.next_func(&data)
            if err != nil {
                return fmt::errorf("reading counter data file %s: %v", cdf, err)
            }
            if not ok {
                break
            }
            let key = Pkfunc { pk: data.pkg_idx, fcn: data.func_idx }
            {
                let (prev, found) = pmm[key]
                if found {
                    {
                        let (err, _) = ts.cm.merge_counters(data.counters, prev)
                        if err != nil {
                            return fmt::errorf("processing counter data file %s: %v", cdf, err)
                        }
                    }
                }
            }
            let c = ts.batch_counter_alloc.allocate_counters(data.counters.length())
            c.copy_from(data.counters)
            pmm[key] = c
        }
        return nil
    }
    for cdf in p.counter_data_files {
        {
            let err = readcdf(cdf)
            if err != nil {
                return err
            }
        }
    }
    let np = mfr.num_packages() as uint32
    let mutable payload: [byte] = []
    {
        let mutable pk_idx = 0 as uint32
        while pk_idx < np {
            let mutable pd: &decodemeta::CoverageMetaDataDecoder = nil
            (pd, payload, err) = mfr.get_package_decoder(pk_idx, payload)
            if err != nil {
                return fmt::errorf("reading pkg %d from meta-file %s: %s", pk_idx, p.meta_file, err)
            }
            ts.cf.set_package(pd.package_path())
            importpaths[pd.package_path()] = struct {}
            let mutable fd = coverage::FuncDesc {}
            let nf = pd.num_funcs()
            {
                let mutable fn_idx = 0 as uint32
                while fn_idx < nf {
                    {
                        let err = pd.read_func(fn_idx, &fd)
                        if err != nil {
                            return fmt::errorf("reading meta-data file %s: %v", p.meta_file, err)
                        }
                    }
                    let key = Pkfunc { pk: pk_idx, fcn: fn_idx }
                    let (counters, have_counters) = pmm[key]
                    {
                        let mutable i = 0
                        while i < fd.units.length() {
                            let u = fd.units[i]
                            if u.parent != 0 {
                                i += 1
                                continue
                            }
                            let mutable count = 0 as uint32
                            if have_counters {
                                count = counters[i]
                            }
                            ts.cf.add_unit(fd.srcfile, fd.funcname, fd.lit, u, count)
                            i += 1
                        }
                    }
                    fn_idx += 1
                }
            }
            pk_idx += 1
        }
    }
    return nil
}

struct Pkfunc {
    pk: uint32,
    fcn: uint32,
}

function (mutable ts: &Tstate).read_aux_meta_files(metafiles: string, importpaths: {string: struct {}}) -> Error {
    let mutable mfc = coverage::MetaFileCollection {}
    let (data, err) = os::read_file(metafiles)
    if err != nil {
        return fmt::errorf("error reading auxmetafiles file %q: %v", metafiles, err)
    }
    {
        let err = json::unmarshal(data, &mfc)
        if err != nil {
            return fmt::errorf("error reading auxmetafiles file %q: %v", metafiles, err)
        }
    }
    for i in 0..<mfc.import_paths.length() {
        let p = mfc.import_paths[i]
        {
            let (_, ok) = importpaths[p]
            if ok {
                continue
            }
        }
        let mutable pod = pods::Pod {}
        pod.meta_file = mfc.meta_file_fragments[i]
        {
            let err = ts.process_pod(pod, importpaths)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

// snapshot returns a snapshot of coverage percentage at a moment of
// time within a running test, so as to support the testing.Coverage()
// function. This version doesn't examine coverage meta-data, so the
// result it returns will be less accurate (more "slop") due to the
// fact that we don't look at the meta data to see how many statements
// are associated with each counter.
export function snapshot() -> float {
    let cl = get_cov_counter_list()
    if cl.length() == 0 {
        return 0.0
    }
    let mutable tot = 0 as uint64
    let mutable tot_exec = 0 as uint64
    for c in cl {
        let mutable sd = unsafe::slice(c.counters as unsafe::Pointer as &atomic::Uint32, c.len)
        tot += sd.length() as uint64
        {
            let mutable i = 0
            while i < sd.length() {
                if sd[i].load() == 0 {
                    i += 1
                    continue
                }
                let n_ctrs = sd[i + coverage::NUM_CTRS_OFFSET].load()
                let cst = i + coverage::FIRST_CTR_OFFSET
                if cst + (n_ctrs as integer) > sd.length() {
                    break
                }
                let mutable counters = sd[cst..<cst + (n_ctrs as integer)]
                for i in 0..<counters.length() {
                    if counters[i].load() != 0 {
                        tot_exec += 1
                    }
                }
                i += coverage::FIRST_CTR_OFFSET + (n_ctrs as integer) - 1
                i += 1
            }
        }
    }
    if tot == 0 {
        return 0.0
    }
    return (tot_exec as float) / (tot as float)
}
