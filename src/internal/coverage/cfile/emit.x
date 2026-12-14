// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package cfile implements management of coverage files.
// It provides functionality exported in runtime/coverage as well as
// additional functionality used directly by package testing
// through testing/internal/testdeps.

// Translated from go1.27.5 src/internal/coverage/cfile/emit.go
module cfile

import fmt
import hash.fnv
import internal.coverage
import internal.coverage.encodecounter
import internal.coverage.encodemeta
import internal.coverage.rtcov
import io
import os
import path.filepath
import runtime
import strconv
import sync.atomic
import time
import unsafe

// get_cov_counter_list returns a list of counter-data blobs registered
// for the currently executing instrumented program. It is defined in the
// runtime.
//go:linkname get_cov_counter_list internal/coverage/cfile.getCovCounterList
extern function get_cov_counter_list() -> [rtcov::CovCounterBlob]

// EmitState holds useful state information during the emit process.
// When an instrumented program finishes execution and starts the
// process of writing out coverage data, it's possible that an
// existing meta-data file already exists in the output directory. In
// this case openOutputFiles() below will leave the 'mf' field below
// as nil. If a new meta-data file is needed, field 'mfname' will be
// the final desired path of the meta file, 'mftmp' will be a
// temporary file, and 'mf' will be an open os.File pointer for
// 'mftmp'. The meta-data file payload will be written to 'mf', the
// temp file will be then closed and renamed (from 'mftmp' to
// 'mfname'), so as to insure that the meta-data file is created
// atomically; we want this so that things work smoothly in cases
// where there are several instances of a given instrumented program
// all terminating at the same time and trying to create meta-data
// files simultaneously.
// For counter data files there is less chance of a collision, hence
// the openOutputFiles() stores the counter data file in 'cfname' and
// then places the *io.File into 'cf'.
struct EmitState {
    mfname: string,
    mftmp: string,
    mf: &os::File,
    cfname: string,
    cftmp: string,
    cf: &os::File,
    outdir: string,
    metalist: [rtcov::CovMetaBlob],
    counterlist: [rtcov::CovCounterBlob],
    pkgmap: {integer: integer},
    debug: boolean,
}

//go:linkname final_hash internal/coverage/cfile.finalHash
// final_hash is computed at init time from the list of meta-data
// symbols registered during init. It is used both for writing the
// meta-data file and counter-data files.
let mutable final_hash: [byte; 16]

//go:linkname final_hash_computed internal/coverage/cfile.finalHashComputed
// Set to true when we've computed finalHash + finalMetaLen.
let mutable final_hash_computed: boolean

//go:linkname final_meta_len internal/coverage/cfile.finalMetaLen
// Total meta-data length.
let mutable final_meta_len: uint64

//go:linkname meta_data_emit_attempted internal/coverage/cfile.metaDataEmitAttempted
// Records whether we've already attempted to write meta-data.
let mutable meta_data_emit_attempted: boolean

// Counter mode for this instrumented program run.
let mutable cmode: coverage::CounterMode

// Counter granularity for this instrumented program run.
let mutable cgran: coverage::CounterGranularity

//go:linkname go_cover_dir internal/coverage/cfile.goCoverDir
// Cached value of GOCOVERDIR environment variable.
let mutable go_cover_dir: string

//go:linkname captured_os_args internal/coverage/cfile.capturedOsArgs
// Copy of os.Args made at init time, converted into map format.
let mutable captured_os_args: {string: string}

//go:linkname cov_profile_already_emitted internal/coverage/cfile.covProfileAlreadyEmitted
// Flag used in tests to signal that coverage data already written.
let mutable cov_profile_already_emitted: boolean

// FileType is used to select between counter-data files and
// meta-data files.
type FileType = integer

const NO_FILE = 1

const META_DATA_FILE = 2

const COUNTER_DATA_FILE = 4

//go:linkname emit_meta_data internal/coverage/cfile.emitMetaData
// emit_meta_data emits the meta-data output file for this coverage run.
// This entry point is intended to be invoked by the compiler from
// an instrumented program's main package init func.
function emit_meta_data() {
    if cov_profile_already_emitted {
        return
    }
    let (ml, err) = prepare_for_meta_emit()
    if err != nil {
        fmt::fprintf(os::stderr, "error: coverage meta-data prep failed: %v\n", err)
        if os::getenv("GOCOVERDEBUG") != "" {
            panic("meta-data write failure")
        }
    }
    if ml.length() == 0 {
        fmt::fprintf(os::stderr, "program not built with -cover\n")
        return
    }
    go_cover_dir = os::getenv("GOCOVERDIR")
    if go_cover_dir == "" {
        fmt::fprintf(os::stderr, "warning: GOCOVERDIR not set, no coverage data emitted\n")
        return
    }
    {
        let err = emit_meta_data_to_directory(go_cover_dir, ml)
        if err != nil {
            fmt::fprintf(os::stderr, "error: coverage meta-data emit failed: %v\n", err)
            if os::getenv("GOCOVERDEBUG") != "" {
                panic("meta-data write failure")
            }
        }
    }
}

//go:linkname mode_clash internal/coverage/cfile.modeClash
function mode_clash(m: coverage::CounterMode) -> boolean {
    if m == coverage::CTR_MODE_REG_ONLY or m == coverage::CTR_MODE_TEST_MAIN {
        return false
    }
    if cmode == coverage::CTR_MODE_INVALID {
        cmode = m
        return false
    }
    return cmode != m
}

//go:linkname gran_clash internal/coverage/cfile.granClash
function gran_clash(g: coverage::CounterGranularity) -> boolean {
    if cgran == coverage::CTR_GRANULARITY_INVALID {
        cgran = g
        return false
    }
    return cgran != g
}

//go:linkname prepare_for_meta_emit internal/coverage/cfile.prepareForMetaEmit
// prepare_for_meta_emit performs preparatory steps needed prior to
// emitting a meta-data file, notably computing a final hash of
// all meta-data blobs and capturing os args.
function prepare_for_meta_emit() -> ([rtcov::CovMetaBlob], Error) {
    let ml = rtcov::meta.list
    if ml.length() == 0 {
        return (nil, nil)
    }
    let s = &EmitState { metalist: ml, debug: os::getenv("GOCOVERDEBUG") != "" }
    captured_os_args = capture_os_args()
    if s.debug {
        fmt::fprintf(os::stderr, "=+= GOCOVERDIR is %s\n", os::getenv("GOCOVERDIR"))
        fmt::fprintf(os::stderr, "=+= contents of covmetalist:\n")
        for (k, b) in ml {
            fmt::fprintf(os::stderr, "=+= slot: %d path: %s ", k, b.pkg_path)
            if b.pkg_id != -1 {
                fmt::fprintf(os::stderr, " hcid: %d", b.pkg_id)
            }
            fmt::fprintf(os::stderr, "\n")
        }
        let pm = rtcov::meta.pkg_map
        fmt::fprintf(os::stderr, "=+= remap table:\n")
        for (from, to) in pm {
            fmt::fprintf(os::stderr, "=+= from %d to %d\n", from as uint32, to as uint32)
        }
    }
    let h = fnv::new128a()
    let mutable tlen = unsafe::sizeof(coverage::MetaFileHeader {}) as uint64
    for entry in ml {
        {
            let (_, err) = h.write(entry.hash[..])
            if err != nil {
                return (nil, err)
            }
        }
        tlen += entry.len as uint64
        let ecm = entry.counter_mode as coverage::CounterMode
        if mode_clash(ecm) {
            return (nil, fmt::errorf("coverage counter mode clash: package %s uses mode=%d, but package %s uses mode=%s\n", ml[0].pkg_path, cmode, entry.pkg_path, ecm))
        }
        let ecg = entry.counter_granularity as coverage::CounterGranularity
        if gran_clash(ecg) {
            return (nil, fmt::errorf("coverage counter granularity clash: package %s uses gran=%d, but package %s uses gran=%s\n", ml[0].pkg_path, cgran, entry.pkg_path, ecg))
        }
    }
    h.write(cmode.string() as [byte])
    h.write(cgran.string() as [byte])
    let fh = h.sum(nil)
    final_hash[..].copy_from(fh)
    final_hash_computed = true
    final_meta_len = tlen
    return (ml, nil)
}

//go:linkname emit_meta_data_to_directory internal/coverage/cfile.emitMetaDataToDirectory
// emit_meta_data_to_directory emits the meta-data output file to the specified
// directory, returning an error if something went wrong.
function emit_meta_data_to_directory(outdir: string, mutable ml: [rtcov::CovMetaBlob]) -> Error {
    let mutable err: Error = nil
    (ml, err) = prepare_for_meta_emit()
    if err != nil {
        return err
    }
    if ml.length() == 0 {
        return nil
    }
    meta_data_emit_attempted = true
    let mutable s = &EmitState { metalist: ml, debug: os::getenv("GOCOVERDEBUG") != "", outdir: outdir }
    {
        let err = s.open_output_files(final_hash, final_meta_len, META_DATA_FILE)
        if err != nil {
            return err
        }
    }
    if s.need_meta_data_file() {
        {
            let err = s.emit_meta_data_file(final_hash, final_meta_len)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

//go:linkname emit_counter_data internal/coverage/cfile.emitCounterData
// emit_counter_data emits the counter data output file for this coverage run.
// This entry point is intended to be invoked by the runtime when an
// instrumented program is terminating or calling os.Exit().
function emit_counter_data() {
    if go_cover_dir == "" or not final_hash_computed or cov_profile_already_emitted {
        return
    }
    {
        let err = emit_counter_data_to_directory(go_cover_dir)
        if err != nil {
            fmt::fprintf(os::stderr, "error: coverage counter data emit failed: %v\n", err)
            if os::getenv("GOCOVERDEBUG") != "" {
                panic("counter-data write failure")
            }
        }
    }
}

//go:linkname emit_counter_data_to_directory internal/coverage/cfile.emitCounterDataToDirectory
// emit_counter_data_to_directory emits the counter-data output file for this coverage run.
function emit_counter_data_to_directory(outdir: string) -> Error {
    let cl = get_cov_counter_list()
    if cl.length() == 0 {
        return nil
    }
    if not final_hash_computed {
        return fmt::errorf("error: meta-data not available (binary not built with -cover?)")
    }
    let pm = rtcov::meta.pkg_map
    let mutable s = &EmitState { counterlist: cl, pkgmap: pm, outdir: outdir, debug: os::getenv("GOCOVERDEBUG") != "" }
    {
        let err = s.open_output_files(final_hash, final_meta_len, COUNTER_DATA_FILE)
        if err != nil {
            return err
        }
    }
    if s.cf == nil {
        return fmt::errorf("counter data output file open failed (no additional info")
    }
    {
        let err = s.emit_counter_data_file(final_hash, s.cf)
        if err != nil {
            return err
        }
    }
    {
        let err = s.cf.close()
        if err != nil {
            return fmt::errorf("closing counter data file: %v", err)
        }
    }
    {
        let err = os::rename(s.cftmp, s.cfname)
        if err != nil {
            return fmt::errorf("writing %s: rename from %s failed: %v\n", s.cfname, s.cftmp, err)
        }
    }
    return nil
}

// EmitState.emit_counter_data_to_writer emits counter data for this coverage run to an io.Writer.
function (mutable s: &EmitState).emit_counter_data_to_writer(w: io::Writer) -> Error {
    {
        let err = s.emit_counter_data_file(final_hash, w)
        if err != nil {
            return err
        }
    }
    return nil
}

// EmitState.open_meta_file determines whether we need to emit a meta-data output
// file, or whether we can reuse the existing file in the coverage out
// dir. It updates mfname/mftmp/mf fields in 's', returning an error
// if something went wrong. See the comment on the emitState type
// definition above for more on how file opening is managed.
function (mutable s: &EmitState).open_meta_file(meta_hash: [byte; 16], meta_len: uint64) -> Error {
    let fn = fmt::sprintf("%s.%x", coverage::META_FILE_PREF, meta_hash)
    s.mfname = filepath::join(s.outdir, fn)
    let (fi, mutable err) = os::stat(s.mfname)
    if err != nil or fi.size() != meta_len as int64 {
        let tname = "tmp." + fn + strconv::format_int(time::now().unix_nano(), 10)
        s.mftmp = filepath::join(s.outdir, tname)
        (s.mf, err) = os::create(s.mftmp)
        if err != nil {
            return fmt::errorf("creating meta-data file %s: %v", s.mftmp, err)
        }
    }
    return nil
}

// EmitState.open_counter_file opens an output file for the counter data portion
// of a test coverage run. If updates the 'cfname' and 'cf' fields in
// 's', returning an error if something went wrong.
function (mutable s: &EmitState).open_counter_file(meta_hash: [byte; 16]) -> Error {
    let process_id = os::getpid()
    let fn = fmt::sprintf(coverage::COUNTER_FILE_TEMPL, coverage::COUNTER_FILE_PREF, meta_hash, process_id, time::now().unix_nano())
    s.cfname = filepath::join(s.outdir, fn)
    s.cftmp = filepath::join(s.outdir, "tmp." + fn)
    let mutable err: Error = nil
    (s.cf, err) = os::create(s.cftmp)
    if err != nil {
        return fmt::errorf("creating counter data file %s: %v", s.cftmp, err)
    }
    return nil
}

// EmitState.open_output_files opens output files in preparation for emitting
// coverage data. In the case of the meta-data file, openOutputFiles
// may determine that we can reuse an existing meta-data file in the
// outdir, in which case it will leave the 'mf' field in the state
// struct as nil. If a new meta-file is needed, the field 'mfname'
// will be the final desired path of the meta file, 'mftmp' will be a
// temporary file, and 'mf' will be an open os.File pointer for
// 'mftmp'. The idea is that the client/caller will write content into
// 'mf', close it, and then rename 'mftmp' to 'mfname'. This function
// also opens the counter data output file, setting 'cf' and 'cfname'
// in the state struct.
function (mutable s: &EmitState).open_output_files(meta_hash: [byte; 16], meta_len: uint64, which: FileType) -> Error {
    let (fi, err) = os::stat(s.outdir)
    if err != nil {
        return fmt::errorf("output directory %q inaccessible (err: %v); no coverage data written", s.outdir, err)
    }
    if not fi.is_dir() {
        return fmt::errorf("output directory %q not a directory; no coverage data written", s.outdir)
    }
    if which & META_DATA_FILE != 0 {
        {
            let err = s.open_meta_file(meta_hash, meta_len)
            if err != nil {
                return err
            }
        }
    }
    if which & COUNTER_DATA_FILE != 0 {
        {
            let err = s.open_counter_file(meta_hash)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

// EmitState.emit_meta_data_file emits coverage meta-data to a previously opened
// temporary file (s.mftmp), then renames the generated file to the
// final path (s.mfname).
function (mutable s: &EmitState).emit_meta_data_file(final_hash: [byte; 16], tlen: uint64) -> Error {
    {
        let err = write_meta_data(s.mf, s.metalist, cmode, cgran, final_hash)
        if err != nil {
            return fmt::errorf("writing %s: %v\n", s.mftmp, err)
        }
    }
    {
        let err = s.mf.close()
        if err != nil {
            return fmt::errorf("closing meta data temp file: %v", err)
        }
    }
    {
        let err = os::rename(s.mftmp, s.mfname)
        if err != nil {
            return fmt::errorf("writing %s: rename from %s failed: %v\n", s.mfname, s.mftmp, err)
        }
    }
    return nil
}

// EmitState.need_meta_data_file returns TRUE if we need to emit a meta-data file
// for this program run. It should be used only after
// openOutputFiles() has been invoked.
function (s: &EmitState).need_meta_data_file() -> boolean {
    return s.mf != nil
}

//go:linkname write_meta_data internal/coverage/cfile.writeMetaData
function write_meta_data(w: io::Writer, metalist: [rtcov::CovMetaBlob], cmode: coverage::CounterMode, gran: coverage::CounterGranularity, final_hash: [byte; 16]) -> Error {
    let mutable mfw = encodemeta::new_coverage_meta_file_writer("<io.Writer>", w)
    let mutable blobs: [[byte]] = nil
    for e in metalist {
        let sd = unsafe::slice(e.p, e.len as integer)
        blobs = blobs.appending(sd)
    }
    return mfw.write(final_hash, blobs, cmode, gran)
}

export function (s: &EmitState).visit_funcs(f: encodecounter::CounterVisitorFn) -> Error {
    let mutable tcounters: [uint32] = nil
    let rd_counters = function(mutable actrs: [atomic::Uint32], mutable ctrs: [uint32]) -> [uint32] {
        ctrs = ctrs[..<0]
        for i in 0..<actrs.length() {
            ctrs = ctrs.appending(actrs[i].load())
        }
        return ctrs
    }
    let mutable dpkg = 0 as uint32
    for c in s.counterlist {
        let mutable sd = unsafe::slice(c.counters as unsafe::Pointer as &atomic::Uint32, c.len as integer)
        {
            let mutable i = 0
            while i < sd.length() {
                let sdi = sd[i].load()
                if sdi == 0 {
                    i += 1
                    continue
                }
                let n_ctrs = sd[i + coverage::NUM_CTRS_OFFSET].load()
                let mutable pkg_id = sd[i + coverage::PKG_ID_OFFSET].load()
                let func_id = sd[i + coverage::FUNC_ID_OFFSET].load()
                let cst = i + coverage::FIRST_CTR_OFFSET
                let mutable counters = sd[cst..<cst + (n_ctrs as integer)]
                let mutable is_live = false
                {
                    let mutable i = 0
                    while i < counters.length() {
                        if counters[i].load() != 0 {
                            is_live = true
                            break
                        }
                        i += 1
                    }
                }
                if not is_live {
                    i += coverage::FIRST_CTR_OFFSET + (n_ctrs as integer) - 1
                    i += 1
                    continue
                }
                if s.debug {
                    if pkg_id != dpkg {
                        dpkg = pkg_id
                        fmt::fprintf(os::stderr, "\n=+= %d: pk=%d visit live fcn", i, pkg_id)
                    }
                    fmt::fprintf(os::stderr, " {i=%d F%d NC%d}", i, func_id, n_ctrs)
                }
                let ipk = pkg_id as int32
                if ipk == 0 {
                    fmt::fprintf(os::stderr, "\n")
                    report_error_in_hardcoded_list(i as int32, ipk, func_id, n_ctrs)
                } else if ipk < 0 {
                    {
                        let (new_id, ok) = s.pkgmap[ipk as integer]
                        if ok {
                            pkg_id = new_id as uint32
                        } else {
                            fmt::fprintf(os::stderr, "\n")
                            report_error_in_hardcoded_list(i as int32, ipk, func_id, n_ctrs)
                        }
                    }
                } else {
                    pkg_id -= 1
                }
                tcounters = rd_counters(counters, tcounters)
                {
                    let err = f(pkg_id, func_id, tcounters)
                    if err != nil {
                        return err
                    }
                }
                i += coverage::FIRST_CTR_OFFSET + (n_ctrs as integer) - 1
                i += 1
            }
        }
        if s.debug {
            fmt::fprintf(os::stderr, "\n")
        }
    }
    return nil
}

//go:linkname capture_os_args internal/coverage/cfile.captureOsArgs
// capture_os_args converts os.Args() into the format we use to store
// this info in the counter data file (counter data file "args"
// section is a generic key-value collection). See the 'args' section
// in internal/coverage/defs.go for more info. The args map
// is also used to capture GOOS + GOARCH values as well.
function capture_os_args() -> {string: string} {
    let mutable m = ({string: string})::new()
    m["argc"] = strconv::itoa(os::args.length())
    for (k, a) in os::args {
        m[fmt::sprintf("argv%d", k)] = a
    }
    m["GOOS"] = runtime::GOOS
    m["GOARCH"] = runtime::GOARCH
    return m
}

// EmitState.emit_counter_data_file emits the counter data portion of a
// coverage output file (to the file 's.cf').
function (s: &EmitState).emit_counter_data_file(final_hash: [byte; 16], w: io::Writer) -> Error {
    let mutable cfw = encodecounter::new_coverage_data_writer(w, coverage::CTR_U_LEB128)
    {
        let err = cfw.write(final_hash, captured_os_args, s)
        if err != nil {
            return err
        }
    }
    return nil
}

//go:linkname mark_profile_emitted internal/coverage/cfile.MarkProfileEmitted
// mark_profile_emitted signals the coverage machinery that
// coverage data output files have already been written out, and there
// is no need to take any additional action at exit time. This
// function is called from the coverage-related boilerplate code in _testmain.go
// emitted for go unit tests.
export function mark_profile_emitted(val: boolean) {
    cov_profile_already_emitted = val
}

//go:linkname report_error_in_hardcoded_list internal/coverage/cfile.reportErrorInHardcodedList
function report_error_in_hardcoded_list(slot: int32, pkg_id: int32, fn_id: uint32, n_ctrs: uint32) {
    let meta_list = rtcov::meta.list
    let pkg_map = rtcov::meta.pkg_map
    println("internal error in coverage meta-data tracking:")
    println("encountered bad pkgID:", pkg_id, " at slot:", slot, " fnID:", fn_id, " numCtrs:", n_ctrs)
    println("list of hard-coded runtime package IDs needs revising.")
    println("[see the comment on the 'rtPkgs' var in ")
    println(" <goroot>/src/internal/coverage/pkid.go]")
    println("registered list:")
    for (k, b) in meta_list {
        print("slot: ", k, " path='", b.pkg_path, "' ")
        if b.pkg_id != -1 {
            print(" hard-coded id: ", b.pkg_id)
        }
        println("")
    }
    println("remap table:")
    for (from, to) in pkg_map {
        println("from ", from, " to ", to)
    }
}
