// Copyright 2014 Google Inc. All Rights Reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
// Package report summarizes a performance profile into a
// human-readable report.

// X 0.0.2 — src/cmd/vendor/github.com/google/pprof/internal/report/report.x
module report

import fmt
import io
import net.url
import path.filepath
import regexp
import sort
import strconv
import strings
import text.tabwriter
import time
import "github.com/google/pprof/internal/graph"
import "github.com/google/pprof/internal/measurement"
import "github.com/google/pprof/internal/plugin"
import "github.com/google/pprof/profile"

export const CALLGRIND = 0

export const COMMENTS = 1

export const DIS = 2

export const DOT = 3

export const LIST = 4

export const PROTO = 5

export const RAW = 6

export const TAGS = 7

export const TEXT = 8

export const TOP_PROTO = 9

export const TRACES = 10

export const TREE = 11

export const WEB_LIST = 12

// Options are the formatting and filtering options used to generate a
// profile.
export struct Options {
    export output_format: integer,
    export cum_sort: boolean,
    export call_tree: boolean,
    export drop_negative: boolean,
    export compact_labels: boolean,
    export ratio: float,
    export title: string,
    export profile_labels: [string],
    export active_filters: [string],
    export num_label_units: {string: string},
    export node_count: integer,
    export node_fraction: float,
    export edge_fraction: float,
    export sample_value: ([int64]) -> int64,
    export sample_mean_divisor: ([int64]) -> int64,
    export sample_type: string,
    export sample_unit: string,
    export output_unit: string,
    export symbol: &regexp::Regexp,
    export source_path: string,
    export trim_path: string,
    export intel_syntax: boolean,
}

// generate generates a report as directed by the Report.
export function generate(w: io::Writer, mutable rpt: &Report, obj: plugin::ObjTool) -> Error {
    let o = rpt.options
    when o.output_format is {
        COMMENTS => {
            return print_comments(w, rpt)
        }
        DOT => {
            return print_dot(w, rpt)
        }
        TREE => {
            return print_tree(w, rpt)
        }
        TEXT => {
            return print_text(w, rpt)
        }
        TRACES => {
            return print_traces(w, rpt)
        }
        RAW => {
            fmt::fprint(w, rpt.prof.string())
            return nil
        }
        TAGS => {
            return print_tags(w, rpt)
        }
        PROTO => {
            return print_proto(w, rpt)
        }
        TOP_PROTO => {
            return print_top_proto(w, rpt)
        }
        DIS => {
            return print_assembly_inner(w, rpt, obj)
        }
        LIST => {
            return print_source(w, rpt)
        }
        CALLGRIND => {
            return print_callgrind(w, rpt)
        }
    }
    return fmt::errorf("unexpected output format %v", o.output_format)
}

// Report.new_trimmed_graph creates a graph for this report, trimmed according
// to the report options.
function (mutable rpt: &Report).new_trimmed_graph() -> (&graph::Graph, integer, integer, integer) {
    let mutable g: &graph::Graph = nil
    let mutable orig_count: integer = 0
    let mutable dropped_nodes: integer = 0
    let mutable dropped_edges: integer = 0
    let o = rpt.options
    let visual_mode = o.output_format == DOT
    let cum_sort = o.cum_sort
    let call_tree = o.call_tree and (o.output_format == DOT or o.output_format == CALLGRIND)
    g = rpt.new_graph(nil)
    let (total_value, _) = g.nodes.sum()
    let node_cutoff = abs64(((total_value as float) * o.node_fraction) as int64)
    let edge_cutoff = abs64(((total_value as float) * o.edge_fraction) as int64)
    if node_cutoff > 0 {
        if call_tree {
            {
                let nodes_kept = g.discard_low_frequency_node_ptrs(node_cutoff)
                if g.nodes.length() != nodes_kept.length() {
                    dropped_nodes = g.nodes.length() - nodes_kept.length()
                    g.trim_tree(nodes_kept)
                }
            }
        } else {
            {
                let nodes_kept = g.discard_low_frequency_nodes(node_cutoff)
                if g.nodes.length() != nodes_kept.length() {
                    dropped_nodes = g.nodes.length() - nodes_kept.length()
                    g = rpt.new_graph(nodes_kept)
                }
            }
        }
    }
    orig_count = g.nodes.length()
    g.sort_nodes(cum_sort, visual_mode)
    {
        let node_count = o.node_count
        if node_count > 0 {
            g.trim_low_frequency_tags(node_cutoff)
            g.trim_low_frequency_edges(edge_cutoff)
            if call_tree {
                {
                    let nodes_kept = g.select_top_node_ptrs(node_count, visual_mode)
                    if g.nodes.length() != nodes_kept.length() {
                        g.trim_tree(nodes_kept)
                        g.sort_nodes(cum_sort, visual_mode)
                    }
                }
            } else {
                {
                    let nodes_kept = g.select_top_nodes(node_count, visual_mode)
                    if g.nodes.length() != nodes_kept.length() {
                        g = rpt.new_graph(nodes_kept)
                        g.sort_nodes(cum_sort, visual_mode)
                    }
                }
            }
        }
    }
    g.trim_low_frequency_tags(node_cutoff)
    dropped_edges = g.trim_low_frequency_edges(edge_cutoff)
    if visual_mode {
        g.remove_redundant_edges()
    }
    return (g, orig_count, dropped_nodes, dropped_edges)
}

function (rpt: &Report).select_output_unit(g: &graph::Graph) {
    let mutable o = rpt.options
    if o.output_unit != "minimum" or g.nodes.length() == 0 {
        return
    }
    let mutable min_value: int64 = 0
    for n in g.nodes {
        let mutable node_min = abs64(n.flat_value())
        if node_min == 0 {
            node_min = abs64(n.cum_value())
        }
        if node_min > 0 and (min_value == 0 or node_min < min_value) {
            min_value = node_min
        }
    }
    let mutable max_value = rpt.total_field
    if min_value == 0 {
        min_value = max_value
    }
    {
        let r = o.ratio
        if r > 0 and r != 1 {
            min_value = ((min_value as float) * r) as int64
            max_value = ((max_value as float) * r) as int64
        }
    }
    let (_, min_unit) = measurement::scale(min_value, o.sample_unit, "minimum")
    let (_, max_unit) = measurement::scale(max_value, o.sample_unit, "minimum")
    let mutable unit_val = min_unit
    if min_unit != max_unit and min_value * 100 < max_value and o.output_format != CALLGRIND {
        (_, unit_val) = measurement::scale(100 * min_value, o.sample_unit, "minimum")
    }
    if unit_val != "" {
        o.output_unit = unit_val
    } else {
        o.output_unit = o.sample_unit
    }
}

// Report.new_graph creates a new graph for this report. If nodes is non-nil,
// only nodes whose info matches are included. Otherwise, all nodes
// are included, without trimming.
function (rpt: &Report).new_graph(nodes: graph::NodeSet) -> &graph::Graph {
    let o = rpt.options
    let mutable prof = rpt.prof
    for f in prof.function {
        f.filename = trim_path(f.filename, o.trim_path, o.source_path)
    }
    for s in prof.sample {
        let mutable num_labels = ({string: [int64]})::with_capacity(s.num_label.length())
        let mutable num_units = ({string: [string]})::with_capacity(s.num_label.length())
        for (k, vs) in s.num_label {
            if k == "bytes" {
                let unit_val = o.num_label_units[k]
                let mutable num_values = ([int64])::with_length(vs.length())
                let mutable num_unit = ([string])::with_length(vs.length())
                for (i, v) in vs {
                    num_values[i] = v
                    num_unit[i] = unit_val
                }
                num_labels[k] = num_labels[k].extend(num_values)
                num_units[k] = num_units[k].extend(num_unit)
            }
        }
        s.num_label = num_labels
        s.num_unit = num_units
    }
    prof.remove_label("pprof::base")
    let format_tag = function(v: int64, key: string) -> string {
        return measurement::scaled_label(v, key, o.output_unit)
    }
    let mutable gopt = &graph::Options {
        sample_value: o.sample_value,
        sample_mean_divisor: o.sample_mean_divisor,
        format_tag: format_tag,
        call_tree: o.call_tree and (o.output_format == DOT or o.output_format == CALLGRIND),
        drop_negative: o.drop_negative,
        kept_nodes: nodes,
    }
    when o.output_format is {
        RAW | LIST | WEB_LIST | DIS | CALLGRIND => {
            gopt.obj_names = true
        }
    }
    return graph::new(rpt.prof, gopt)
}

// print_proto writes the incoming proto via the writer w.
// If the divide_by option has been specified, samples are scaled appropriately.
function print_proto(w: io::Writer, rpt: &Report) -> Error {
    let mutable p = rpt.prof
    let o = rpt.options
    {
        let r = o.ratio
        if r > 0 and r != 1 {
            for sample in p.sample {
                for (i, v) in sample.value {
                    sample.value[i] = ((v as float) * r) as int64
                }
            }
        }
    }
    return p.write(w)
}

// print_top_proto writes a list of the hottest routines in a profile as a profile.proto.
function print_top_proto(w: io::Writer, mutable rpt: &Report) -> Error {
    let p = rpt.prof
    let o = rpt.options
    let (g, _, _, _) = rpt.new_trimmed_graph()
    rpt.select_output_unit(g)
    let mutable out = profile::Profile {
        sample_type: [&profile::ValueType { type: "cum", unit: o.output_unit }, &profile::ValueType { type: "flat", unit: o.output_unit }],
        time_nanos: p.time_nanos,
        duration_nanos: p.duration_nanos,
        period_type: p.period_type,
        period: p.period,
    }
    let function_map = FunctionMap::new()
    for (i, n) in g.nodes {
        let (f, added) = function_map.find_or_add(n.info)
        if added {
            out.function = out.function.appending(f)
        }
        let flat = n.flat_value()
        let cum = n.cum_value()
        let l = &profile::Location { id: (i + 1) as uint64, address: n.info.address, line: [profile::Line { line: n.info.lineno as int64, column: n.info.columnno as int64, function: f }] }
        let (fv, _) = measurement::scale(flat, o.sample_unit, o.output_unit)
        let (cv, _) = measurement::scale(cum, o.sample_unit, o.output_unit)
        let s = &profile::Sample { location: [l], value: [cv as int64, fv as int64] }
        out.location = out.location.appending(l)
        out.sample = out.sample.appending(s)
    }
    return out.write(w)
}

type FunctionMap = {string: &profile::Function}

// FunctionMap.find_or_add takes a node representing a function, adds the function
// represented by the node to the map if the function is not already present,
// and returns the function the node represents. This also returns a boolean,
// which is true if the function was added and false otherwise.
function (mutable fm: FunctionMap).find_or_add(ni: graph::NodeInfo) -> (&profile::Function, boolean) {
    let f_name = fmt::sprintf("%q%q%q%d", ni.name, ni.orig_name, ni.file, ni.start_line)
    {
        let f = fm[f_name]
        if f != nil {
            return (f, false)
        }
    }
    let f = &profile::Function {
        id: (fm.length() + 1) as uint64,
        name: ni.name,
        system_name: ni.orig_name,
        filename: ni.file,
        start_line: ni.start_line as int64,
    }
    fm[f_name] = f
    return (f, true)
}

// print_assembly_inner prints an annotated assembly listing.
function print_assembly_inner(w: io::Writer, rpt: &Report, obj: plugin::ObjTool) -> Error {
    return print_assembly(w, rpt, obj, -1)
}

// print_assembly prints annotated disassembly of rpt to w.
export function print_assembly(w: io::Writer, mutable rpt: &Report, obj: plugin::ObjTool, max_funcs: integer) -> Error {
    let mutable o = rpt.options
    let prof = rpt.prof
    let g = rpt.new_graph(nil)
    let mutable address: &uint64 = nil
    {
        let (mutable hex, err) = strconv::parse_uint(o.symbol.string(), 0, 64)
        if err == nil {
            address = &hex
        }
    }
    fmt::fprintln(w, "Total:", rpt.format_value(rpt.total_field))
    let symbols = symbols_from_binaries(prof, g, o.symbol, address, obj)
    let sym_nodes = nodes_per_symbol(g.nodes, symbols)
    let mutable syms: [&ObjSymbol] = nil
    for s in sym_nodes.keys() {
        syms = syms.appending(s)
    }
    let by_name = function(a: &ObjSymbol, b: &ObjSymbol) -> boolean {
        {
            let na = a.sym.name[0]
            let nb = b.sym.name[0]
            if na != nb {
                return na < nb
            }
        }
        return a.sym.start < b.sym.start
    }
    if max_funcs < 0 {
        sort::sort(OrderSyms { v: syms, less_field: by_name })
    } else {
        let by_flat_sum = function(a: &ObjSymbol, b: &ObjSymbol) -> boolean {
            let (suma, _) = sym_nodes[a].sum()
            let (sumb, _) = sym_nodes[b].sum()
            if suma != sumb {
                return suma > sumb
            }
            return by_name(a, b)
        }
        sort::sort(OrderSyms { v: syms, less_field: by_flat_sum })
        if syms.length() > max_funcs {
            syms = syms[..<max_funcs]
        }
    }
    if syms.length() == 0 {
        if address == nil {
            return fmt::errorf("no matches found for regexp %s", o.symbol)
        }
        if symbols.length() == 0 {
            return fmt::errorf("no matches found for address 0x%x", *address)
        }
        return fmt::errorf("address 0x%x found in binary, but the corresponding symbols do not have samples in the profile", *address)
    }
    for s in syms {
        let sns = sym_nodes[s]
        let (flat_sum, cum_sum) = sns.sum()
        let (insts, err) = obj.disasm(s.sym.file, s.sym.start, s.sym.end, o.intel_syntax)
        if err != nil {
            return err
        }
        let ns = annotate_assembly(insts, sns, s.file)
        fmt::fprintf(w, "ROUTINE ======================== %s\n", s.sym.name[0])
        for name in s.sym.name[1..] {
            fmt::fprintf(w, "    AKA ======================== %s\n", name)
        }
        fmt::fprintf(w, "%10s %10s (flat, cum) %s of Total\n", rpt.format_value(flat_sum), rpt.format_value(cum_sum), measurement::percentage(cum_sum, rpt.total_field))
        let mutable func_val = ""
        let mutable file = ""
        let mutable line = 0
        for n in ns {
            let mutable loc_str = ""
            if n.function != func_val or n.file != file or n.line != line {
                (func_val, file, line) = (n.function, n.file, n.line)
                if n.function != "" {
                    loc_str = n.function + " "
                }
                if n.file != "" {
                    loc_str += n.file
                    if n.line != 0 {
                        loc_str += fmt::sprintf(":%d", n.line)
                    }
                }
            }
            when {
                loc_str == "" => {
                    fmt::fprintf(w, "%10s %10s %10x: %s\n", value_or_dot(n.flat_value(), rpt), value_or_dot(n.cum_value(), rpt), n.address, n.instruction)
                }
                n.instruction.length() < 40 => {
                    fmt::fprintf(w, "%10s %10s %10x: %-40s;%s\n", value_or_dot(n.flat_value(), rpt), value_or_dot(n.cum_value(), rpt), n.address, n.instruction, loc_str)
                }
                _ => {
                    fmt::fprintf(w, "%74s;%s\n", "", loc_str)
                    fmt::fprintf(w, "%10s %10s %10x: %s\n", value_or_dot(n.flat_value(), rpt), value_or_dot(n.cum_value(), rpt), n.address, n.instruction)
                }
            }
        }
    }
    return nil
}

// symbols_from_binaries examines the binaries listed on the profile that have
// associated samples, and returns the identified symbols matching rx.
function symbols_from_binaries(prof: &profile::Profile, g: &graph::Graph, mutable rx: &regexp::Regexp, address: &uint64, obj: plugin::ObjTool) -> [&ObjSymbol] {
    let mutable file_has_samples_and_matched = ({string: boolean})::new()
    for n in g.nodes {
        {
            let name = n.info.printable_name()
            if rx.match_string(name) and n.info.objfile != "" {
                file_has_samples_and_matched[n.info.objfile] = true
            }
        }
    }
    let mutable obj_syms: [&ObjSymbol] = nil
    for m in prof.mapping {
        if not file_has_samples_and_matched[m.file] {
            if address == nil or m.start > *address or *address > m.limit {
                continue
            }
        }
        let (f, mutable err) = obj.open(m.file, m.start, m.limit, m.offset, m.kernel_relocation_symbol)
        if err != nil {
            fmt::printf("%v\n", err)
            continue
        }
        let mutable addr: uint64 = 0
        if address != nil {
            addr = *address
        }
        let (msyms, _re_0_1) = f.symbols(rx, addr)
        err = _re_0_1
        f.close()
        if err != nil {
            continue
        }
        for ms in msyms {
            obj_syms = obj_syms.appending(&ObjSymbol { sym: ms, file: f })
        }
    }
    return obj_syms
}

// ObjSymbol represents a symbol identified from a binary. It includes
// the SymbolInfo from the disasm package and the base that must be
// added to correspond to sample addresses
struct ObjSymbol {
    sym: &plugin::Sym,
    file: plugin::ObjFile,
}

// OrderSyms is a wrapper type to sort []*objSymbol by a supplied comparator.
struct OrderSyms {
    v: [&ObjSymbol],
    less_field: (&ObjSymbol, &ObjSymbol) -> boolean,
}

export function (o: OrderSyms).len() -> integer {
    return o.v.length()
}

export function (o: OrderSyms).less(i: integer, j: integer) -> boolean {
    return o.less_field(o.v[i], o.v[j])
}

export function (mutable o: OrderSyms).swap(i: integer, j: integer) {
    (o.v[i], o.v[j]) = (o.v[j], o.v[i])
}

// nodes_per_symbol classifies nodes into a group of symbols.
function nodes_per_symbol(ns: graph::Nodes, symbols: [&ObjSymbol]) -> {&ObjSymbol: graph::Nodes} {
    let mutable sym_nodes = ({&ObjSymbol: graph::Nodes})::new()
    for s in symbols {
        for n in ns {
            {
                let (address, err) = s.file.obj_addr(n.info.address)
                if err == nil and address >= s.sym.start and address < s.sym.end {
                    sym_nodes[s] = sym_nodes[s].appending(n)
                }
            }
        }
    }
    return sym_nodes
}

struct AssemblyInstruction {
    address: uint64,
    instruction: string,
    function: string,
    file: string,
    line: integer,
    flat: int64,
    cum: int64,
    flat_div: int64,
    cum_div: int64,
    starts_block: boolean,
    inline_calls: [CallID],
}

struct CallID {
    file: string,
    line: integer,
}

function (a: &AssemblyInstruction).flat_value() -> int64 {
    if a.flat_div != 0 {
        return a.flat / a.flat_div
    }
    return a.flat
}

function (a: &AssemblyInstruction).cum_value() -> int64 {
    if a.cum_div != 0 {
        return a.cum / a.cum_div
    }
    return a.cum
}

// annotate_assembly annotates a set of assembly instructions with a
// set of samples. It returns a set of nodes to display. base is an
// offset to adjust the sample addresses.
function annotate_assembly(mutable insts: [plugin::Inst], samples: graph::Nodes, file: plugin::ObjFile) -> [AssemblyInstruction] {
    insts = insts.appending(plugin::Inst { addr: ~(0 as uint64) })
    samples.sort(graph::ADDRESS_ORDER)
    let mutable s = 0
    let mutable asm = ([AssemblyInstruction])::with_capacity(insts.length())
    for (ix, in) in insts[..<insts.length() - 1] {
        let mutable n = AssemblyInstruction { address: in.addr, instruction: in.text, function: in.function, line: in.line }
        if in.file != "" {
            n.file = filepath::base(in.file)
        }
        {
            let next = insts[ix + 1].addr
            while s < samples.length() {
                {
                    let (addr, err) = file.obj_addr(samples[s].info.address)
                    if err != nil or addr >= next {
                        break
                    }
                }
                let sample = samples[s]
                n.flat_div += sample.flat_div
                n.flat += sample.flat
                n.cum_div += sample.cum_div
                n.cum += sample.cum
                {
                    let f = sample.info.file
                    if f != "" and n.file == "" {
                        n.file = filepath::base(f)
                    }
                }
                {
                    let ln = sample.info.lineno
                    if ln != 0 and n.line == 0 {
                        n.line = ln
                    }
                }
                {
                    let f = sample.info.name
                    if f != "" and n.function == "" {
                        n.function = f
                    }
                }
                s += 1
            }
        }
        asm = asm.appending(n)
    }
    return asm
}

// value_or_dot formats a value according to a report, intercepting zero
// values.
function value_or_dot(value: int64, rpt: &Report) -> string {
    if value == 0 {
        return "."
    }
    return rpt.format_value(value)
}

// print_tags collects all tags referenced in the profile and prints
// them in a sorted table.
function print_tags(w: io::Writer, mutable rpt: &Report) -> Error {
    let p = rpt.prof
    let o = rpt.options
    let format_tag = function(v: int64, unit_val: string) -> string {
        return measurement::scaled_label(v, unit_val, o.output_unit)
    }
    let mutable tag_map = ({string: {string: int64}})::new()
    let mutable tag_total_map = ({string: int64})::new()
    for s in p.sample {
        let sample_value = o.sample_value(s.value)
        for (key, vals) in s.label {
            for val in vals {
                let (mutable value_map, ok) = tag_map[key]
                if not ok {
                    value_map = ({string: int64})::new()
                    tag_map[key] = value_map
                }
                value_map[val] += sample_value
                tag_total_map[key] += sample_value
            }
        }
        for (key, vals) in s.num_label {
            let unit_val = o.num_label_units[key]
            for nval in vals {
                let val = format_tag(nval, unit_val)
                let (mutable value_map, ok) = tag_map[key]
                if not ok {
                    value_map = ({string: int64})::new()
                    tag_map[key] = value_map
                }
                value_map[val] += sample_value
                tag_total_map[key] += sample_value
            }
        }
    }
    let mutable tag_keys = ([&graph::Tag])::with_capacity(tag_map.length())
    for key in tag_map.keys() {
        tag_keys = tag_keys.appending(&graph::Tag { name: key })
    }
    let mutable tabw = tabwriter::new_writer(w, 0, 0, 1, ' ', tabwriter::ALIGN_RIGHT)
    for tag_key in graph::sort_tags(tag_keys, true) {
        let key = tag_key.name
        let mutable tags = ([&graph::Tag])::with_capacity(tag_map[key].length())
        for (t, c) in tag_map[key] {
            tags = tags.appending(&graph::Tag { name: t, flat: c })
        }
        let tag_total = tag_total_map[key]
        let profile_total = rpt.total()
        if profile_total > 0 {
            fmt::fprintf(tabw, "%s:\t Total %s of %s (%s)\n", key, rpt.format_value(tag_total), rpt.format_value(profile_total), measurement::percentage(tag_total, profile_total))
        } else {
            fmt::fprintf(tabw, "%s:\t Total %s of %s\n", key, rpt.format_value(tag_total), rpt.format_value(profile_total))
        }
        for t in graph::sort_tags(tags, true) {
            if profile_total > 0 {
                fmt::fprintf(tabw, " \t%s (%s):\t %s\n", rpt.format_value(t.flat_value()), measurement::percentage(t.flat_value(), profile_total), t.name)
            } else {
                fmt::fprintf(tabw, " \t%s:\t %s\n", rpt.format_value(t.flat_value()), t.name)
            }
        }
        fmt::fprintln(tabw)
    }
    return tabw.flush()
}

// print_comments prints all freeform comments in the profile.
function print_comments(w: io::Writer, rpt: &Report) -> Error {
    let p = rpt.prof
    for c in p.comments {
        fmt::fprintln(w, c)
    }
    return nil
}

// TextItem holds a single text report entry.
export struct TextItem {
    export name: string,
    export inline_label: string,
    export flat: int64,
    export cum: int64,
    export flat_format: string,
    export cum_format: string,
}

// text_items returns a list of text items from the report and a list
// of labels that describe the report.
export function text_items(mutable rpt: &Report) -> ([TextItem], [string]) {
    let (g, orig_count, dropped_nodes, _) = rpt.new_trimmed_graph()
    rpt.select_output_unit(g)
    let labels = report_labels(rpt, graph_total(g), g.nodes.length(), orig_count, dropped_nodes, 0, false)
    let mutable items: [TextItem] = nil
    let mutable flat_sum: int64 = 0
    for n in g.nodes {
        let name = n.info.printable_name()
        let flat = n.flat_value()
        let cum = n.cum_value()
        let mutable inline: boolean = false
        let mutable noinline: boolean = false
        for (_, e) in n.in {
            if e.inline {
                inline = true
            } else {
                noinline = true
            }
        }
        let mutable inl: string = ""
        if inline {
            if noinline {
                inl = "(partial-inline)"
            } else {
                inl = "(inline)"
            }
        }
        flat_sum += flat
        items = items.appending(TextItem {
            name: name,
            inline_label: inl,
            flat: flat,
            cum: cum,
            flat_format: rpt.format_value(flat),
            cum_format: rpt.format_value(cum),
        })
    }
    return (items, labels)
}

// print_text prints a flat text report for a profile.
function print_text(w: io::Writer, rpt: &Report) -> Error {
    let (items, labels) = text_items(rpt)
    fmt::fprintln(w, strings::join(labels, "\n"))
    fmt::fprintf(w, "%10s %5s%% %5s%% %10s %5s%%\n", "flat", "flat", "sum", "cum", "cum")
    let mutable flat_sum: int64 = 0
    for item in items {
        let mutable inl = item.inline_label
        if inl != "" {
            inl = " " + inl
        }
        flat_sum += item.flat
        fmt::fprintf(w, "%10s %s %s %10s %s  %s%s\n", item.flat_format, measurement::percentage(item.flat, rpt.total_field), measurement::percentage(flat_sum, rpt.total_field), item.cum_format, measurement::percentage(item.cum, rpt.total_field), item.name, inl)
    }
    return nil
}

// print_traces prints all traces from a profile.
function print_traces(w: io::Writer, rpt: &Report) -> Error {
    fmt::fprintln(w, strings::join(profile_labels(rpt), "\n"))
    let prof = rpt.prof
    let o = rpt.options
    const SEPARATOR = "-----------+-------------------------------------------------------"
    let (_, locations) = graph::create_nodes(prof, &graph::Options {})
    for sample in prof.sample {
        let mutable stack: [Stk_report_1] = nil
        for loc in sample.location {
            let nodes = locations[loc.id]
            for (i, n) in nodes {
                let inline = i != nodes.length() - 1
                stack = stack.appending(Stk_report_1 { node_info: &n.info, inline: inline })
            }
        }
        if stack.length() == 0 {
            continue
        }
        fmt::fprintln(w, SEPARATOR)
        let mutable labels: [string] = nil
        for (s, vs) in sample.label {
            labels = labels.appending(fmt::sprintf("%10s:  %s\n", s, strings::join(vs, " ")))
        }
        sort::strings(labels)
        fmt::fprint(w, strings::join(labels, ""))
        let mutable num_labels: [string] = nil
        for (key, vals) in sample.num_label {
            let unit_val = o.num_label_units[key]
            let mutable num_values = ([string])::with_length(vals.length())
            for (i, vv) in vals {
                num_values[i] = measurement::label(vv, unit_val)
            }
            num_labels = num_labels.appending(fmt::sprintf("%10s:  %s\n", key, strings::join(num_values, " ")))
        }
        sort::strings(num_labels)
        fmt::fprint(w, strings::join(num_labels, ""))
        let mutable d: int64 = 0
        let mutable v: int64 = 0
        v = o.sample_value(sample.value)
        if o.sample_mean_divisor != nil {
            d = o.sample_mean_divisor(sample.value)
        }
        if d != 0 {
            v = v / d
        }
        for (i, s) in stack {
            let mutable vs: string = ""
            let mutable inline: string = ""
            if i == 0 {
                vs = rpt.format_value(v)
            }
            if s.inline {
                inline = " (inline)"
            }
            fmt::fprintf(w, "%10s   %s%s\n", vs, s.node_info.printable_name(), inline)
        }
    }
    fmt::fprintln(w, SEPARATOR)
    return nil
}

// print_callgrind prints a graph for a profile on callgrind format.
function print_callgrind(w: io::Writer, mutable rpt: &Report) -> Error {
    let o = rpt.options
    rpt.options.node_fraction = 0
    rpt.options.edge_fraction = 0
    rpt.options.node_count = 0
    let (g, _, _, _) = rpt.new_trimmed_graph()
    rpt.select_output_unit(g)
    let node_names = get_disambiguated_names(g)
    fmt::fprintln(w, "positions: instr line")
    fmt::fprintln(w, "events:", o.sample_type + "(" + o.output_unit + ")")
    let objfiles = ({string: integer})::new()
    let files = ({string: integer})::new()
    let names = ({string: integer})::new()
    let mutable prev_info: &graph::NodeInfo = nil
    for n in g.nodes {
        if prev_info == nil or n.info.objfile != prev_info.objfile or n.info.file != prev_info.file or n.info.name != prev_info.name {
            fmt::fprintln(w)
            fmt::fprintln(w, "ob=" + callgrind_name(objfiles, n.info.objfile))
            fmt::fprintln(w, "fl=" + callgrind_name(files, n.info.file))
            fmt::fprintln(w, "fn=" + callgrind_name(names, n.info.name))
        }
        let addr = callgrind_address(prev_info, n.info.address)
        let (sv, _) = measurement::scale(n.flat_value(), o.sample_unit, o.output_unit)
        fmt::fprintf(w, "%s %d %d\n", addr, n.info.lineno, sv as int64)
        for out in n.out.sort() {
            let (c, _) = measurement::scale(out.weight, o.sample_unit, o.output_unit)
            let callee = out.dest
            fmt::fprintln(w, "cfl=" + callgrind_name(files, callee.info.file))
            fmt::fprintln(w, "cfn=" + callgrind_name(names, node_names[callee]))
            fmt::fprintf(w, "calls=0 %s %d\n", callgrind_address(prev_info, callee.info.address), callee.info.lineno)
            fmt::fprintf(w, "* * %d\n", c as int64)
        }
        prev_info = &n.info
    }
    return nil
}

// get_disambiguated_names returns a map from each node in the graph to
// the name to use in the callgrind output. Callgrind merges all
// functions with the same [file name, function name]. Add a [%d/n]
// suffix to disambiguate nodes with different values of
// node.Function, which we want to keep separate. In particular, this
// affects graphs created with --call_tree, where nodes from different
// contexts are associated to different Functions.
function get_disambiguated_names(g: &graph::Graph) -> {&graph::Node: string} {
    let mutable node_name = ({&graph::Node: string})::with_capacity(g.nodes.length())
    struct Names {
        file: string,
        function: string,
    }
    let mutable name_function_index = ({Names: {&graph::Node: integer}})::new()
    for n in g.nodes {
        let nm = Names { file: n.info.file, function: n.info.name }
        let (mutable p, ok) = name_function_index[nm]
        if not ok {
            p = ({&graph::Node: integer})::new()
            name_function_index[nm] = p
        }
        {
            let (_, ok) = p[n.function]
            if not ok {
                p[n.function] = p.length()
            }
        }
    }
    for n in g.nodes {
        let nm = Names { file: n.info.file, function: n.info.name }
        node_name[n] = n.info.name
        {
            let p = name_function_index[nm]
            if p.length() > 1 {
                node_name[n] += fmt::sprintf(" [%d/%d]", p[n.function] + 1, p.length())
            }
        }
    }
    return node_name
}

// callgrind_name implements the callgrind naming compression scheme.
// For names not previously seen returns "(N) name", where N is a
// unique index. For names previously seen returns "(N)" where N is
// the index returned the first time.
function callgrind_name(mutable names: {string: integer}, name: string) -> string {
    if name == "" {
        return ""
    }
    {
        let (id, ok) = names[name]
        if ok {
            return fmt::sprintf("(%d)", id)
        }
    }
    let id = names.length() + 1
    names[name] = id
    return fmt::sprintf("(%d) %s", id, name)
}

// callgrind_address implements the callgrind subposition compression scheme if
// possible. If prevInfo != nil, it contains the previous address. The current
// address can be given relative to the previous address, with an explicit +/-
// to indicate it is relative, or * for the same address.
function callgrind_address(prev_info: &graph::NodeInfo, curr: uint64) -> string {
    let abs = fmt::sprintf("%#x", curr)
    if prev_info == nil {
        return abs
    }
    let prev = prev_info.address
    if prev == curr {
        return "*"
    }
    let diff = (curr - prev) as int64
    let relative = fmt::sprintf("%+d", diff)
    if relative.length() < abs.length() {
        return relative
    }
    return abs
}

// print_tree prints a tree-based report in text form.
function print_tree(w: io::Writer, mutable rpt: &Report) -> Error {
    const SEPARATOR = "----------------------------------------------------------+-------------"
    const LEGEND = "      flat  flat%   sum%        cum   cum%   calls calls% + context 	 	 "
    let (g, orig_count, dropped_nodes, _) = rpt.new_trimmed_graph()
    rpt.select_output_unit(g)
    fmt::fprintln(w, strings::join(report_labels(rpt, graph_total(g), g.nodes.length(), orig_count, dropped_nodes, 0, false), "\n"))
    fmt::fprintln(w, SEPARATOR)
    fmt::fprintln(w, LEGEND)
    let mutable flat_sum: int64 = 0
    let mutable rx = rpt.options.symbol
    let mutable matched = 0
    for n in g.nodes {
        let name = n.info.printable_name()
        let flat = n.flat_value()
        let cum = n.cum_value()
        if rx != nil and not rx.match_string(name) {
            continue
        }
        matched += 1
        fmt::fprintln(w, SEPARATOR)
        let in_edges = n.in.sort()
        for in in in_edges {
            let mutable inline: string = ""
            if in.inline {
                inline = " (inline)"
            }
            fmt::fprintf(w, "%50s %s |   %s%s\n", rpt.format_value(in.weight), measurement::percentage(in.weight, cum), in.src.info.printable_name(), inline)
        }
        flat_sum += flat
        fmt::fprintf(w, "%10s %s %s %10s %s                | %s\n", rpt.format_value(flat), measurement::percentage(flat, rpt.total_field), measurement::percentage(flat_sum, rpt.total_field), rpt.format_value(cum), measurement::percentage(cum, rpt.total_field), name)
        let out_edges = n.out.sort()
        for out in out_edges {
            let mutable inline: string = ""
            if out.inline {
                inline = " (inline)"
            }
            fmt::fprintf(w, "%50s %s |   %s%s\n", rpt.format_value(out.weight), measurement::percentage(out.weight, cum), out.dest.info.printable_name(), inline)
        }
    }
    if g.nodes.length() > 0 {
        fmt::fprintln(w, SEPARATOR)
    }
    if rx != nil and matched == 0 {
        return fmt::errorf("no matches found for regexp: %s", rx)
    }
    return nil
}

// get_dot returns a graph suitable for dot processing along with some
// configuration information.
export function get_dot(mutable rpt: &Report) -> (&graph::Graph, &graph::DotConfig) {
    let (g, orig_count, dropped_nodes, dropped_edges) = rpt.new_trimmed_graph()
    rpt.select_output_unit(g)
    let labels = report_labels(rpt, graph_total(g), g.nodes.length(), orig_count, dropped_nodes, dropped_edges, true)
    let c = &graph::DotConfig { title: rpt.options.title, labels: labels, format_value: rpt.format_value, total: rpt.total_field }
    return (g, c)
}

// print_dot prints an annotated callgraph in DOT format.
function print_dot(w: io::Writer, rpt: &Report) -> Error {
    let (g, c) = get_dot(rpt)
    graph::compose_dot(w, g, &graph::DotAttributes {}, c)
    return nil
}

// profile_labels returns printable labels for a profile.
export function profile_labels(rpt: &Report) -> [string] {
    let mutable label = ([string])::with_length(0)
    let prof = rpt.prof
    let o = rpt.options
    if prof.mapping.length() > 0 {
        if prof.mapping[0].file != "" {
            label = label.appending("File: " + filepath::base(prof.mapping[0].file))
        }
        if prof.mapping[0].build_id != "" {
            label = label.appending("Build ID: " + prof.mapping[0].build_id)
        }
    }
    for c in prof.comments {
        if not strings::has_prefix(c, "#") {
            label = label.appending(c)
        }
    }
    if o.sample_type != "" {
        label = label.appending("Type: " + o.sample_type)
    }
    {
        let url = prof.doc_url
        if url != "" {
            label = label.appending("Doc: " + url)
        }
    }
    if prof.time_nanos != 0 {
        const LAYOUT = "2006-01-02 15:04:05 MST"
        label = label.appending("Time: " + time::unix(0, prof.time_nanos).format(LAYOUT))
    }
    if prof.duration_nanos != 0 {
        let duration = measurement::label(prof.duration_nanos, "nanoseconds")
        let (total_nanos, total_unit) = measurement::scale(rpt.total_field, o.sample_unit, "nanoseconds")
        let mutable ratio: string = ""
        if total_unit == "ns" and total_nanos != 0 {
            ratio = "(" + measurement::percentage(total_nanos as int64, prof.duration_nanos) + ")"
        }
        label = label.appending(fmt::sprintf("Duration: %s, Total samples = %s %s", duration, rpt.format_value(rpt.total_field), ratio))
    }
    return label
}

function graph_total(g: &graph::Graph) -> int64 {
    let mutable total: int64 = 0
    for n in g.nodes {
        total += n.flat_value()
    }
    return total
}

// report_labels returns printable labels for a report. Includes
// profileLabels.
function report_labels(rpt: &Report, shown_total: int64, node_count: integer, orig_count: integer, dropped_nodes: integer, dropped_edges: integer, full_headers: boolean) -> [string] {
    let node_fraction = rpt.options.node_fraction
    let edge_fraction = rpt.options.edge_fraction
    let mutable label: [string] = nil
    if rpt.options.profile_labels.length() > 0 {
        label = label.extend(rpt.options.profile_labels)
    } else if full_headers or not rpt.options.compact_labels {
        label = profile_labels(rpt)
    }
    if rpt.options.active_filters.length() > 0 {
        let active_filters = legend_active_filters(rpt.options.active_filters)
        label = label.extend(active_filters)
    }
    label = label.appending(fmt::sprintf("Showing nodes accounting for %s, %s of %s total", rpt.format_value(shown_total), strings::trim_space(measurement::percentage(shown_total, rpt.total_field)), rpt.format_value(rpt.total_field)))
    if rpt.total_field != 0 {
        if dropped_nodes > 0 {
            label = label.appending(gen_label(dropped_nodes, "node", "cum", rpt.format_value(abs64(((rpt.total_field as float) * node_fraction) as int64))))
        }
        if dropped_edges > 0 {
            label = label.appending(gen_label(dropped_edges, "edge", "freq", rpt.format_value(abs64(((rpt.total_field as float) * edge_fraction) as int64))))
        }
        if node_count > 0 and node_count < orig_count {
            label = label.appending(fmt::sprintf("Showing top %d nodes out of %d", node_count, orig_count))
        }
    }
    if full_headers {
        label = label.appending("\nSee https://git.io/JfYMW for how to read the graph")
    }
    return label
}

function legend_active_filters(active_filters: [string]) -> [string] {
    let mutable legend_active_filters = ([string])::with_length(active_filters.length() + 1)
    legend_active_filters[0] = "Active filters:"
    for (i, s) in active_filters {
        if s.length() > 80 {
            s = s[..<80] + "…"
        }
        legend_active_filters[i + 1] = "   " + s
    }
    return legend_active_filters
}

function gen_label(d: integer, mutable n: string, l: string, f: string) -> string {
    if d > 1 {
        n = n + "s"
    }
    return fmt::sprintf("Dropped %d %s (%s <= %s)", d, n, l, f)
}

// new builds a new report indexing the sample values interpreting the
// samples with the provided function.
export function new(prof: &profile::Profile, o: &Options) -> &Report {
    let format = function(mutable v: int64) -> string {
        {
            let r = o.ratio
            if r > 0 and r != 1 {
                let fv = (v as float) * r
                v = fv as int64
            }
        }
        return measurement::scaled_label(v, o.sample_unit, o.output_unit)
    }
    return &Report {
        prof: prof,
        total_field: compute_total(prof, o.sample_value, o.sample_mean_divisor),
        options: o,
        format_value: format,
    }
}

// new_default builds a new report indexing the last sample value
// available.
export function new_default(prof: &profile::Profile, mutable options: Options) -> &Report {
    let index = prof.sample_type.length() - 1
    let mutable o = &options
    if o.title == "" and prof.mapping.length() > 0 and prof.mapping[0].file != "" {
        o.title = filepath::base(prof.mapping[0].file)
    }
    o.sample_type = prof.sample_type[index].type
    o.sample_unit = strings::to_lower(prof.sample_type[index].unit)
    o.sample_value = function(v: [int64]) -> int64 {
        return v[index]
    }
    return new(prof, o)
}

// compute_total computes the sum of the absolute value of all sample values.
// If any samples have label indicating they belong to the diff base, then the
// total will only include samples with that label.
function compute_total(prof: &profile::Profile, value: ([int64]) -> int64, mean_div: ([int64]) -> int64) -> int64 {
    let mutable div: int64 = 0
    let mutable total: int64 = 0
    let mutable diff_div: int64 = 0
    let mutable diff_total: int64 = 0
    for sample in prof.sample {
        let mutable d: int64 = 0
        let mutable v: int64 = 0
        v = value(sample.value)
        if mean_div != nil {
            d = mean_div(sample.value)
        }
        if v < 0 {
            v = -v
        }
        total += v
        div += d
        if sample.diff_base_sample() {
            diff_total += v
            diff_div += d
        }
    }
    if diff_total > 0 {
        total = diff_total
        div = diff_div
    }
    if div != 0 {
        return total / div
    }
    return total
}

// Report contains the data and associated routines to extract a
// report from a profile.
export struct Report {
    prof: &profile::Profile,
    total_field: int64,
    options: &Options,
    format_value: (int64) -> string,
}

// Report.total returns the total number of samples in a report.
export function (rpt: &Report).total() -> int64 {
    return rpt.total_field
}

// Report.output_format returns the output format for the report.
export function (rpt: &Report).output_format() -> integer {
    return rpt.options.output_format
}

// Report.doc_url returns the documentation URL for Report, or "" if not available.
export function (rpt: &Report).doc_url() -> string {
    let u = rpt.prof.doc_url
    if u == "" or not absolute_url(u) {
        return ""
    }
    return u
}

function absolute_url(str: string) -> boolean {
    let (u, err) = url::parse(str)
    return err == nil and (u.scheme == "https" or u.scheme == "http")
}

function abs64(i: int64) -> int64 {
    if i < 0 {
        return -i
    }
    return i
}

struct Stk_report_1 {
    export node_info: &graph::NodeInfo,
    inline: boolean,
}

export function (self_recv: Stk_report_1).name_components() -> [string] {
    return self_recv.node_info.name_components()
}

export function (self_recv: Stk_report_1).printable_name() -> string {
    return self_recv.node_info.printable_name()
}
