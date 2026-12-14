// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/base/flag.go
module base

import cmd.internal.cov.covcmd
import cmd.internal.telemetry.counter
import encoding.json
import flag as flag_pkg
import fmt
import internal.buildcfg
import internal.platform
import log
import os
import reflect
import runtime
import strings
import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.sys

function usage() {
    fmt::fprintf(os::stderr, "usage: compile [options] file.go...\n")
    objabi::flagprint(os::stderr)
    exit(2)
}

// flag holds the parsed command-line flags.
// See ParseFlag for non-zero defaults.
export let mutable flag: CmdFlags

// A CountFlag is a counting integer flag.
// It accepts -name=value to set the value directly,
// but it also accepts -name with no =value to increment the count.
export type CountFlag = integer

// CmdFlags defines the command-line flags (see var Flag).
// Each struct field is a different flag, by default named for the lower-case of the field name.
// If the flag name is a single letter, the default flag name is left upper-case.
// If the flag name is "Lower" followed by a single letter, the default flag name is the lower-case of the last letter.
// If this default flag name can't be made right, the `flag` struct tag can be used to replace it,
// but this should be done only in exceptional circumstances: it helps everyone if the flag name
// is obvious from the field name when the flag is used elsewhere in the compiler sources.
// The `flag:"-"` struct tag makes a field invisible to the flag logic and should also be used sparingly.
// Each field must have a `help` struct tag giving the flag help message.
// The allowed field types are bool, int, string, pointers to those (for values stored elsewhere),
// CountFlag (for a counting flag), and func(string) (for a flag that uses special code for parsing).
export struct CmdFlags {
    export b: CountFlag,
    export c: CountFlag,
    export d: string,
    export e: CountFlag,
    export i: (string) -> unit,
    export k: CountFlag,
    export l: CountFlag,
    export n: CountFlag,
    export s: CountFlag,
    export w: CountFlag,
    export lower_c: integer,
    export lower_d: flag_pkg::Value,
    export lower_e: CountFlag,
    export lower_h: CountFlag,
    export lower_j: CountFlag,
    export lower_l: CountFlag,
    export lower_m: CountFlag,
    export lower_o: string,
    export lower_p: &string,
    export lower_r: CountFlag,
    export lower_t: boolean,
    export lower_w: CountFlag,
    export lower_u: CountFlag,
    export lower_v: &boolean,
    export percent: CountFlag,
    export compiling_runtime: boolean,
    export asm_hdr: string,
    export a_san: boolean,
    export bench: string,
    export block_profile: string,
    export build_id: string,
    export cpu_profile: string,
    export complete: boolean,
    export clobber_dead: boolean,
    export clobber_dead_reg: boolean,
    export dwarf: boolean,
    export dwarf_bas_entries: &boolean,
    export dwarf_location_lists: &boolean,
    export dynlink: &boolean,
    export embed_cfg: (string) -> unit,
    export env: (string) -> unit,
    export gen_dwarf_inl: integer,
    export go_version: string,
    export import_cfg: (string) -> unit,
    export install_suffix: string,
    export json: string,
    export lang: string,
    export link_obj: string,
    export link_shared: &boolean,
    export live: CountFlag,
    export m_san: boolean,
    export mem_profile: string,
    export mem_profile_rate: integer,
    export mutex_profile: string,
    export no_local_imports: boolean,
    export coverage_cfg: (string) -> unit,
    export pack: boolean,
    export race: boolean,
    export shared: &boolean,
    export small_frames: boolean,
    export spectre: string,
    export std: boolean,
    export sym_ab_is: string,
    export trace_profile: string,
    export trim_path: string,
    export wb: boolean,
    export pgo_profile: string,
    export error_url: boolean,
    export cfg: struct { export embed: struct { export patterns: {string: [string]}, export files: {string: string} }, export import_dirs: [string], export import_map: {string: string}, export package_file: {string: string}, export coverage_info: &covcmd::CoverFixupConfig, export spectre_index: boolean, export instrumenting: boolean },
}

function add_env(s: string) {
    let i = strings::index(s, "=")
    if i < 0 {
        log::fatal("-env argument must be of the form key=value")
    }
    os::setenv(s[..<i], s[i + 1..])
}

// parse_flags parses the command-line flags into Flag.
export function parse_flags() {
    flag.i = add_import_dir
    flag.lower_c = runtime::gomaxprocs(0)
    flag.lower_d = objabi::new_debug_flag(&debug, debug_ssa)
    flag.lower_p = &ctxt.pkgpath
    flag.lower_v = &ctxt.debugvlog
    flag.dwarf = buildcfg::goarch != "wasm"
    flag.dwarf_bas_entries = &ctxt.use_bas_entries
    flag.dwarf_location_lists = &ctxt.flag_locationlists
    *flag.dwarf_location_lists = true
    flag.dynlink = &ctxt.flag_dynlink
    flag.embed_cfg = read_embed_cfg
    flag.env = add_env
    flag.gen_dwarf_inl = 2
    flag.import_cfg = read_import_cfg
    flag.coverage_cfg = read_coverage_cfg
    flag.link_shared = &ctxt.flag_linkshared
    flag.shared = &ctxt.flag_shared
    flag.wb = true
    debug.concurrent_ok = true
    debug.compress_instructions = 1
    debug.max_shape_len = 500
    debug.align_hot = 1
    debug.inl_funcs_with_closures = 1
    debug.inl_static_init = 1
    debug.free_append = 1
    debug.pgo_inline = 1
    debug.pgo_devirtualize = 2
    debug.sync_frames = -1
    debug.variable_make_threshold = 32
    debug.zero_copy = 1
    debug.range_func_check = 1
    debug.merge_locals = 1
    debug.checkptr = -1
    flag.cfg.import_map = ({string: string})::new()
    objabi::add_version_flag()
    register_flags()
    objabi::flagparse(usage)
    counter::count_flags("compile/flag:", *flag_pkg::command_line)
    {
        let gcd = os::getenv("GOCOMPILEDEBUG")
        if gcd != "" {
            flag.lower_d.set(gcd)
        }
    }
    if debug.gossahash != "" {
        hash_debug = new_hash_debug("gossahash", debug.gossahash, nil)
    }
    obj::set_fips_debug_hash(debug.fips_hash)
    if flag.std and objabi::lookup_pkg_special(ctxt.pkgpath).runtime {
        flag.compiling_runtime = true
    }
    ctxt.std = flag.std
    if debug.loop_var_hash != "" {
        let mutable most_inline_only = true
        if strings::has_prefix(debug.loop_var_hash, "IL") {
            debug.loop_var_hash = debug.loop_var_hash[2..]
            most_inline_only = false
        }
        loop_var_hash = new_hash_debug("loopvarhash", debug.loop_var_hash, nil)
        if debug.loop_var < 11 {
            debug.loop_var = 1
        }
        loop_var_hash.set_inline_suffix_only(most_inline_only)
    } else if buildcfg::experiment.flags.loop_var and debug.loop_var == 0 {
        debug.loop_var = 1
    }
    if debug.converthash != "" {
        convert_hash = new_hash_debug("converthash", debug.converthash, nil)
    } else {
        convert_hash = new_hash_debug("converthash", "qn", nil)
    }
    if debug.fmahash != "" {
        fma_hash = new_hash_debug("fmahash", debug.fmahash, nil)
    }
    if debug.pgo_hash != "" {
        pgo_hash = new_hash_debug("pgohash", debug.pgo_hash, nil)
    }
    if debug.literal_alloc_hash != "" {
        literal_alloc_hash = new_hash_debug("literalalloc", debug.literal_alloc_hash, nil)
    }
    if debug.merge_locals_hash != "" {
        merge_locals_hash = new_hash_debug("mergelocals", debug.merge_locals_hash, nil)
    }
    if debug.variable_make_hash != "" {
        variable_make_hash = new_hash_debug("variablemake", debug.variable_make_hash, nil)
    }
    if flag.m_san and not platform::m_san_supported(buildcfg::goos, buildcfg::goarch) {
        log::fatalf("%s/%s does not support -msan", buildcfg::goos, buildcfg::goarch)
    }
    if flag.a_san and not platform::a_san_supported(buildcfg::goos, buildcfg::goarch) {
        log::fatalf("%s/%s does not support -asan", buildcfg::goos, buildcfg::goarch)
    }
    if flag.race and not platform::race_detector_supported(buildcfg::goos, buildcfg::goarch) {
        log::fatalf("%s/%s does not support -race", buildcfg::goos, buildcfg::goarch)
    }
    if (*flag.shared or *flag.dynlink or *flag.link_shared) and not ctxt.arch.arch.in_family(sys::AMD64, sys::ARM, sys::ARM64, sys::I386, sys::LOONG64, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X) {
        log::fatalf("%s/%s does not support -shared", buildcfg::goos, buildcfg::goarch)
    }
    parse_spectre(flag.spectre)
    ctxt.compress_instructions = debug.compress_instructions != 0
    ctxt.flag_shared = ctxt.flag_dynlink or ctxt.flag_shared
    ctxt.flag_optimize = flag.n == 0
    ctxt.debugasm = flag.s as integer
    ctxt.flag_maymorestack = debug.may_more_stack
    ctxt.flag_no_ref_name = debug.no_ref_name != 0
    if flag_pkg::n_arg() < 1 {
        usage()
    }
    if flag.go_version != "" and flag.go_version != runtime::version() {
        fmt::printf("compile: version %q does not match go tool version %q\n", runtime::version(), flag.go_version)
        exit(2)
    }
    if *flag.lower_p == "" {
        *flag.lower_p = obj::UNLINKABLE_PKG
    }
    if flag.lower_o == "" {
        let mutable p = flag_pkg::arg(0)
        {
            let i = strings::last_index(p, "/")
            if i >= 0 {
                p = p[i + 1..]
            }
        }
        if runtime::GOOS == "windows" {
            {
                let i = strings::last_index(p, "\\")
                if i >= 0 {
                    p = p[i + 1..]
                }
            }
        }
        {
            let i = strings::last_index(p, ".")
            if i >= 0 {
                p = p[..<i]
            }
        }
        let mutable suffix = ".o"
        if flag.pack {
            suffix = ".a"
        }
        flag.lower_o = p + suffix
    }
    when {
        flag.race and flag.m_san => {
            log::fatal("cannot use both -race and -msan")
        }
        flag.race and flag.a_san => {
            log::fatal("cannot use both -race and -asan")
        }
        flag.m_san and flag.a_san => {
            log::fatal("cannot use both -msan and -asan")
        }
    }
    if flag.race or flag.m_san or flag.a_san {
        if debug.checkptr == -1 {
            debug.checkptr = 1
        }
    }
    if flag.lower_c < 1 {
        log::fatalf("-c must be at least 1, got %d", flag.lower_c)
    }
    if not concurrent_backend_allowed() {
        flag.lower_c = 1
    }
    if flag.compiling_runtime {
        flag.n = 0
        ctxt.flag_optimize = true
        debug.checkptr = 0
        debug.libfuzzer = 0
    }
    if debug.checkptr == -1 {
        debug.checkptr = 0
    }
    ctxt.debugpcln = debug.pc_tab
    if buildcfg::goos == "plan9" and buildcfg::goarch == "386" {
        debug.align_hot = 0
    }
}

// register_flags adds flag registrations for all the fields in Flag.
// See the comment on type CmdFlags for the rules.
function register_flags() {
    let bool_type = reflect::type_for<boolean>()
    let int_type = reflect::type_for<integer>()
    let string_type = reflect::type_for<string>()
    let ptr_bool_type = reflect::type_for<&boolean>()
    let ptr_int_type = reflect::type_for<&integer>()
    let ptr_string_type = reflect::type_for<&string>()
    let count_type = reflect::type_for<CountFlag>()
    let func_type = reflect::type_for<(string) -> unit>()
    let v = reflect::value_of(&flag).elem()
    let t = v.type()
    {
        let mutable i = 0
        while i < t.num_field() {
            let f = t.field(i)
            if f.name == "Cfg" {
                i += 1
                continue
            }
            let mutable name: string = ""
            if f.name.length() == 1 {
                name = f.name
            } else if f.name.length() == 6 and f.name[..<5] == "Lower" and 'A' <= f.name[5] and f.name[5] <= 'Z' {
                name = (f.name[5] + 'a' - 'A') as character as string
            } else {
                name = strings::to_lower(f.name)
            }
            {
                let tag = f.tag.get("flag")
                if tag != "" {
                    name = tag
                }
            }
            let help = f.tag.get("help")
            if help == "" {
                panic(fmt::sprintf("base.Flag.%s is missing help text", f.name))
            }
            {
                let k = f.type.kind()
                if (k == reflect::PTR or k == reflect::FUNC) and v.field(i).is_nil() {
                    panic(fmt::sprintf("base.Flag.%s is uninitialized %v", f.name, f.type))
                }
            }
            when f.type is {
                bool_type => {
                    let p = assert_as<&boolean>(v.field(i).addr().interface())
                    flag_pkg::bool_var(p, name, *p, help)
                }
                int_type => {
                    let p = assert_as<&integer>(v.field(i).addr().interface())
                    flag_pkg::int_var(p, name, *p, help)
                }
                string_type => {
                    let p = assert_as<&string>(v.field(i).addr().interface())
                    flag_pkg::string_var(p, name, *p, help)
                }
                ptr_bool_type => {
                    let p = assert_as<&boolean>(v.field(i).interface())
                    flag_pkg::bool_var(p, name, *p, help)
                }
                ptr_int_type => {
                    let p = assert_as<&integer>(v.field(i).interface())
                    flag_pkg::int_var(p, name, *p, help)
                }
                ptr_string_type => {
                    let p = assert_as<&string>(v.field(i).interface())
                    flag_pkg::string_var(p, name, *p, help)
                }
                count_type => {
                    let p = assert_as<&CountFlag>(v.field(i).addr().interface()) as &integer
                    objabi::flagcount(name, help, p)
                }
                func_type => {
                    let f = assert_as<(string) -> unit>(v.field(i).interface())
                    objabi::flagfn1(name, help, f)
                }
                _ => {
                    {
                        let (val, ok) = try_as<flag_pkg::Value>(v.field(i).interface())
                        if ok {
                            flag_pkg::var(val, name, help)
                        } else {
                            panic(fmt::sprintf("base.Flag.%s has unexpected type %s", f.name, f.type))
                        }
                    }
                }
            }
            i += 1
        }
    }
}

// concurrent_flag_ok reports whether the current compiler flags
// are compatible with concurrent compilation.
function concurrent_flag_ok() -> boolean {
    return flag.percent == 0 and flag.e == 0 and flag.k == 0 and flag.l == 0 and flag.lower_j == 0 and flag.lower_m == 0 and flag.lower_r == 0
}

function concurrent_backend_allowed() -> boolean {
    if not concurrent_flag_ok() {
        return false
    }
    if ctxt.debugvlog or not debug.concurrent_ok or flag.live > 0 {
        return false
    }
    if buildcfg::experiment.flags.field_track {
        return false
    }
    if ctxt.flag_dynlink or flag.race {
        return false
    }
    return true
}

function add_import_dir(dir: string) {
    if dir != "" {
        flag.cfg.import_dirs = flag.cfg.import_dirs.appending(dir)
    }
}

function read_import_cfg(file: string) {
    if flag.cfg.import_map == nil {
        flag.cfg.import_map = ({string: string})::new()
    }
    flag.cfg.package_file = ({string: string})::new()
    let (data, err) = os::read_file(file)
    if err != nil {
        log::fatalf("-importcfg: %v", err)
    }
    for (line_num, line) in strings::split(data as string, "\n") {
        line_num += 1
        line = strings::trim_space(line)
        if line == "" or strings::has_prefix(line, "#") {
            continue
        }
        let (verb, mutable args, found) = strings::cut(line, " ")
        if found {
            args = strings::trim_space(args)
        }
        let (before, after, has_eq) = strings::cut(args, "=")
        when verb is {
            "importmap" => {
                if not has_eq or before == "" or after == "" {
                    log::fatalf("%s:%d: invalid importmap: syntax is \"importmap old=new\"", file, line_num)
                }
                flag.cfg.import_map[before] = after
            }
            "packagefile" => {
                if not has_eq or before == "" or after == "" {
                    log::fatalf("%s:%d: invalid packagefile: syntax is \"packagefile path=filename\"", file, line_num)
                }
                flag.cfg.package_file[before] = after
            }
            _ => {
                log::fatalf("%s:%d: unknown directive %q", file, line_num, verb)
            }
        }
    }
}

function read_coverage_cfg(file: string) {
    let mutable cfg = covcmd::CoverFixupConfig {}
    let (data, err) = os::read_file(file)
    if err != nil {
        log::fatalf("-coveragecfg: %v", err)
    }
    {
        let err = json::unmarshal(data, &cfg)
        if err != nil {
            log::fatalf("error reading -coveragecfg file %q: %v", file, err)
        }
    }
    flag.cfg.coverage_info = &cfg
}

function read_embed_cfg(file: string) {
    let (data, err) = os::read_file(file)
    if err != nil {
        log::fatalf("-embedcfg: %v", err)
    }
    {
        let err = json::unmarshal(data, &flag.cfg.embed)
        if err != nil {
            log::fatalf("%s: %v", file, err)
        }
    }
    if flag.cfg.embed.patterns == nil {
        log::fatalf("%s: invalid embedcfg: missing Patterns", file)
    }
    if flag.cfg.embed.files == nil {
        log::fatalf("%s: invalid embedcfg: missing Files", file)
    }
}

// parse_spectre parses the spectre configuration from the string s.
function parse_spectre(s: string) {
    for f in strings::split_seq(s, ",") {
        f = strings::trim_space(f)
        when f is {
            "" => {
            }
            "all" => {
                flag.cfg.spectre_index = true
                ctxt.retpoline = true
            }
            "index" => {
                flag.cfg.spectre_index = true
            }
            "ret" => {
                ctxt.retpoline = true
            }
            _ => {
                log::fatalf("unknown setting -spectre=%s", f)
            }
        }
    }
    if flag.cfg.spectre_index {
        when buildcfg::goarch is {
            "amd64" => {
            }
            _ => {
                log::fatalf("GOARCH=%s does not support -spectre=index", buildcfg::goarch)
            }
        }
    }
}
