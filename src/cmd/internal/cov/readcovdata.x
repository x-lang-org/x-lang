// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/cov/readcovdata.go
module cov

import cmd.internal.bio
import fmt
import internal.coverage
import internal.coverage.decodecounter
import internal.coverage.decodemeta
import internal.coverage.pods
import io
import os

// CovDataReader is a general-purpose helper/visitor object for
// reading coverage data files in a structured way. Clients create a
// CovDataReader to process a given collection of coverage data file
// directories, then pass in a visitor object with methods that get
// invoked at various important points. CovDataReader is intended
// to facilitate common coverage data file operations such as
// merging or intersecting data files, analyzing data files, or
// dumping data files.
export struct CovDataReader {
    vis: CovDataVisitor,
    indirs: [string],
    matchpkg: (string) -> boolean,
    flags: CovDataReaderFlags,
    err: Error,
    verbosity_level: integer,
}

// make_cov_data_reader creates a CovDataReader object to process the
// given set of input directories. Here 'vis' is a visitor object
// providing methods to be invoked as we walk through the data,
// 'indirs' is the set of coverage data directories to examine,
// 'verbosityLevel' controls the level of debugging trace messages
// (zero for off, higher for more output), 'flags' stores flags that
// indicate what to do if errors are detected, and 'matchpkg' is a
// caller-provided function that can be used to select specific
// packages by name (if nil, then all packages are included).
export function make_cov_data_reader(vis: CovDataVisitor, indirs: [string], verbosity_level: integer, flags: CovDataReaderFlags, matchpkg: (string) -> boolean) -> &CovDataReader {
    return &CovDataReader { vis: vis, indirs: indirs, matchpkg: matchpkg, verbosity_level: verbosity_level, flags: flags }
}

export interface CovDataVisitor {
    function begin_pod(p: pods::Pod)
    function end_pod(p: pods::Pod)
    function visit_meta_data_file(mdf: string, mfr: &decodemeta::CoverageMetaFileReader)
    function begin_counter_data_file(cdf: string, cdr: &decodecounter::CounterDataReader, dir_idx: integer)
    function end_counter_data_file(cdf: string, cdr: &decodecounter::CounterDataReader, dir_idx: integer)
    function visit_func_counter_data(payload: decodecounter::FuncPayload)
    function end_counters()
    function begin_package(pd: &decodemeta::CoverageMetaDataDecoder, pkg_idx: uint32)
    function end_package(pd: &decodemeta::CoverageMetaDataDecoder, pkg_idx: uint32)
    function visit_func(pkg_idx: uint32, fn_idx: uint32, fd: &coverage::FuncDesc)
    function finish()
}

export type CovDataReaderFlags = uint32

export const COV_DATA_READER_NO_FLAGS: CovDataReaderFlags = 0

export const PANIC_ON_ERROR = 2

export const PANIC_ON_WARNING = 4

export function (mutable r: &CovDataReader).visit() -> Error {
    let (podlist, err) = pods::collect_pods(r.indirs, false)
    if err != nil {
        return fmt::errorf("reading inputs: %v", err)
    }
    if podlist.length() == 0 {
        r.warn("no applicable files found in input directories")
    }
    for p in podlist {
        {
            let err = r.visit_pod(p)
            if err != nil {
                return err
            }
        }
    }
    r.vis.finish()
    return nil
}

function (r: &CovDataReader).verb(vlevel: integer, s: string, a: [any]...) {
    if r.verbosity_level >= vlevel {
        fmt::fprintf(os::stderr, s, a...)
        fmt::fprintf(os::stderr, "\n")
    }
}

function (r: &CovDataReader).warn(s: string, a: [any]...) {
    fmt::fprintf(os::stderr, "warning: ")
    fmt::fprintf(os::stderr, s, a...)
    fmt::fprintf(os::stderr, "\n")
    if r.flags & PANIC_ON_WARNING != 0 {
        panic("unexpected warning")
    }
}

function (mutable r: &CovDataReader).fatal(s: string, a: [any]...) -> Error {
    if r.err != nil {
        return nil
    }
    let errstr = "error: " + fmt::sprintf(s, a...) + "\n"
    if r.flags & PANIC_ON_ERROR != 0 {
        fmt::fprintf(os::stderr, "%s", errstr)
        panic("fatal error")
    }
    r.err = fmt::errorf("%s", errstr)
    return r.err
}

// CovDataReader.visit_pod examines a coverage data 'pod', that is, a meta-data file and
// zero or more counter data files that refer to that meta-data file.
function (mutable r: &CovDataReader).visit_pod(p: pods::Pod) -> Error {
    r.verb(1, "visiting pod: metafile %s with %d counter files", p.meta_file, p.counter_data_files.length())
    r.vis.begin_pod(p)
    let (mutable f, mutable err) = os::open(p.meta_file)
    if err != nil {
        return r.fatal("unable to open meta-file %s", p.meta_file)
    }
    defer f.close()
    let mutable br = bio::new_reader(f)
    let mutable fi: os::FileInfo = nil
    (fi, err) = f.stat()
    if err != nil {
        return r.fatal("unable to stat metafile %s: %v", p.meta_file, err)
    }
    let file_view = br.slice_ro(fi.size() as uint64)
    br.must_seek(0, io::SEEK_START)
    r.verb(1, "fileView for pod is length %d", file_view.length())
    let mutable mfr: &decodemeta::CoverageMetaFileReader = nil
    (mfr, err) = decodemeta::new_coverage_meta_file_reader(f, file_view)
    if err != nil {
        return r.fatal("decoding meta-file %s: %s", p.meta_file, err)
    }
    r.vis.visit_meta_data_file(p.meta_file, mfr)
    let process_counter_data_file = function(cdf: string, k: integer) -> Error {
        let (mutable cf, mutable err) = os::open(cdf)
        if err != nil {
            return r.fatal("opening counter data file %s: %s", cdf, err)
        }
        defer cf.close()
        let mutable mr: &MReader = nil
        (mr, err) = new_mreader(cf)
        if err != nil {
            return r.fatal("creating reader for counter data file %s: %s", cdf, err)
        }
        let mutable cdr: &decodecounter::CounterDataReader = nil
        (cdr, err) = decodecounter::new_counter_data_reader(cdf, mr)
        if err != nil {
            return r.fatal("reading counter data file %s: %s", cdf, err)
        }
        r.vis.begin_counter_data_file(cdf, cdr, p.origins[k])
        let mutable data = decodecounter::FuncPayload {}
        loop {
            let (ok, err) = cdr.next_func(&data)
            if err != nil {
                return r.fatal("reading counter data file %s: %v", cdf, err)
            }
            if not ok {
                break
            }
            r.vis.visit_func_counter_data(data)
        }
        r.vis.end_counter_data_file(cdf, cdr, p.origins[k])
        return nil
    }
    for (k, cdf) in p.counter_data_files {
        {
            let err = process_counter_data_file(cdf, k)
            if err != nil {
                return err
            }
        }
    }
    r.vis.end_counters()
    let np = mfr.num_packages() as uint32
    let mutable payload: [byte] = []
    {
        let mutable pk_idx = 0 as uint32
        while pk_idx < np {
            let mutable pd: &decodemeta::CoverageMetaDataDecoder = nil
            (pd, payload, err) = mfr.get_package_decoder(pk_idx, payload)
            if err != nil {
                return r.fatal("reading pkg %d from meta-file %s: %s", pk_idx, p.meta_file, err)
            }
            r.process_package(p.meta_file, pd, pk_idx)
            pk_idx += 1
        }
    }
    r.vis.end_pod(p)
    return nil
}

function (mutable r: &CovDataReader).process_package(mfname: string, mutable pd: &decodemeta::CoverageMetaDataDecoder, pkg_idx: uint32) -> Error {
    if r.matchpkg != nil {
        if not r.matchpkg(pd.package_path()) {
            return nil
        }
    }
    r.vis.begin_package(pd, pkg_idx)
    let nf = pd.num_funcs()
    let mutable fd = coverage::FuncDesc {}
    {
        let mutable fidx = 0 as uint32
        while fidx < nf {
            {
                let err = pd.read_func(fidx, &fd)
                if err != nil {
                    return r.fatal("reading meta-data file %s: %v", mfname, err)
                }
            }
            r.vis.visit_func(pkg_idx, fidx, &fd)
            fidx += 1
        }
    }
    r.vis.end_package(pd, pkg_idx)
    return nil
}
