// X stage1 self-hosting compiler: standard library module loader
// (module stage1_stdlib_loader)
//
// A from-scratch X port of compiler/lib/stdlib_loader.ml.  It resolves
// `import` declarations against the standard library search path, parses
// each imported module with stage1_parser, tags its declarations with the
// declaring module name and splices dependency declarations in front of the
// importing program.
//
// Search roots (in order):
//   1. the `X_STDLIB` environment variable when non-blank;
//   2. `<ancestor>/stdlib` for up to 8 ancestors of the directory containing
//      the executable path;
//   3. `<ancestor>/stdlib` for up to 8 ancestors of the current directory.
//
// Within one root, module import paths are split on `.` and `/` into simple
// identifier segments (the last segment is the module name).  A simple name
// resolves to `<root>/<name>.x`, `<root>/{core,platform,ext}/<name>.x` and
// recursively below `core/`, `platform/` and `ext/` (depth bound 16); the
// merged candidate list must contain exactly one file.  Explicit
// hierarchical imports (`core.math`, `ext.net.http`, `net.http`) follow the
// rules in stdlib_loader.ml: a leading layer name pins the path from the
// root, otherwise the path is tried under each layer and then matched as a
// recursive relative suffix.
//
// Public API:
//   stage1_stdlib_loader_load_imports(program) -> Stage1AstProgram
//   stage1_stdlib_loader_load_imports_result(program)
//       -> Result<Stage1AstProgram, Stage1StdlibLoaderError>
//
// `load_imports` throws Stage1StdlibLoaderError on failure (matching the
// throwing style of stage1_parser internals); the `_result` wrapper catches
// it and returns Result.error.  Error positions are 1-based line / UTF-8
// byte column pairs; `offset` is the parser scalar offset for parse errors
// and 0 for loader-level diagnostics.

module stage1_stdlib_loader

import errors
import filesystem
import lists
import maps
import os
import path
import strings
import stage1_ast
import stage1_parser

constant STAGE1_STDLIB_LOADER_MODULE_LAYERS: [string] = ["core", "platform", "ext"]

record Stage1StdlibLoaderError {
    message: string,
    line: integer,
    column: integer,
    offset: integer,
}

record Stage1StdlibLoaderModuleSpec {
    raw: string,
    parts: [string],
    name: string,
}

record Stage1StdlibLoaderNamedFile {
    rel_path: string,
    full_path: string,
}

record Stage1StdlibLoaderLoadedName {
    prev_path: string,
    prev_raw: string,
}

record Stage1StdlibLoaderImportRef {
    ref_alias: string,
    ref_spec: Stage1StdlibLoaderModuleSpec,
    ref_pos: Stage1AstPos,
}

record Stage1StdlibLoaderFinished {
    finished_name: string,
    finished_decls: [Stage1AstDecl],
    finished_imports: [(string, string)],
}

record Stage1StdlibLoaderState {
    states: {string: integer},
    loaded_names: {string: Stage1StdlibLoaderLoadedName},
    finished: [Stage1StdlibLoaderFinished],
    constant_modules: [(string, string)],
    module_exports: [(string, [string])],
    module_symbols: [(string, [string])],
    extra_dirs: [string],
}

choice Stage1StdlibLoaderLookup {
    lookup_missing,
    lookup_found(path: string),
    lookup_ambiguous(paths: [string]),
}

// ---------------------------------------------------------------- errors

function stage1_stdlib_loader_fail_at(line: integer, column: integer, offset: integer, message: string) {
    throw Stage1StdlibLoaderError(message: message, line: line, column: column, offset: offset)
}

function stage1_stdlib_loader_fail_pos(pos: Stage1AstPos, message: string) {
    stage1_stdlib_loader_fail_at(pos.line, pos.column, 0, message)
}

// ---------------------------------------------------------------- string helpers

function stage1_stdlib_loader_join_strings(items: [string], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(items[i])
        i += 1
    }
    return out.to_string()
}

// Port of stdlib_loader.ml `split_module_path`: splits on `.` and `/` while
// preserving empty segments so malformed paths such as `a..b` or `.a` fail
// simple identifier validation.
function stage1_stdlib_loader_split_module_path(raw: string) -> [string] {
    let mutable out: [string] = []
    let length = raw.length()
    let mutable start = 0
    let mutable i = 0
    while i < length {
        let ch = raw[i]
        if ch == '.' or ch == '/' then {
            out.push(raw[from start until i])
            start = i + 1
        }
        i += 1
    }
    out.push(raw[from start until length])
    return out
}

function stage1_stdlib_loader_simple_identifier(value: string) -> boolean {
    let n = value.length()
    if n == 0 then {
        return false
    }
    let first = value[0] as integer
    let first_ok = ((first >= 97 and first <= 122)
        or (first >= 65 and first <= 90)
        or first == 95)
    if not first_ok then {
        return false
    }
    let mutable i = 0
    while i < n {
        let code = value[i] as integer
        let ok = ((code >= 97 and code <= 122)
            or (code >= 65 and code <= 90)
            or (code >= 48 and code <= 57)
            or code == 95)
        if not ok then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_stdlib_loader_copy_strings(items: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_stdlib_loader_sort_unique_strings(items: [string]) -> [string] {
    let mutable sorted = stage1_stdlib_loader_copy_strings(items)
    filesystem.sort_strings(sorted)
    let mutable out: [string] = []
    let mutable i = 0
    while i < sorted.length() {
        if i == 0 or sorted[i] != sorted[i - 1] then {
            out.push(sorted[i])
        }
        i += 1
    }
    return out
}

function stage1_stdlib_loader_is_layer(name: string) -> boolean {
    let mutable i = 0
    while i < STAGE1_STDLIB_LOADER_MODULE_LAYERS.length() {
        if STAGE1_STDLIB_LOADER_MODULE_LAYERS[i] == name then {
            return true
        }
        i += 1
    }
    return false
}

// ---------------------------------------------------------------- module specs

function stage1_stdlib_loader_module_spec(raw: string) -> Option<Stage1StdlibLoaderModuleSpec> {
    let parts = stage1_stdlib_loader_split_module_path(raw)
    if parts.length() == 0 then {
        return Option.none
    }
    let mutable i = 0
    while i < parts.length() {
        if not stage1_stdlib_loader_simple_identifier(parts[i]) then {
            return Option.none
        }
        i += 1
    }
    return Option.some(Stage1StdlibLoaderModuleSpec(
        raw: raw,
        parts: parts,
        name: parts[parts.length() - 1]))
}

function stage1_stdlib_loader_resolve_import(raw: string, alias_opt: Option<string>, pos: Stage1AstPos) -> Stage1StdlibLoaderImportRef {
    when stage1_stdlib_loader_module_spec(raw) is {
        Option.some(value: spec) => {
            let mutable alias_name = spec.name
            when alias_opt is {
                Option.some(value: explicit_alias) => { alias_name = explicit_alias }
                Option.none => { }
            }
            return Stage1StdlibLoaderImportRef(ref_alias: alias_name, ref_spec: spec, ref_pos: pos)
        }
        Option.none => {
            stage1_stdlib_loader_fail_pos(pos, "unknown module `" + raw + "`")
        }
    }
    return Stage1StdlibLoaderImportRef(
        ref_alias: "",
        ref_spec: Stage1StdlibLoaderModuleSpec(raw: raw, parts: [], name: ""),
        ref_pos: pos)
}

// ---------------------------------------------------------------- filesystem helpers

function stage1_stdlib_loader_is_dir(value: string) -> boolean {
    return filesystem.is_directory(value)
}

function stage1_stdlib_loader_is_regular_file(value: string) -> boolean {
    return filesystem.is_file(value)
}

function stage1_stdlib_loader_current_directory() -> string {
    when os.current_directory() is {
        Result.ok(value: dir) => { return dir }
        Result.error(problem: _e) => { return "." }
    }
    return "."
}

function stage1_stdlib_loader_absolute_path(value: string) -> string {
    if path.is_relative(value) then {
        let cwd = stage1_stdlib_loader_current_directory()
        return path.join([cwd, value])
    }
    return value
}

// Port of stdlib_loader.ml `ancestors dir n`: yields `dir`, its parent, ...
// stopping early when dirname reaches a fixed point, for n >= 0.
function stage1_stdlib_loader_ancestors(dir: string, n: integer) -> [string] {
    let mutable out: [string] = []
    let mutable current = dir
    let mutable remaining = n
    let mutable running = true
    while running and remaining >= 0 {
        out.push(current)
        let parent = path.directory_name(current)
        if parent == current then {
            running = false
        } else {
            current = parent
            remaining -= 1
        }
    }
    return out
}

function stage1_stdlib_loader_stdlib_dir_candidates_with_extra(extra_dirs: [string]) -> [string] {
    let mutable candidates: [string] = []
    let mutable extra_index = 0
    while extra_index < extra_dirs.length() {
        candidates.push(extra_dirs[extra_index])
        extra_index += 1
    }
    when os.environment("X_STDLIB") is {
        Option.some(value: raw) => {
            if strings.trim(raw) != "" then {
                candidates.push(raw)
            }
        }
        Option.none => { }
    }
    let mutable bases: [string] = []
    when os.executable_path() is {
        Result.ok(value: exe) => {
            let exe_abs = stage1_stdlib_loader_absolute_path(exe)
            bases.push(path.directory_name(exe_abs))
        }
        Result.error(problem: _e) => { }
    }
    bases.push(stage1_stdlib_loader_current_directory())
    let mutable b = 0
    while b < bases.length() {
        let base_abs = stage1_stdlib_loader_absolute_path(bases[b])
        let ancestors = stage1_stdlib_loader_ancestors(base_abs, 8)
        let mutable i = 0
        while i < ancestors.length() {
            candidates.push(path.join([ancestors[i], "stdlib"]))
            i += 1
        }
        b += 1
    }
    return candidates
}

function stage1_stdlib_loader_stdlib_dir_candidates() -> [string] {
    let mutable extra: [string] = []
    return stage1_stdlib_loader_stdlib_dir_candidates_with_extra(extra)
}

// ---------------------------------------------------------------- recursive search

function stage1_stdlib_loader_sort_named_files(items: [Stage1StdlibLoaderNamedFile]) -> [Stage1StdlibLoaderNamedFile] {
    let mutable out: [Stage1StdlibLoaderNamedFile] = []
    let mutable i = 0
    while i < items.length() {
        let item = items[i]
        let mutable j = out.length()
        out.push(item)
        while j > 0 and item.rel_path < out[j - 1].rel_path {
            out[j] = out[j - 1]
            j -= 1
        }
        out[j] = item
        i += 1
    }
    return out
}

function stage1_stdlib_loader_collect_walk(depth: integer, max_depth: integer, current: string, rel: string, filename: string, mutable acc: [Stage1StdlibLoaderNamedFile]) {
    if depth > max_depth then {
        return
    }
    let mutable entries: [DirEntry] = []
    when filesystem.list_directory(current) is {
        Result.ok(value: listed) => { entries = listed }
        Result.error(problem: _e) => { entries = [] }
    }
    let mutable i = 0
    while i < entries.length() {
        let entry = entries[i]
        let entry_name = entry.name
        if entry_name != "." and entry_name != ".." then {
            let child_path = path.join([current, entry_name])
            let mutable rel_path = entry_name
            if rel.length() > 0 then {
                rel_path = rel + "/" + entry_name
            }
            if entry.is_directory then {
                stage1_stdlib_loader_collect_walk(depth + 1, max_depth, child_path, rel_path, filename, acc)
            } else if entry_name == filename and entry.is_file then {
                acc.push(Stage1StdlibLoaderNamedFile(rel_path: rel_path, full_path: child_path))
            }
        }
        i += 1
    }
}

// Port of stdlib_loader.ml `collect_named_files`: recursively collects
// regular files named `filename` below `dir`, bounded in depth, sorted by
// relative path for deterministic diagnostics.
function stage1_stdlib_loader_collect_named_files(dir: string, filename: string, max_depth: integer) -> [Stage1StdlibLoaderNamedFile] {
    let mutable acc: [Stage1StdlibLoaderNamedFile] = []
    stage1_stdlib_loader_collect_walk(0, max_depth, dir, "", filename, acc)
    return stage1_stdlib_loader_sort_named_files(acc)
}

function stage1_stdlib_loader_nested_candidates(layer_dirs: [string], filename: string) -> [Stage1StdlibLoaderNamedFile] {
    let mutable out: [Stage1StdlibLoaderNamedFile] = []
    let mutable i = 0
    while i < layer_dirs.length() {
        let layer_dir = layer_dirs[i]
        if stage1_stdlib_loader_is_dir(layer_dir) then {
            let found = stage1_stdlib_loader_collect_named_files(layer_dir, filename, 16)
            let mutable j = 0
            while j < found.length() {
                out.push(found[j])
                j += 1
            }
        }
        i += 1
    }
    return out
}

function stage1_stdlib_loader_join_path_parts(parts: [string], filename: string) -> string {
    let mutable all: [string] = []
    let mutable i = 0
    while i < parts.length() {
        all.push(parts[i])
        i += 1
    }
    all.push(filename)
    return path.join(all)
}

function stage1_stdlib_loader_mark_seen(mutable seen: {string: integer}, key: string) {
    maps.set(seen, key, 1)
}

function stage1_stdlib_loader_find_in_stdlib_dir(dir: string, spec: Stage1StdlibLoaderModuleSpec) -> Stage1StdlibLoaderLookup {
    let filename = spec.name + ".x"
    let mutable layer_dirs: [string] = []
    let mutable li = 0
    while li < STAGE1_STDLIB_LOADER_MODULE_LAYERS.length() {
        layer_dirs.push(path.join([dir, STAGE1_STDLIB_LOADER_MODULE_LAYERS[li]]))
        li += 1
    }
    if spec.parts.length() == 1 then {
        let mutable legacy: [string] = []
        let root_file = path.join([dir, filename])
        if stage1_stdlib_loader_is_regular_file(root_file) then {
            legacy.push(root_file)
        }
        let mutable lj = 0
        while lj < layer_dirs.length() {
            let layer_file = path.join([layer_dirs[lj], filename])
            if stage1_stdlib_loader_is_regular_file(layer_file) then {
                legacy.push(layer_file)
            }
            lj += 1
        }
        let nested = stage1_stdlib_loader_nested_candidates(layer_dirs, filename)
        let mutable seen: {string: integer} = {}
        let mutable merged: [string] = []
        let mutable i = 0
        while i < legacy.length() {
            let candidate = legacy[i]
            let key = stage1_stdlib_loader_absolute_path(candidate)
            if not maps.contains_key(seen, key) then {
                stage1_stdlib_loader_mark_seen(seen, key)
                merged.push(candidate)
            }
            i += 1
        }
        i = 0
        while i < nested.length() {
            let candidate = nested[i].full_path
            let key = stage1_stdlib_loader_absolute_path(candidate)
            if not maps.contains_key(seen, key) then {
                stage1_stdlib_loader_mark_seen(seen, key)
                merged.push(candidate)
            }
            i += 1
        }
        if merged.length() == 0 then {
            return Stage1StdlibLoaderLookup.lookup_missing
        }
        if merged.length() == 1 then {
            return Stage1StdlibLoaderLookup.lookup_found(path: merged[0])
        }
        let mutable sorted = stage1_stdlib_loader_copy_strings(merged)
        filesystem.sort_strings(sorted)
        return Stage1StdlibLoaderLookup.lookup_ambiguous(paths: sorted)
    }
    let first = spec.parts[0]
    let mutable parents: [string] = []
    let mutable pi = 0
    while pi < spec.parts.length() - 1 {
        parents.push(spec.parts[pi])
        pi += 1
    }
    let rel = stage1_stdlib_loader_join_path_parts(parents, filename)
    if stage1_stdlib_loader_is_layer(first) then {
        let candidate = path.join([dir, rel])
        if stage1_stdlib_loader_is_regular_file(candidate) then {
            return Stage1StdlibLoaderLookup.lookup_found(path: candidate)
        }
        return Stage1StdlibLoaderLookup.lookup_missing
    }
    let mutable exact: [string] = []
    let mutable ei = 0
    while ei < layer_dirs.length() {
        let candidate = path.join([layer_dirs[ei], rel])
        if stage1_stdlib_loader_is_regular_file(candidate) then {
            exact.push(candidate)
        }
        ei += 1
    }
    if exact.length() > 0 then {
        if exact.length() == 1 then {
            return Stage1StdlibLoaderLookup.lookup_found(path: exact[0])
        }
        let mutable sorted_exact = stage1_stdlib_loader_copy_strings(exact)
        filesystem.sort_strings(sorted_exact)
        return Stage1StdlibLoaderLookup.lookup_ambiguous(paths: sorted_exact)
    }
    let suffix = stage1_stdlib_loader_join_strings(spec.parts, "/") + ".x"
    let mutable matches: [string] = []
    let mutable mi = 0
    while mi < layer_dirs.length() {
        let layer_dir = layer_dirs[mi]
        if stage1_stdlib_loader_is_dir(layer_dir) then {
            let found = stage1_stdlib_loader_collect_named_files(layer_dir, filename, 16)
            let mutable fi = 0
            while fi < found.length() {
                let entry = found[fi]
                let mutable matched = false
                if entry.rel_path == suffix then {
                    matched = true
                } else if entry.rel_path.length() > suffix.length() and strings.ends_with("/" + entry.rel_path, suffix) then {
                    matched = true
                }
                if matched then {
                    matches.push(entry.full_path)
                }
                fi += 1
            }
        }
        mi += 1
    }
    let unique = stage1_stdlib_loader_sort_unique_strings(matches)
    if unique.length() == 0 then {
        return Stage1StdlibLoaderLookup.lookup_missing
    }
    if unique.length() == 1 then {
        return Stage1StdlibLoaderLookup.lookup_found(path: unique[0])
    }
    return Stage1StdlibLoaderLookup.lookup_ambiguous(paths: unique)
}

function stage1_stdlib_loader_find_module_file_with_extra(spec: Stage1StdlibLoaderModuleSpec, extra_dirs: [string]) -> Stage1StdlibLoaderLookup {
    let candidates = stage1_stdlib_loader_stdlib_dir_candidates_with_extra(extra_dirs)
    let mutable i = 0
    while i < candidates.length() {
        let dir = candidates[i]
        if stage1_stdlib_loader_is_dir(dir) then {
            when stage1_stdlib_loader_find_in_stdlib_dir(dir, spec) is {
                Stage1StdlibLoaderLookup.lookup_missing => { }
                Stage1StdlibLoaderLookup.lookup_found(path: found_path) => {
                    return Stage1StdlibLoaderLookup.lookup_found(path: found_path)
                }
                Stage1StdlibLoaderLookup.lookup_ambiguous(paths: paths) => {
                    return Stage1StdlibLoaderLookup.lookup_ambiguous(paths: paths)
                }
            }
        }
        i += 1
    }
    return Stage1StdlibLoaderLookup.lookup_missing
}

// ---------------------------------------------------------------- declaration helpers

function stage1_stdlib_loader_tag_func(fd: Stage1AstFuncDecl, module_name: string) -> Stage1AstFuncDecl {
    return Stage1AstFuncDecl(
        fname: fd.fname,
        ftype_params: fd.ftype_params,
        fwhere: fd.fwhere,
        fparams: fd.fparams,
        fret: fd.fret,
        fbody: fd.fbody,
        fmethod: fd.fmethod,
        fexport: fd.fexport,
        fnaked: fd.fnaked,
        fpos: fd.fpos,
        fmodule: Option.some(value: module_name))
}

function stage1_stdlib_loader_tag_decl(module_name: string, decl: Stage1AstDecl) -> Stage1AstDecl {
    when decl is {
        Stage1AstDecl.d_function(value: fd) => {
            return Stage1AstDecl.d_function(value: stage1_stdlib_loader_tag_func(fd, module_name))
        }
        Stage1AstDecl.d_record(value: rd) => {
            let mutable methods: [Stage1AstFuncDecl] = []
            let mutable i = 0
            while i < rd.rec_methods.length() {
                methods.push(stage1_stdlib_loader_tag_func(rd.rec_methods[i], module_name))
                i += 1
            }
            let tagged = Stage1AstRecordDecl(
                rec_name: rd.rec_name,
                rec_type_params: rd.rec_type_params,
                rec_where: rd.rec_where,
                rec_fields: rd.rec_fields,
                rec_methods: methods,
                rec_pos: rd.rec_pos,
                rec_export: rd.rec_export)
            return Stage1AstDecl.d_record(value: tagged)
        }
        _ => { return decl }
    }
    return decl
}

function stage1_stdlib_loader_loaded_decls(module_name: string, decls: [Stage1AstDecl]) -> [Stage1AstDecl] {
    let mutable out: [Stage1AstDecl] = []
    let mutable i = 0
    while i < decls.length() {
        let decl = decls[i]
        let mutable skip = false
        when decl is {
            Stage1AstDecl.d_module(name: _n, pos: _p) => { skip = true }
            Stage1AstDecl.d_import(path: _path, alias_name: _alias, pos: _p) => { skip = true }
            _ => { }
        }
        if not skip then {
            out.push(stage1_stdlib_loader_tag_decl(module_name, decl))
        }
        i += 1
    }
    return out
}

function stage1_stdlib_loader_decl_symbols(decls: [Stage1AstDecl]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < decls.length() {
        when decls[i] is {
            Stage1AstDecl.d_function(value: fd) => { out.push(fd.fname) }
            Stage1AstDecl.d_record(value: rd) => { out.push(rd.rec_name) }
            Stage1AstDecl.d_choice(value: cd) => { out.push(cd.choice_name) }
            Stage1AstDecl.d_interface(value: idf) => { out.push(idf.iface_name) }
            Stage1AstDecl.d_newtype(name: n, type_params: _tp, ty: _ty, pos: _p) => { out.push(n) }
            Stage1AstDecl.d_alias(name: n, type_params: _tp, ty: _ty, pos: _p) => { out.push(n) }
            Stage1AstDecl.d_constant(name: n, ty: _ty, value: _v, pos: _p) => { out.push(n) }
            _ => { }
        }
        i += 1
    }
    return out
}

// ---------------------------------------------------------------- state and DFS visit

function stage1_stdlib_loader_make_state_with_extra(extra_dirs: [string]) -> Stage1StdlibLoaderState {
    let mutable states: {string: integer} = {}
    let mutable loaded_names: {string: Stage1StdlibLoaderLoadedName} = {}
    let mutable finished: [Stage1StdlibLoaderFinished] = []
    let mutable constant_modules: [(string, string)] = []
    let mutable module_exports: [(string, [string])] = []
    let mutable module_symbols: [(string, [string])] = []
    let mutable extra: [string] = []
    let mutable ei = 0
    while ei < extra_dirs.length() {
        extra.push(extra_dirs[ei])
        ei += 1
    }
    return Stage1StdlibLoaderState(
        states: states,
        loaded_names: loaded_names,
        finished: finished,
        constant_modules: constant_modules,
        module_exports: module_exports,
        module_symbols: module_symbols,
        extra_dirs: extra)
}

function stage1_stdlib_loader_state_set(mutable st: Stage1StdlibLoaderState, key: string, value: integer) {
    let mutable states = st.states
    maps.set(states, key, value)
}

function stage1_stdlib_loader_state_get(st: Stage1StdlibLoaderState, key: string) -> Option<integer> {
    return maps.get(st.states, key)
}

function stage1_stdlib_loader_loaded_name_set(mutable st: Stage1StdlibLoaderState, name: string, entry: Stage1StdlibLoaderLoadedName) {
    let mutable loaded_names = st.loaded_names
    maps.set(loaded_names, name, entry)
}

function stage1_stdlib_loader_loaded_name_get(st: Stage1StdlibLoaderState, name: string) -> Option<Stage1StdlibLoaderLoadedName> {
    return maps.get(st.loaded_names, name)
}

function stage1_stdlib_loader_read_module_text(spec_raw: string, module_path: string, import_pos: Stage1AstPos) -> string {
    when filesystem.read_text(module_path) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => {
            stage1_stdlib_loader_fail_pos(import_pos,
                "cannot read module `" + spec_raw + "`: " + e.message)
        }
    }
    return ""
}

function stage1_stdlib_loader_parse_module(source: string, spec_raw: string, module_path: string) -> Stage1AstProgram {
    when stage1_parser_parse(source) is {
        Result.ok(value: program) => { return program }
        Result.error(problem: e) => {
            stage1_stdlib_loader_fail_at(e.line, e.column, e.offset,
                "in module `" + spec_raw + "` (" + module_path + "): " + e.message)
        }
    }
    return Stage1AstProgram(
        module_name: Option.none,
        declarations: [],
        module_imports: [],
        constant_modules: [],
        decl_exports: [],
        module_exports: [],
        module_symbols: [])
}

function stage1_stdlib_loader_visit_found(mutable st: Stage1StdlibLoaderState, spec: Stage1StdlibLoaderModuleSpec, import_pos: Stage1AstPos, found_path: string) {
    let key = stage1_stdlib_loader_absolute_path(found_path)
    when stage1_stdlib_loader_state_get(st, key) is {
        Option.some(value: status) => {
            if status == 2 then {
                return
            }
            if status == 1 then {
                stage1_stdlib_loader_fail_pos(import_pos,
                    "circular import involving module `" + spec.raw + "`")
            }
        }
        Option.none => { }
    }
    when stage1_stdlib_loader_loaded_name_get(st, spec.name) is {
        Option.some(value: previous) => {
            if previous.prev_path != key then {
                stage1_stdlib_loader_fail_pos(import_pos,
                    "module name `" + spec.name + "` collides between `" + previous.prev_raw
                    + "` (" + previous.prev_path + ") and `" + spec.raw + "` (" + found_path + ")")
            }
        }
        Option.none => { }
    }
    stage1_stdlib_loader_state_set(st, key, 1)
    let source = stage1_stdlib_loader_read_module_text(spec.raw, found_path, import_pos)
    let mprog = stage1_stdlib_loader_parse_module(source, spec.raw, found_path)
    when mprog.module_name is {
        Option.some(value: declared) => {
            if declared != spec.name then {
                stage1_stdlib_loader_fail_pos(import_pos,
                    "module `" + spec.raw + "` declares itself as `" + declared + "`")
            }
        }
        Option.none => { }
    }
    stage1_stdlib_loader_loaded_name_set(st, spec.name,
        Stage1StdlibLoaderLoadedName(prev_path: key, prev_raw: spec.raw))
    let mutable m_imports: [Stage1StdlibLoaderImportRef] = []
    let mutable di = 0
    while di < mprog.declarations.length() {
        when mprog.declarations[di] is {
            Stage1AstDecl.d_import(path: dep_raw, alias_name: dep_alias, pos: dep_pos) => {
                m_imports.push(stage1_stdlib_loader_resolve_import(dep_raw, dep_alias, dep_pos))
            }
            _ => { }
        }
        di += 1
    }
    let mutable seen_aliases: {string: integer} = {}
    let mutable ii = 0
    while ii < m_imports.length() {
        let ref = m_imports[ii]
        if maps.contains_key(seen_aliases, ref.ref_alias) then {
            stage1_stdlib_loader_fail_pos(ref.ref_pos,
                "the import name `" + ref.ref_alias + "` is already used by another import")
        }
        stage1_stdlib_loader_mark_seen(seen_aliases, ref.ref_alias)
        stage1_stdlib_loader_visit(st, ref.ref_spec, ref.ref_pos)
        ii += 1
    }
    let mutable ci = 0
    while ci < mprog.declarations.length() {
        when mprog.declarations[ci] is {
            Stage1AstDecl.d_constant(name: cname, ty: _ty, value: _value, pos: _p) => {
                st.constant_modules.push((cname, spec.name))
            }
            _ => { }
        }
        ci += 1
    }
    let symbols = stage1_stdlib_loader_decl_symbols(mprog.declarations)
    st.module_symbols.push((spec.name, symbols))
    if mprog.decl_exports.length() > 0 then {
        st.module_exports.push((spec.name, mprog.decl_exports))
    }
    let decls = stage1_stdlib_loader_loaded_decls(spec.name, mprog.declarations)
    let mutable imports: [(string, string)] = []
    let mutable mi = 0
    while mi < m_imports.length() {
        imports.push((m_imports[mi].ref_alias, m_imports[mi].ref_spec.name))
        mi += 1
    }
    st.finished.push(Stage1StdlibLoaderFinished(
        finished_name: spec.name,
        finished_decls: decls,
        finished_imports: imports))
    stage1_stdlib_loader_state_set(st, key, 2)
}

function stage1_stdlib_loader_visit(mutable st: Stage1StdlibLoaderState, spec: Stage1StdlibLoaderModuleSpec, import_pos: Stage1AstPos) {
    when stage1_stdlib_loader_find_module_file_with_extra(spec, st.extra_dirs) is {
        Stage1StdlibLoaderLookup.lookup_missing => {
            stage1_stdlib_loader_fail_pos(import_pos, "unknown module `" + spec.raw + "`")
        }
        Stage1StdlibLoaderLookup.lookup_ambiguous(paths: paths) => {
            stage1_stdlib_loader_fail_pos(import_pos,
                "ambiguous module `" + spec.raw + "`: duplicate module basename found in "
                + stage1_stdlib_loader_join_strings(paths, ", "))
        }
        Stage1StdlibLoaderLookup.lookup_found(path: found_path) => {
            stage1_stdlib_loader_visit_found(st, spec, import_pos, found_path)
        }
    }
}

// ---------------------------------------------------------------- public API

function stage1_stdlib_loader_load_imports_with_dirs(program: Stage1AstProgram, extra_dirs: [string]) -> Stage1AstProgram {
    let mutable st = stage1_stdlib_loader_make_state_with_extra(extra_dirs)
    let mutable root_imports: [Stage1StdlibLoaderImportRef] = []
    let mutable di = 0
    while di < program.declarations.length() {
        when program.declarations[di] is {
            Stage1AstDecl.d_import(path: raw, alias_name: alias_opt, pos: import_pos) => {
                root_imports.push(stage1_stdlib_loader_resolve_import(raw, alias_opt, import_pos))
            }
            _ => { }
        }
        di += 1
    }
    let mutable ri = 0
    while ri < root_imports.length() {
        let ref = root_imports[ri]
        stage1_stdlib_loader_visit(st, ref.ref_spec, ref.ref_pos)
        ri += 1
    }
    let mutable rewritten: [Stage1AstDecl] = []
    let mutable rj = 0
    while rj < program.declarations.length() {
        when program.declarations[rj] is {
            Stage1AstDecl.d_import(path: raw, alias_name: alias_opt, pos: import_pos) => {
                let resolved = stage1_stdlib_loader_resolve_import(raw, alias_opt, import_pos)
                rewritten.push(Stage1AstDecl.d_import(
                    path: resolved.ref_spec.name,
                    alias_name: Option.some(value: resolved.ref_alias),
                    pos: import_pos))
            }
            _ => { rewritten.push(program.declarations[rj]) }
        }
        rj += 1
    }
    if st.finished.length() == 0 then {
        let mutable exports_all: [(string, [string])] = []
        let mutable ei = 0
        while ei < program.module_exports.length() {
            exports_all.push(program.module_exports[ei])
            ei += 1
        }
        ei = 0
        while ei < st.module_exports.length() {
            exports_all.push(st.module_exports[ei])
            ei += 1
        }
        let mutable symbols_all: [(string, [string])] = []
        let mutable si = 0
        while si < program.module_symbols.length() {
            symbols_all.push(program.module_symbols[si])
            si += 1
        }
        si = 0
        while si < st.module_symbols.length() {
            symbols_all.push(st.module_symbols[si])
            si += 1
        }
        return Stage1AstProgram(
            module_name: program.module_name,
            declarations: rewritten,
            module_imports: program.module_imports,
            constant_modules: program.constant_modules,
            decl_exports: program.decl_exports,
            module_exports: exports_all,
            module_symbols: symbols_all)
    }
    let mutable extra: [Stage1AstDecl] = []
    let mutable module_imports: [(string, [(string, string)])] = []
    let mutable fi = 0
    while fi < st.finished.length() {
        let mod_entry = st.finished[fi]
        let mutable dj = 0
        while dj < mod_entry.finished_decls.length() {
            extra.push(mod_entry.finished_decls[dj])
            dj += 1
        }
        if mod_entry.finished_imports.length() > 0 then {
            module_imports.push((mod_entry.finished_name, mod_entry.finished_imports))
        }
        fi += 1
    }
    let mutable declarations: [Stage1AstDecl] = []
    let mutable di2 = 0
    while di2 < extra.length() {
        declarations.push(extra[di2])
        di2 += 1
    }
    di2 = 0
    while di2 < rewritten.length() {
        declarations.push(rewritten[di2])
        di2 += 1
    }
    let mutable imports_all: [(string, [(string, string)])] = []
    let mutable mi = 0
    while mi < module_imports.length() {
        imports_all.push(module_imports[mi])
        mi += 1
    }
    mi = 0
    while mi < program.module_imports.length() {
        imports_all.push(program.module_imports[mi])
        mi += 1
    }
    let mutable constants_all: [(string, string)] = []
    let mutable ci = 0
    while ci < st.constant_modules.length() {
        constants_all.push(st.constant_modules[ci])
        ci += 1
    }
    ci = 0
    while ci < program.constant_modules.length() {
        constants_all.push(program.constant_modules[ci])
        ci += 1
    }
    let mutable exports_all: [(string, [string])] = []
    let mutable ei = 0
    while ei < st.module_exports.length() {
        exports_all.push(st.module_exports[ei])
        ei += 1
    }
    ei = 0
    while ei < program.module_exports.length() {
        exports_all.push(program.module_exports[ei])
        ei += 1
    }
    let mutable symbols_all: [(string, [string])] = []
    let mutable si = 0
    while si < st.module_symbols.length() {
        symbols_all.push(st.module_symbols[si])
        si += 1
    }
    si = 0
    while si < program.module_symbols.length() {
        symbols_all.push(program.module_symbols[si])
        si += 1
    }
    return Stage1AstProgram(
        module_name: program.module_name,
        declarations: declarations,
        module_imports: imports_all,
        constant_modules: constants_all,
        decl_exports: program.decl_exports,
        module_exports: exports_all,
        module_symbols: symbols_all)
}

function stage1_stdlib_loader_load_imports(program: Stage1AstProgram) -> Stage1AstProgram {
    let mutable extra: [string] = []
    return stage1_stdlib_loader_load_imports_with_dirs(program, extra)
}

function stage1_stdlib_loader_load_imports_result(program: Stage1AstProgram) -> Result<Stage1AstProgram, Stage1StdlibLoaderError> {
    let mutable extra: [string] = []
    return stage1_stdlib_loader_load_imports_result_with_dirs(program, extra)
}

function stage1_stdlib_loader_load_imports_result_with_dirs(program: Stage1AstProgram, extra_dirs: [string]) -> Result<Stage1AstProgram, Stage1StdlibLoaderError> {
    try {
        let loaded = stage1_stdlib_loader_load_imports_with_dirs(program, extra_dirs)
        return Result.ok(value: loaded)
    } catch e: Stage1StdlibLoaderError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1StdlibLoaderError(message: "unreachable", line: 0, column: 0, offset: 0))
}
