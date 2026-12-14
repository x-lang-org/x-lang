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

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/report/source.go
module report

import bufio
import fmt
import html.template
import io
import os
import path.filepath
import regexp
import slices
import sort
import strconv
import strings
import "github.com/google/pprof/internal/graph"
import "github.com/google/pprof/internal/measurement"
import "github.com/google/pprof/internal/plugin"
import "github.com/google/pprof/profile"

// print_source prints an annotated source listing, include all
// functions with samples that match the regexp rpt.options.symbol.
// The sources are sorted by function name and then by filename to
// eliminate potential nondeterminism.
function print_source(w: io::Writer, mutable rpt: &Report) -> Error {
    let mutable o = rpt.options
    let g = rpt.new_graph(nil)
    let mutable functions: graph::Nodes = nil
    let mutable function_nodes = ({string: graph::Nodes})::new()
    for n in g.nodes {
        if not o.symbol.match_string(n.info.name) {
            continue
        }
        if function_nodes[n.info.name] == nil {
            functions = functions.appending(n)
        }
        function_nodes[n.info.name] = function_nodes[n.info.name].appending(n)
    }
    functions.sort(graph::NAME_ORDER)
    if function_nodes.length() == 0 {
        return fmt::errorf("no matches found for regexp: %s", o.symbol)
    }
    let mutable source_path = o.source_path
    if source_path == "" {
        let (wd, err) = os::getwd()
        if err != nil {
            return fmt::errorf("could not stat current dir: %v", err)
        }
        source_path = wd
    }
    let reader = new_source_reader(source_path, o.trim_path)
    fmt::fprintf(w, "Total: %s\n", rpt.format_value(rpt.total_field))
    for fn in functions {
        let name = fn.info.name
        let mutable source_files: graph::Nodes = nil
        let mutable file_nodes = ({string: graph::Nodes})::new()
        for n in function_nodes[name] {
            if n.info.file == "" {
                continue
            }
            if file_nodes[n.info.file] == nil {
                source_files = source_files.appending(n)
            }
            file_nodes[n.info.file] = file_nodes[n.info.file].appending(n)
        }
        if source_files.length() == 0 {
            fmt::fprintf(w, "No source information for %s\n", name)
            continue
        }
        source_files.sort(graph::FILE_ORDER)
        for fl in source_files {
            let filename = fl.info.file
            let fns = file_nodes[filename]
            let (flat_sum, cum_sum) = fns.sum()
            let (fnodes, _, err) = get_source_from_file(filename, reader, fns, 0, 0)
            fmt::fprintf(w, "ROUTINE ======================== %s in %s\n", name, filename)
            fmt::fprintf(w, "%10s %10s (flat, cum) %s of Total\n", rpt.format_value(flat_sum), rpt.format_value(cum_sum), measurement::percentage(cum_sum, rpt.total_field))
            if err != nil {
                fmt::fprintf(w, " Error: %v\n", err)
                continue
            }
            for fn in fnodes {
                fmt::fprintf(w, "%10s %10s %6d:%s\n", value_or_dot(fn.flat, rpt), value_or_dot(fn.cum, rpt), fn.info.lineno, fn.info.name)
            }
        }
    }
    return nil
}

// SourcePrinter holds state needed for generating source+asm HTML listing.
struct SourcePrinter {
    reader: &SourceReader,
    synth: &SynthCode,
    object_tool: plugin::ObjTool,
    objects: {string: plugin::ObjFile},
    sym: &regexp::Regexp,
    files: {string: &SourceFile},
    insts: {uint64: InstructionInfo},
    interest: {string: boolean},
    pretty_names: {string: string},
}

// AddrInfo holds information for an address we are interested in.
struct AddrInfo {
    loc: &profile::Location,
    obj: plugin::ObjFile,
}

// InstructionInfo holds collected information for an instruction.
struct InstructionInfo {
    obj_addr: uint64,
    length: integer,
    disasm: string,
    file: string,
    line: integer,
    flat: int64,
    cum: int64,
}

// SourceFile contains collected information for files we will print.
struct SourceFile {
    fname: string,
    cum: int64,
    flat: int64,
    lines: {integer: [SourceInst]},
    func_name: {integer: string},
}

// SourceInst holds information for an instruction to be displayed.
struct SourceInst {
    addr: uint64,
    stack: [CallID],
}

// SourceFunction contains information for a contiguous range of lines per function we
// will print.
struct SourceFunction {
    name: string,
    begin: integer,
    end: integer,
    flat: int64,
    cum: int64,
}

// AddressRange is a range of addresses plus the object file that contains it.
struct AddressRange {
    begin: uint64,
    end: uint64,
    obj: plugin::ObjFile,
    mapping: &profile::Mapping,
    score: int64,
}

// WebListData holds the data needed to generate HTML source code listing.
export struct WebListData {
    export total: string,
    export files: [WebListFile],
}

// WebListFile holds the per-file information for HTML source code listing.
export struct WebListFile {
    export funcs: [WebListFunc],
}

// WebListFunc holds the per-function information for HTML source code listing.
export struct WebListFunc {
    export name: string,
    export file: string,
    export flat: string,
    export cumulative: string,
    export percent: string,
    export lines: [WebListLine],
}

// WebListLine holds the per-source-line information for HTML source code listing.
export struct WebListLine {
    export src_line: string,
    export html_class: string,
    export line: integer,
    export flat: string,
    export cumulative: string,
    export instructions: [WebListInstruction],
}

// WebListInstruction holds the per-instruction information for HTML source code listing.
export struct WebListInstruction {
    export new_block: boolean,
    export flat: string,
    export cumulative: string,
    export synthetic: boolean,
    export address: uint64,
    export disasm: string,
    export file_line: string,
    export inlined_calls: [WebListCall],
}

// WebListCall holds the per-inlined-call information for HTML source code listing.
export struct WebListCall {
    export src_line: string,
    export file_base: string,
    export line: integer,
}

// make_web_list returns an annotated source listing of rpt.
// rpt.prof should contain inlined call info.
export function make_web_list(rpt: &Report, obj: plugin::ObjTool, max_files: integer) -> (WebListData, Error) {
    let mutable source_path = rpt.options.source_path
    if source_path == "" {
        let (wd, err) = os::getwd()
        if err != nil {
            return (WebListData {}, fmt::errorf("could not stat current dir: %v", err))
        }
        source_path = wd
    }
    let mutable sp = new_source_printer(rpt, obj, source_path)
    if sp.interest.length() == 0 {
        return (WebListData {}, fmt::errorf("no matches found for regexp: %s", rpt.options.symbol))
    }
    defer sp.close()
    return (sp.generate(max_files, rpt), nil)
}

function new_source_printer(rpt: &Report, obj: plugin::ObjTool, source_path: string) -> &SourcePrinter {
    let mutable sp = &SourcePrinter {
        reader: new_source_reader(source_path, rpt.options.trim_path),
        synth: new_synth_code(rpt.prof.mapping),
        object_tool: obj,
        objects: ({string: plugin::ObjFile})::new(),
        sym: rpt.options.symbol,
        files: ({string: &SourceFile})::new(),
        insts: ({uint64: InstructionInfo})::new(),
        pretty_names: ({string: string})::new(),
        interest: ({string: boolean})::new(),
    }
    let mutable address: &uint64 = nil
    if sp.sym != nil {
        {
            let (mutable hex, err) = strconv::parse_uint(sp.sym.string(), 0, 64)
            if err == nil {
                address = &hex
            }
        }
    }
    let mutable addrs = ({uint64: AddrInfo})::new()
    let mutable flat = ({uint64: int64})::new()
    let mutable cum = ({uint64: int64})::new()
    let mark_interest = function(addr: uint64, loc: &profile::Location, index: integer) {
        let fn = loc.line[index]
        if fn.function == nil {
            return
        }
        sp.interest[fn.function.name] = true
        sp.interest[fn.function.system_name] = true
        {
            let (_, ok) = addrs[addr]
            if not ok {
                addrs[addr] = AddrInfo { loc: loc, obj: sp.object_file(loc.mapping) }
            }
        }
    }
    let matches = function(line: profile::Line) -> boolean {
        if line.function == nil {
            return false
        }
        return sp.sym.match_string(line.function.name) or sp.sym.match_string(line.function.system_name) or sp.sym.match_string(line.function.filename)
    }
    for sample in rpt.prof.sample {
        let mutable value = rpt.options.sample_value(sample.value)
        if rpt.options.sample_mean_divisor != nil {
            let div = rpt.options.sample_mean_divisor(sample.value)
            if div != 0 {
                value /= div
            }
        }
        {
            let mutable i = sample.location.length() - 1
            while i >= 0 {
                let loc = sample.location[i]
                for line in loc.line {
                    if line.function == nil {
                        continue
                    }
                    sp.pretty_names[line.function.system_name] = line.function.name
                }
                let mutable addr = loc.address
                if addr == 0 {
                    addr = sp.synth.address(loc)
                }
                cum[addr] += value
                if i == 0 {
                    flat[addr] += value
                }
                if sp.sym == nil or (address != nil and addr == *address) {
                    if loc.line.length() > 0 {
                        mark_interest(addr, loc, loc.line.length() - 1)
                    }
                    i -= 1
                    continue
                }
                let match_file = loc.mapping != nil and sp.sym.match_string(loc.mapping.file)
                for (j, line) in loc.line {
                    if (j == 0 and match_file) or matches(line) {
                        mark_interest(addr, loc, j)
                    }
                }
                i -= 1
            }
        }
    }
    sp.expand_addresses(rpt, addrs, flat)
    sp.init_samples(flat, cum)
    return sp
}

function (sp: &SourcePrinter).close() {
    for obj_file in sp.objects.values() {
        if obj_file != nil {
            obj_file.close()
        }
    }
}

function (mutable sp: &SourcePrinter).expand_addresses(rpt: &Report, addrs: {uint64: AddrInfo}, flat: {uint64: int64}) {
    let (mutable ranges, unprocessed) = sp.split_into_ranges(rpt.prof, addrs, flat)
    sp.handle_unprocessed(addrs, unprocessed)
    // Trim ranges if there are too many.
    const MAX_RANGES = 25
    sort::slice(ranges, function(i: integer, j: integer) -> boolean {
        return ranges[i].score > ranges[j].score
    })
    if ranges.length() > MAX_RANGES {
        ranges = ranges[..<MAX_RANGES]
    }
    for r in ranges {
        let (obj_begin, mutable err) = r.obj.obj_addr(r.begin)
        if err != nil {
            fmt::fprintf(os::stderr, "Failed to compute objdump address for range start %x: %v\n", r.begin, err)
            continue
        }
        let mutable obj_end: uint64 = 0
        (obj_end, err) = r.obj.obj_addr(r.end)
        if err != nil {
            fmt::fprintf(os::stderr, "Failed to compute objdump address for range end %x: %v\n", r.end, err)
            continue
        }
        let base = r.begin - obj_begin
        let mutable insts: [plugin::Inst] = nil
        (insts, err) = sp.object_tool.disasm(r.mapping.file, obj_begin, obj_end, rpt.options.intel_syntax)
        if err != nil {
            continue
        }
        let mutable last_frames: [plugin::Frame] = nil
        let mutable last_addr: uint64 = 0
        let mutable max_addr: uint64 = 0
        for (i, inst) in insts {
            let addr = inst.addr + base
            if addr <= max_addr {
                continue
            }
            max_addr = addr
            let mutable length = 1
            if i + 1 < insts.length() and insts[i + 1].addr > inst.addr {
                length = (insts[i + 1].addr - inst.addr) as integer
            }
            let (mutable frames, err) = r.obj.source_line(addr)
            if err != nil {
                frames = [plugin::Frame { func: inst.function, file: inst.file, line: inst.line }]
            }
            let mutable x = InstructionInfo { obj_addr: inst.addr, length: length, disasm: inst.text }
            if frames.length() > 0 {
                let index = 0
                x.file = frames[index].file
                x.line = frames[index].line
            }
            sp.insts[addr] = x
            // We sometimes get instructions with a zero reported line number.
            // Make such instructions have the same line info as the preceding
            // instruction, if an earlier instruction is found close enough.
            const NEIGHBORHOOD = 32
            if frames.length() > 0 and frames[0].line != 0 {
                last_frames = frames
                last_addr = addr
            } else if addr - last_addr <= NEIGHBORHOOD and last_frames != nil {
                frames = last_frames
            }
            sp.add_stack(addr, frames)
        }
    }
}

function (mutable sp: &SourcePrinter).add_stack(addr: uint64, frames: [plugin::Frame]) {
    for (i, f) in frames {
        if not sp.interest[f.func] {
            continue
        }
        let fname = canonicalize_file_name(f.file)
        let mutable file = sp.files[fname]
        if file == nil {
            file = &SourceFile { fname: fname, lines: ({integer: [SourceInst]})::new(), func_name: ({integer: string})::new() }
            sp.files[fname] = file
        }
        let callees = frames[..<i]
        let mutable stack = ([CallID])::with_capacity(callees.length())
        {
            let mutable j = callees.length() - 1
            while j >= 0 {
                stack = stack.appending(CallID { file: callees[j].file, line: callees[j].line })
                j -= 1
            }
        }
        file.lines[f.line] = file.lines[f.line].appending(SourceInst { addr: addr, stack: stack })
        {
            let (_, ok) = file.func_name[f.line]
            if not ok {
                file.func_name[f.line] = f.func
            }
        }
    }
}

// SYNTH_ASM is the special disassembler value used for instructions without an object file.
const SYNTH_ASM = ""

// SourcePrinter.handle_unprocessed handles addresses that were skipped by splitIntoRanges because they
// did not belong to a known object file.
function (mutable sp: &SourcePrinter).handle_unprocessed(addrs: {uint64: AddrInfo}, unprocessed: [uint64]) {
    let make_frames = function(addr: uint64) -> [plugin::Frame] {
        let loc = addrs[addr].loc
        let mutable stack = ([plugin::Frame])::with_capacity(loc.line.length())
        for line in loc.line {
            let fn = line.function
            if fn == nil {
                continue
            }
            stack = stack.appending(plugin::Frame { func: fn.name, file: fn.filename, line: line.line as integer })
        }
        return stack
    }
    for addr in unprocessed {
        let frames = make_frames(addr)
        let mutable x = InstructionInfo { obj_addr: addr, length: 1, disasm: SYNTH_ASM }
        if frames.length() > 0 {
            x.file = frames[0].file
            x.line = frames[0].line
        }
        sp.insts[addr] = x
        sp.add_stack(addr, frames)
    }
}

// SourcePrinter.split_into_ranges converts the set of addresses we are interested in into a set of address
// ranges to disassemble. It also returns the set of addresses found that did not have an
// associated object file and were therefore not added to an address range.
function (sp: &SourcePrinter).split_into_ranges(prof: &profile::Profile, addr_map: {uint64: AddrInfo}, flat: {uint64: int64}) -> ([AddressRange], [uint64]) {
    let mutable addrs: [uint64] = nil
    let mutable unprocessed: [uint64] = nil
    for (addr, info) in addr_map {
        if info.obj != nil {
            addrs = addrs.appending(addr)
        } else {
            unprocessed = unprocessed.appending(addr)
        }
    }
    slices::sort(addrs)
    const EXPAND = 500
    let mutable result: [AddressRange] = nil
    {
        let mutable i = 0
        let n = addrs.length()
        while i < n {
            let mutable begin = addrs[i]
            let mutable end = addrs[i]
            let mutable sum = flat[begin]
            i += 1
            let info = addr_map[begin]
            let m = info.loc.mapping
            let obj = info.obj
            while i < n and addrs[i] <= end + 2 * EXPAND and addrs[i] < m.limit {
                end = addrs[i]
                sum += flat[end]
                i += 1
            }
            if m.start - begin >= EXPAND {
                begin -= EXPAND
            } else {
                begin = m.start
            }
            if m.limit - end >= EXPAND {
                end += EXPAND
            } else {
                end = m.limit
            }
            result = result.appending(AddressRange { begin: begin, end: end, obj: obj, mapping: m, score: sum })
        }
    }
    return (result, unprocessed)
}

function (mutable sp: &SourcePrinter).init_samples(flat: {uint64: int64}, cum: {uint64: int64}) {
    for (addr, inst) in sp.insts {
        let inst_end = addr + (inst.length as uint64)
        {
            let mutable p = addr
            while p < inst_end {
                inst.flat += flat[p]
                inst.cum += cum[p]
                p += 1
            }
        }
        sp.insts[addr] = inst
    }
}

function (mutable sp: &SourcePrinter).generate(mutable max_files: integer, rpt: &Report) -> WebListData {
    for file in sp.files.values() {
        let mutable seen = ({uint64: boolean})::new()
        for line in file.lines.values() {
            for x in line {
                if seen[x.addr] {
                    continue
                }
                seen[x.addr] = true
                let inst = sp.insts[x.addr]
                file.cum += inst.cum
                file.flat += inst.flat
            }
        }
    }
    let mutable files: [&SourceFile] = nil
    for f in sp.files.values() {
        files = files.appending(f)
    }
    let mutable order = function(i: integer, j: integer) -> boolean {
        return files[i].flat > files[j].flat
    }
    if max_files < 0 {
        order = function(i: integer, j: integer) -> boolean {
            return files[i].fname < files[j].fname
        }
        max_files = files.length()
    }
    sort::slice(files, order)
    let mutable result = WebListData { total: rpt.format_value(rpt.total_field) }
    for (i, f) in files {
        if i < max_files {
            result.files = result.files.appending(sp.generate_file(f, rpt))
        }
    }
    return result
}

function (mutable sp: &SourcePrinter).generate_file(f: &SourceFile, rpt: &Report) -> WebListFile {
    let mutable result = WebListFile {}
    for fn in sp.functions(f) {
        if fn.cum == 0 {
            continue
        }
        let mutable listfn = WebListFunc {
            name: fn.name,
            file: f.fname,
            flat: rpt.format_value(fn.flat),
            cumulative: rpt.format_value(fn.cum),
            percent: measurement::percentage(fn.cum, rpt.total_field),
        }
        let mutable asm: [AssemblyInstruction] = nil
        {
            let mutable l = fn.begin
            while l < fn.end {
                let (mutable line_contents, ok) = sp.reader.line(f.fname, l)
                if not ok {
                    if f.lines[l].length() == 0 {
                        l += 1
                        continue
                    }
                    if l == 0 {
                        line_contents = "<instructions with unknown line numbers>"
                    } else {
                        line_contents = "???"
                    }
                }
                asm = asm[..<0]
                let mutable flat_sum: int64 = 0
                let mutable cum_sum: int64 = 0
                let mutable last_addr: uint64 = 0
                for inst in f.lines[l] {
                    let addr = inst.addr
                    let x = sp.insts[addr]
                    flat_sum += x.flat
                    cum_sum += x.cum
                    let starts_block = addr != last_addr + (sp.insts[last_addr].length as uint64)
                    last_addr = addr
                    asm = asm.appending(AssemblyInstruction {
                        address: x.obj_addr,
                        instruction: x.disasm,
                        function: fn.name,
                        file: x.file,
                        line: x.line,
                        flat: x.flat,
                        cum: x.cum,
                        starts_block: starts_block,
                        inline_calls: inst.stack,
                    })
                }
                listfn.lines = listfn.lines.appending(make_web_list_line(l, flat_sum, cum_sum, line_contents, asm, sp.reader, rpt))
                l += 1
            }
        }
        result.funcs = result.funcs.appending(listfn)
    }
    return result
}

// SourcePrinter.functions splits apart the lines to show in a file into a list of per-function ranges.
function (sp: &SourcePrinter).functions(f: &SourceFile) -> [SourceFunction] {
    let mutable funcs: [SourceFunction] = nil
    let mutable lines = ([integer])::with_capacity(f.lines.length())
    for l in f.lines.keys() {
        lines = lines.appending(l)
    }
    sort::ints(lines)
    // Merge adjacent lines that are in same function and not too far apart.
    const MERGE_LIMIT = 20
    for l in lines {
        let mutable name = f.func_name[l]
        {
            let (pretty, ok) = sp.pretty_names[name]
            if ok {
                name = pretty
            }
        }
        let mutable fn = SourceFunction { name: name, begin: l, end: l + 1 }
        for x in f.lines[l] {
            let inst = sp.insts[x.addr]
            fn.flat += inst.flat
            fn.cum += inst.cum
        }
        if funcs.length() > 0 {
            let mutable last = funcs[funcs.length() - 1]
            if l - last.end < MERGE_LIMIT and last.name == name {
                last.end = l + 1
                last.flat += fn.flat
                last.cum += fn.cum
                funcs[funcs.length() - 1] = last
                continue
            }
        }
        funcs = funcs.appending(fn)
    }
    // Expand function boundaries to show neighborhood.
    const EXPAND = 5
    for (i, f) in funcs {
        if i == 0 {
            if f.begin > EXPAND {
                f.begin -= EXPAND
            } else if f.begin > 1 {
                f.begin = 1
            }
        } else {
            let half_gap = min((f.begin - funcs[i - 1].end) / 2, EXPAND)
            funcs[i - 1].end += half_gap
            f.begin -= half_gap
        }
        funcs[i] = f
    }
    if funcs.length() > 0 {
        funcs[funcs.length() - 1].end += EXPAND
    }
    return funcs
}

// SourcePrinter.object_file return the object for the specified mapping, opening it if necessary.
// It returns nil on error.
function (mutable sp: &SourcePrinter).object_file(m: &profile::Mapping) -> plugin::ObjFile {
    if m == nil {
        return nil
    }
    {
        let (object, ok) = sp.objects[m.file]
        if ok {
            return object
        }
    }
    let (mutable object, err) = sp.object_tool.open(m.file, m.start, m.limit, m.offset, m.kernel_relocation_symbol)
    if err != nil {
        object = nil
    }
    sp.objects[m.file] = object
    return object
}

// make_web_list_line returns the contents of a single line in a web listing. This includes
// the source line and the corresponding assembly.
function make_web_list_line(line_no: integer, flat: int64, cum: int64, line_contents: string, assembly: [AssemblyInstruction], reader: &SourceReader, rpt: &Report) -> WebListLine {
    let mutable line = WebListLine {
        src_line: line_contents,
        line: line_no,
        flat: value_or_dot(flat, rpt),
        cumulative: value_or_dot(cum, rpt),
    }
    if assembly.length() == 0 {
        line.html_class = "nop"
        return line
    }
    let mutable nested_info = false
    line.html_class = "deadsrc"
    for an in assembly {
        if an.inline_calls.length() > 0 or an.instruction != SYNTH_ASM {
            nested_info = true
            line.html_class = "livesrc"
        }
    }
    if nested_info {
        let src_indent = indentation(line_contents)
        line.instructions = make_web_list_instructions(src_indent, assembly, reader, rpt)
    }
    return line
}

function make_web_list_instructions(src_indent: integer, assembly: [AssemblyInstruction], mutable reader: &SourceReader, rpt: &Report) -> [WebListInstruction] {
    let mutable result: [WebListInstruction] = nil
    let mutable cur_calls: [CallID] = nil
    for (i, an) in assembly {
        let mutable fileline: string = ""
        if an.file != "" {
            fileline = fmt::sprintf("%s:%d", template::html_escape_string(filepath::base(an.file)), an.line)
        }
        let text = strings::repeat(" ", src_indent + 4 + 4 * an.inline_calls.length()) + an.instruction
        let mutable inst = WebListInstruction {
            new_block: an.starts_block and i != 0,
            flat: value_or_dot(an.flat, rpt),
            cumulative: value_or_dot(an.cum, rpt),
            synthetic: an.instruction == SYNTH_ASM,
            address: an.address,
            disasm: right_pad(text, 80),
            file_line: fileline,
        }
        for (j, c) in an.inline_calls {
            if j < cur_calls.length() and cur_calls[j] == c {
                continue
            }
            cur_calls = nil
            let (mutable fline, ok) = reader.line(c.file, c.line)
            if not ok {
                fline = ""
            }
            let src_code = strings::repeat(" ", src_indent + 4 + 4 * j) + strings::trim_space(fline)
            inst.inlined_calls = inst.inlined_calls.appending(WebListCall { src_line: right_pad(src_code, 80), file_base: filepath::base(c.file), line: c.line })
        }
        cur_calls = an.inline_calls
        result = result.appending(inst)
    }
    return result
}

// get_source_from_file collects the sources of a function from a source
// file and annotates it with the samples in fns. Returns the sources
// as nodes, using the info.name field to hold the source code.
function get_source_from_file(file: string, mutable reader: &SourceReader, fns: graph::Nodes, mutable start: integer, mutable end: integer) -> (graph::Nodes, string, Error) {
    let mutable line_nodes = ({integer: graph::Nodes})::new()
    // Collect source coordinates from profile.
    const MARGIN = 5
    if start == 0 {
        if fns[0].info.start_line != 0 {
            start = fns[0].info.start_line
        } else {
            start = fns[0].info.lineno - MARGIN
        }
    } else {
        start -= MARGIN
    }
    if end == 0 {
        end = fns[0].info.lineno
    }
    end += MARGIN
    for n in fns {
        let lineno = n.info.lineno
        let mutable node_start = n.info.start_line
        if node_start == 0 {
            node_start = lineno - MARGIN
        }
        let node_end = lineno + MARGIN
        if node_start < start {
            start = node_start
        } else if node_end > end {
            end = node_end
        }
        line_nodes[lineno] = line_nodes[lineno].appending(n)
    }
    if start < 1 {
        start = 1
    }
    let mutable src: graph::Nodes = nil
    {
        let mutable lineno = start
        while lineno <= end {
            let (line, ok) = reader.line(file, lineno)
            if not ok {
                break
            }
            let (flat, cum) = line_nodes[lineno].sum()
            src = src.appending(&graph::Node { info: graph::NodeInfo { name: strings::trim_right(line, "\n"), lineno: lineno }, flat: flat, cum: cum })
            lineno += 1
        }
    }
    {
        let err = reader.file_error(file)
        if err != nil {
            return (nil, file, err)
        }
    }
    return (src, file, nil)
}

// SourceReader provides access to source code with caching of file contents.
struct SourceReader {
    search_path: string,
    trim_path: string,
    files: {string: [string]},
    errors: {string: Error},
}

function new_source_reader(search_path: string, trim_path: string) -> &SourceReader {
    return &SourceReader {
        search_path: search_path,
        trim_path: trim_path,
        files: ({string: [string]})::new(),
        errors: ({string: Error})::new(),
    }
}

function (reader: &SourceReader).file_error(path: string) -> Error {
    return reader.errors[path]
}

// SourceReader.line returns the line numbered "lineno" in path, or _,false if lineno is out of range.
function (mutable reader: &SourceReader).line(path: string, lineno: integer) -> (string, boolean) {
    let (mutable lines, ok) = reader.files[path]
    if not ok {
        lines = [""]
        let (mutable f, err) = open_source_file(path, reader.search_path, reader.trim_path)
        if err != nil {
            reader.errors[path] = err
        } else {
            let mutable s = bufio::new_scanner(f)
            while s.scan() {
                lines = lines.appending(s.text())
            }
            f.close()
            if s.err() != nil {
                reader.errors[path] = err
            }
        }
        reader.files[path] = lines
    }
    if lineno <= 0 or lineno >= lines.length() {
        return ("", false)
    }
    return (lines[lineno], true)
}

// open_source_file opens a source file from a name encoded in a profile. File
// names in a profile after can be relative paths, so search them in each of
// the paths in searchPath and their parents. In case the profile contains
// absolute paths, additional paths may be configured to trim from the source
// paths in the profile. This effectively turns the path into a relative path
// searching it using searchPath as usual).
function open_source_file(mutable path: string, search_path: string, trim: string) -> (&os::File, Error) {
    path = trim_path(path, trim, search_path)
    if filepath::is_abs(path) {
        let (f, err) = os::open(path)
        return (f, err)
    }
    for dir in filepath::split_list(search_path) {
        loop {
            let filename = filepath::join(dir, path)
            {
                let (f, err) = os::open(filename)
                if err == nil {
                    return (f, nil)
                }
            }
            let parent = filepath::dir(dir)
            if parent == dir {
                break
            }
            dir = parent
        }
    }
    return (nil, fmt::errorf("could not find file %s on path %s", path, search_path))
}

// trim_path cleans up a path by removing prefixes that are commonly
// found on profiles plus configured prefixes.
// TODO(aalexand): Consider optimizing out the redundant work done in this
// function if it proves to matter.
function trim_path(path: string, trim_path: string, mutable search_path: string) -> string {
    let mutable s_path: string = ""
    (s_path, search_path) = (filepath::to_slash(path), filepath::to_slash(search_path))
    if trim_path == "" {
        for dir in filepath::split_list(search_path) {
            let want = "/" + filepath::base(dir) + "/"
            {
                let found = strings::index(s_path, want)
                if found != -1 {
                    return path[found + want.length()..]
                }
            }
        }
    }
    let trim_paths = filepath::split_list(filepath::to_slash(trim_path)).appending_all(["/proc/self/cwd/./", "/proc/self/cwd/"])
    for trim_path in trim_paths {
        if not strings::has_suffix(trim_path, "/") {
            trim_path += "/"
        }
        if strings::has_prefix(s_path, trim_path) {
            return path[trim_path.length()..]
        }
    }
    return path
}

function indentation(line: string) -> integer {
    let mutable column = 0
    for c in line {
        when c is {
            ' ' => {
                column += 1
            }
            '\t' => {
                column += 1
                while column % 8 != 0 {
                    column += 1
                }
            }
            _ => {
                return column
            }
        }
    }
    return column
}

// right_pad pads the input with spaces on the right-hand-side to make it have
// at least width n. It treats tabs as enough spaces that lead to the next
// 8-aligned tab-stop.
function right_pad(s: string, n: integer) -> string {
    let mutable str = strings::Builder {}
    let mutable column = 0
    for c in s {
        column += 1
        if c == '\t' {
            str.write_rune(' ')
            while column % 8 != 0 {
                column += 1
                str.write_rune(' ')
            }
        } else {
            str.write_rune(c)
        }
    }
    while column < n {
        column += 1
        str.write_rune(' ')
    }
    return str.string()
}

function canonicalize_file_name(mutable fname: string) -> string {
    fname = strings::trim_prefix(fname, "/proc/self/cwd/")
    fname = strings::trim_prefix(fname, "./")
    return filepath::clean(fname)
}
