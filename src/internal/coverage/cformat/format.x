// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/cformat/format.go
module cformat

import cmp
import fmt
import internal.coverage
import internal.coverage.cmerge
import io
import maps
import slices
import sort
import strings
import text.tabwriter

export struct Formatter {
    pm: {string: &Pstate},
    pkg: string,
    p: &Pstate,
    cm: coverage::CounterMode,
}

// Pstate records package-level coverage data state:
// - a table of functions (file/fname/literal)
// - a map recording the index/ID of each func encountered so far
// - a table storing execution count for the coverable units in each func
struct Pstate {
    funcs: [Fnfile],
    func_table: {Fnfile: uint32},
    unit_table: {Extcu: uint32},
}

// Extcu encapsulates a coverable unit within some function.
struct Extcu {
    fnfid: uint32,
    export coverable_unit: coverage::CoverableUnit,
}

// Fnfile is a function-name/file-name tuple.
struct Fnfile {
    file: string,
    fname: string,
    lit: boolean,
}

export function new_formatter(cm: coverage::CounterMode) -> &Formatter {
    return &Formatter { pm: ({string: &Pstate})::new(), cm: cm }
}

// Formatter.set_package tells the formatter that we're about to visit the
// coverage data for the package with the specified import path.
// Note that it's OK to call SetPackage more than once with the
// same import path; counter data values will be accumulated.
export function (mutable fm: &Formatter).set_package(importpath: string) {
    if importpath == fm.pkg {
        return
    }
    fm.pkg = importpath
    let (mutable ps, ok) = fm.pm[importpath]
    if not ok {
        ps = &Pstate {}
        fm.pm[importpath] = ps
        ps.unit_table = ({Extcu: uint32})::new()
        ps.func_table = ({Fnfile: uint32})::new()
    }
    fm.p = ps
}

// Formatter.add_unit passes info on a single coverable unit (file, funcname,
// literal flag, range of lines, and counter value) to the formatter.
// Counter values will be accumulated where appropriate.
export function (mutable fm: &Formatter).add_unit(file: string, fname: string, isfnlit: boolean, unit_val: coverage::CoverableUnit, count: uint32) {
    if fm.p == nil {
        panic("AddUnit invoked before SetPackage")
    }
    let fkey = Fnfile { file: file, fname: fname, lit: isfnlit }
    let (mutable idx, ok) = fm.p.func_table[fkey]
    if not ok {
        idx = fm.p.funcs.length() as uint32
        fm.p.funcs = fm.p.funcs.appending(fkey)
        fm.p.func_table[fkey] = idx
    }
    let ukey = Extcu { fnfid: idx, coverable_unit: unit_val }
    let pcount = fm.p.unit_table[ukey]
    let mutable result: uint32 = 0
    if fm.cm == coverage::CTR_MODE_SET {
        if count != 0 or pcount != 0 {
            result = 1
        }
    } else {
        (result, _) = cmerge::saturating_add(pcount, count)
    }
    fm.p.unit_table[ukey] = result
}

// Pstate.sort_units sorts a slice of extcu objects in a package according to
// source position information (e.g. file and line). Note that we don't
// include function name as part of the sorting criteria, the thinking
// being that is better to provide things in the original source order.
function (p: &Pstate).sort_units(units: [Extcu]) {
    slices::sort_func(units, function(ui: Extcu, uj: Extcu) -> integer {
        let ifile = p.funcs[ui.fnfid].file
        let jfile = p.funcs[uj.fnfid].file
        {
            let r = strings::compare(ifile, jfile)
            if r != 0 {
                return r
            }
        }
        {
            let r = cmp::compare(ui.coverable_unit.st_line, uj.coverable_unit.st_line)
            if r != 0 {
                return r
            }
        }
        {
            let r = cmp::compare(ui.coverable_unit.en_line, uj.coverable_unit.en_line)
            if r != 0 {
                return r
            }
        }
        {
            let r = cmp::compare(ui.coverable_unit.st_col, uj.coverable_unit.st_col)
            if r != 0 {
                return r
            }
        }
        {
            let r = cmp::compare(ui.coverable_unit.en_col, uj.coverable_unit.en_col)
            if r != 0 {
                return r
            }
        }
        return cmp::compare(ui.coverable_unit.nx_stmts, uj.coverable_unit.nx_stmts)
    })
}

// Formatter.emit_textual writes the accumulated coverage data for 'pkgs' in the legacy
// cmd/cover text format to the writer 'w'; if pkgs is empty, text output
// is emitted for all packages recorded.  We sort the data items by
// importpath, source file, and line number before emitting (this sorting
// is not explicitly mandated by the format, but seems like a good idea
// for repeatable/deterministic dumps).
export function (fm: &Formatter).emit_textual(mutable pkgs: [string], w: io::Writer) -> Error {
    if fm.cm == coverage::CTR_MODE_INVALID {
        panic("internal error, counter mode unset")
    }
    if pkgs.length() == 0 {
        pkgs = ([string])::with_capacity(fm.pm.length())
        for importpath in fm.pm.keys() {
            pkgs = pkgs.appending(importpath)
        }
    }
    {
        let (_, err) = fmt::fprintf(w, "mode: %s\n", fm.cm.string())
        if err != nil {
            return err
        }
    }
    sort::strings(pkgs)
    for importpath in pkgs {
        let mutable p = fm.pm[importpath]
        if p == nil {
            continue
        }
        let mutable units = ([Extcu])::with_capacity(p.unit_table.length())
        for u in p.unit_table.keys() {
            units = units.appending(u)
        }
        p.sort_units(units)
        for u in units {
            let count = p.unit_table[u]
            let file = p.funcs[u.fnfid].file
            {
                let (_, err) = fmt::fprintf(w, "%s:%d.%d,%d.%d %d %d\n", file, u.coverable_unit.st_line, u.coverable_unit.st_col, u.coverable_unit.en_line, u.coverable_unit.en_col, u.coverable_unit.nx_stmts, count)
                if err != nil {
                    return err
                }
            }
        }
    }
    return nil
}

// Formatter.emit_percent writes out a "percentage covered" string to the writer
// 'w', selecting the set of packages in 'pkgs' and suffixing the
// printed string with 'inpkgs'.
export function (fm: &Formatter).emit_percent(w: io::Writer, mutable pkgs: [string], inpkgs: string, note_empty: boolean, aggregate: boolean) -> Error {
    if pkgs.length() == 0 {
        pkgs = ([string])::with_capacity(fm.pm.length())
        for importpath in fm.pm.keys() {
            pkgs = pkgs.appending(importpath)
        }
    }
    let rep = function(cov: uint64, tot: uint64) -> Error {
        if tot != 0 {
            {
                let (_, err) = fmt::fprintf(w, "coverage: %.1f%% of statements%s\n", 100.0 * (cov as float) / (tot as float), inpkgs)
                if err != nil {
                    return err
                }
            }
        } else if note_empty {
            {
                let (_, err) = fmt::fprintf(w, "coverage: [no statements]\n")
                if err != nil {
                    return err
                }
            }
        }
        return nil
    }
    slices::sort(pkgs)
    let mutable total_stmts: uint64 = 0
    let mutable covered_stmts: uint64 = 0
    for importpath in pkgs {
        let p = fm.pm[importpath]
        if p == nil {
            continue
        }
        if not aggregate {
            (total_stmts, covered_stmts) = (0, 0)
        }
        for (unit_val, count) in p.unit_table {
            let nx = unit_val.coverable_unit.nx_stmts as uint64
            total_stmts += nx
            if count != 0 {
                covered_stmts += nx
            }
        }
        if not aggregate {
            {
                let (_, err) = fmt::fprintf(w, "\t%s\t\t", importpath)
                if err != nil {
                    return err
                }
            }
            {
                let err = rep(covered_stmts, total_stmts)
                if err != nil {
                    return err
                }
            }
        }
    }
    if aggregate {
        {
            let err = rep(covered_stmts, total_stmts)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

// Formatter.emit_funcs writes out a function-level summary to the writer 'w'. A
// note on handling function literals: although we collect coverage
// data for unnamed literals, it probably does not make sense to
// include them in the function summary since there isn't any good way
// to name them (this is also consistent with the legacy cmd/cover
// implementation). We do want to include their counts in the overall
// summary however.
export function (fm: &Formatter).emit_funcs(w: io::Writer) -> Error {
    if fm.cm == coverage::CTR_MODE_INVALID {
        panic("internal error, counter mode unset")
    }
    let perc = function(covered: uint64, mutable total: uint64) -> float {
        if total == 0 {
            total = 1
        }
        return 100.0 * (covered as float) / (total as float)
    }
    let mutable tabber = tabwriter::new_writer(w, 1, 8, 1, '\t', 0)
    defer tabber.flush()
    let mutable all_stmts = 0 as uint64
    let mutable cov_stmts = 0 as uint64
    for importpath in slices::sorted(maps::keys(fm.pm)) {
        let mutable p = fm.pm[importpath]
        if p.unit_table.length() == 0 {
            continue
        }
        let mutable units = ([Extcu])::with_capacity(p.unit_table.length())
        for u in p.unit_table.keys() {
            units = units.appending(u)
        }
        p.sort_units(units)
        let mutable fname = ""
        let mutable ffile = ""
        let mutable flit = false
        let mutable fline: uint32 = 0
        let mutable cstmts: uint64 = 0
        let mutable tstmts: uint64 = 0
        let capture_func_start = function(u: Extcu) {
            fname = p.funcs[u.fnfid].fname
            ffile = p.funcs[u.fnfid].file
            flit = p.funcs[u.fnfid].lit
            fline = u.coverable_unit.st_line
        }
        let emit_func = function(u: Extcu) -> Error {
            if not flit {
                {
                    let (_, err) = fmt::fprintf(tabber, "%s:%d:\t%s\t%.1f%%\n", ffile, fline, fname, perc(cstmts, tstmts))
                    if err != nil {
                        return err
                    }
                }
            }
            capture_func_start(u)
            all_stmts += tstmts
            cov_stmts += cstmts
            tstmts = 0
            cstmts = 0
            return nil
        }
        for (k, u) in units {
            if k == 0 {
                capture_func_start(u)
            } else {
                if fname != p.funcs[u.fnfid].fname {
                    {
                        let err = emit_func(u)
                        if err != nil {
                            return err
                        }
                    }
                }
            }
            tstmts += u.coverable_unit.nx_stmts as uint64
            let count = p.unit_table[u]
            if count != 0 {
                cstmts += u.coverable_unit.nx_stmts as uint64
            }
        }
        {
            let err = emit_func(Extcu {})
            if err != nil {
                return err
            }
        }
    }
    {
        let (_, err) = fmt::fprintf(tabber, "%s\t%s\t%.1f%%\n", "total", "(statements)", perc(cov_stmts, all_stmts))
        if err != nil {
            return err
        }
    }
    return nil
}
