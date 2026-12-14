// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package envcmd implements the “go env” command.

// X 0.0.1 — src/cmd/go/internal/envcmd/env.x
module envcmd

import bytes
import context
import encoding.json
import fmt
import go.build
import internal.buildcfg
import io
import os
import path.filepath
import runtime
import slices
import sort
import strings
import unicode
import unicode.utf8
import cmd.x.internal.base
import cmd.x.internal.cache
import cmd.x.internal.cfg
import cmd.x.internal.fsys
import cmd.x.internal.load
import cmd.x.internal.modload
import cmd.x.internal.work
import cmd.internal.quoted
import cmd.internal.telemetry

export let mutable cmd_env = &base::Command { usage_line: "x env [-json] [-changed] [-u] [-w] [var ...]", short: "print X environment information", long: "\nEnv prints Go environment information.\n\nBy default env prints information as a shell script\n(on Windows, a batch file). If one or more variable\nnames is given as arguments, env prints the value of\neach named variable on its own line.\n\nThe -json flag prints the environment in JSON format\ninstead of as a shell script.\n\nThe -u flag requires one or more arguments and unsets\nthe default setting for the named environment variables,\nif one has been set with 'go env -w'.\n\nThe -w flag requires one or more arguments of the\nform NAME=VALUE and changes the default settings\nof the named environment variables to the given values.\n\nThe -changed flag prints only those settings whose effective\nvalue differs from the default value that would be obtained in\nan empty environment with no prior uses of the -w flag.\n\nFor more about environment variables, see 'go help environment'.\n\t" }

function init() {
    cmd_env.run = run_env
    base::add_chdir_flag(&cmd_env.flag)
    base::add_build_flags_nx(&cmd_env.flag)
}

let env_json = cmd_env.flag.bool("json", false, "")

let env_u = cmd_env.flag.bool("u", false, "")

let env_w = cmd_env.flag.bool("w", false, "")

let env_changed = cmd_env.flag.bool("changed", false, "")

export function mk_env() -> [cfg::EnvVar] {
    let (env_file, env_file_changed, _) = cfg::env_file()
    let mutable env: [cfg::EnvVar] = [cfg::EnvVar { name: "GO111MODULE", value: cfg::getenv("GO111MODULE") }, cfg::EnvVar { name: "GOARCH", value: cfg::goarch, changed: cfg::goarch != runtime::GOARCH }, cfg::EnvVar { name: "GOAUTH", value: cfg::goauth, changed: cfg::goauth_changed }, cfg::EnvVar { name: "GOCACHE" }, cfg::EnvVar { name: "GOCACHEPROG", value: cfg::gocacheprog, changed: cfg::gocacheprog_changed }, cfg::EnvVar { name: "GODEBUG", value: function() -> string {
        {
            let v = os::getenv("XDEBUG")
            if v != "" {
                return v
            }
        }
        return os::getenv("GODEBUG")
    }() }, cfg::EnvVar { name: "GOENV", value: env_file, changed: env_file_changed }, cfg::EnvVar { name: "GOEXE", value: cfg::exe_suffix }, cfg::EnvVar { name: "GOEXPERIMENT", value: cfg::raw_goexperiment }, cfg::EnvVar { name: "GOFIPS140", value: cfg::gofips140, changed: cfg::gofips140_changed }, cfg::EnvVar { name: "GOFLAGS", value: cfg::getenv("GOFLAGS") }, cfg::EnvVar { name: "GOHOSTARCH", value: runtime::GOARCH }, cfg::EnvVar { name: "GOHOSTOS", value: runtime::GOOS }, cfg::EnvVar { name: "GOINSECURE", value: cfg::goinsecure }, cfg::EnvVar { name: "GOMODCACHE", value: cfg::gomodcache, changed: cfg::gomodcache_changed }, cfg::EnvVar { name: "GONOPROXY", value: cfg::gonoproxy, changed: cfg::gonoproxy_changed }, cfg::EnvVar { name: "GONOSUMDB", value: cfg::gonosumdb, changed: cfg::gonosumdb_changed }, cfg::EnvVar { name: "GOOS", value: cfg::goos, changed: cfg::goos != runtime::GOOS }, cfg::EnvVar { name: "GOPACKAGESDRIVER", value: os::getenv("GOPACKAGESDRIVER") }, cfg::EnvVar { name: "GOPATH", value: cfg::build_context.gopath, changed: cfg::gopath_changed }, cfg::EnvVar { name: "GOPRIVATE", value: cfg::goprivate }, cfg::EnvVar { name: "GOPROXY", value: cfg::goproxy, changed: cfg::goproxy_changed }, cfg::EnvVar { name: "GOROOT", value: cfg::goroot }, cfg::EnvVar { name: "GOSUMDB", value: cfg::gosumdb, changed: cfg::gosumdb_changed }, cfg::EnvVar { name: "GOTELEMETRY", value: telemetry::mode() }, cfg::EnvVar { name: "GOTELEMETRYDIR", value: telemetry::dir() }, cfg::EnvVar { name: "GOTMPDIR", value: cfg::getenv("GOTMPDIR") }, cfg::EnvVar { name: "GOTOOLCHAIN" }, cfg::EnvVar { name: "GOTOOLDIR", value: build::tool_dir }, cfg::EnvVar { name: "GOVCS", value: cfg::govcs }, cfg::EnvVar { name: "GOVERSION", value: runtime::version() }]
    for i in 0..<env.length() {
        when env[i].name is {
            "GO111MODULE" => {
                if env[i].value != "on" and env[i].value != "" {
                    env[i].changed = true
                }
            }
            "GOEXPERIMENT" | "GOFLAGS" | "GOINSECURE" | "GOPACKAGESDRIVER" | "GOPRIVATE" | "GOTMPDIR" | "GOVCS" => {
                if env[i].value != "" {
                    env[i].changed = true
                }
            }
            "GOCACHE" => {
                (env[i].value, env[i].changed, _) = cache::default_dir()
            }
            "GOTOOLCHAIN" => {
                (env[i].value, env[i].changed) = cfg::env_or_and_changed("GOTOOLCHAIN", "")
            }
            "GODEBUG" => {
                env[i].changed = env[i].value != ""
            }
        }
    }
    if work::gccgo_bin != "" {
        env = env.appending(cfg::EnvVar { name: "GCCGO", value: work::gccgo_bin, changed: true })
    } else {
        env = env.appending(cfg::EnvVar { name: "GCCGO", value: work::gccgo_name, changed: work::gccgo_changed })
    }
    let (goarch, val, changed) = cfg::get_arch_env()
    if goarch != "" {
        env = env.appending(cfg::EnvVar { name: goarch, value: val, changed: changed })
    }
    let mutable cc = cfg::getenv("CC")
    let mutable cc_changed = true
    if cc == "" {
        cc_changed = false
        cc = cfg::default_cc(cfg::goos, cfg::goarch)
    }
    let mutable cxx = cfg::getenv("CXX")
    let mutable cxx_changed = true
    if cxx == "" {
        cxx_changed = false
        cxx = cfg::default_cxx(cfg::goos, cfg::goarch)
    }
    let (ar, ar_changed) = cfg::env_or_and_changed("AR", "ar")
    env = env.appending(cfg::EnvVar { name: "AR", value: ar, changed: ar_changed })
    env = env.appending(cfg::EnvVar { name: "CC", value: cc, changed: cc_changed })
    env = env.appending(cfg::EnvVar { name: "CXX", value: cxx, changed: cxx_changed })
    if cfg::build_context.cgo_enabled {
        env = env.appending(cfg::EnvVar { name: "CGO_ENABLED", value: "1", changed: cfg::cgo_changed })
    } else {
        env = env.appending(cfg::EnvVar { name: "CGO_ENABLED", value: "0", changed: cfg::cgo_changed })
    }
    return env
}

function find_env(env: [cfg::EnvVar], name: string) -> string {
    let canon = cfg::canonical_env_key(name)
    for e in env {
        if e.name == name or e.name == canon {
            return e.value
        }
    }
    if cfg::can_getenv(canon) {
        return cfg::getenv(canon)
    }
    return ""
}

// extra_env_vars returns environment variables that should not leak into child processes.
export function extra_env_vars(mutable ld: &modload::Loader) -> [cfg::EnvVar] {
    let mutable gomod = ""
    modload::init(ld)
    if ld.has_mod_root() {
        gomod = ld.mod_file_path()
    } else if ld.enabled() {
        gomod = os::DEV_NULL
    }
    ld.init_workfile()
    let mutable gowork = modload::work_file_path(ld)
    if cfg::getenv("GOWORK") == "off" {
        gowork = "off"
    }
    let mutable gobin = cfg::gobin
    if gobin == "" and cfg::modules_enabled {
        gobin = modload::bin_dir(ld)
    } else if gobin == "" {
        let gopaths = filepath::split_list(cfg::build_context.gopath)
        let (wd, err) = os::getwd()
        if err == nil and gopaths.length() > 0 {
            let mutable gopath = gopaths[0]
            for p in gopaths {
                if strings::has_prefix(wd, p) {
                    gopath = p
                    break
                }
            }
            gobin = filepath::join(gopath, "bin")
        }
    }
    return [cfg::EnvVar { name: "GOMOD", value: gomod }, cfg::EnvVar { name: "GOWORK", value: gowork }, cfg::EnvVar { name: "GOBIN", value: gobin, changed: cfg::gobin_changed }]
}

// extra_env_vars_costly returns environment variables that should not leak into child processes
// but are costly to evaluate.
export function extra_env_vars_costly(ld: &modload::Loader) -> [cfg::EnvVar] {
    let mutable b = work::new_builder("", ld.vendor_dir_or_empty)
    defer function() {
        {
            let err = b.close()
            if err != nil {
                base::fatal(err)
            }
        }
    }()
    let (cppflags, cflags, cxxflags, fflags, ldflags, err) = b.c_flags(&load::Package {})
    if err != nil {
        fmt::fprintf(os::stderr, "go: invalid cflags: %v\n", err)
        return nil
    }
    let cmd = b.gcc_cmd(".", "")
    let join = function(s: [string]) -> string {
        let (q, err) = quoted::join(s)
        if err != nil {
            return strings::join(s, " ")
        }
        return q
    }
    let mutable ret: [cfg::EnvVar] = [
        cfg::EnvVar { name: "CGO_CFLAGS", value: join(cflags) },
        cfg::EnvVar { name: "CGO_CPPFLAGS", value: join(cppflags) },
        cfg::EnvVar { name: "CGO_CXXFLAGS", value: join(cxxflags) },
        cfg::EnvVar { name: "CGO_FFLAGS", value: join(fflags) },
        cfg::EnvVar { name: "CGO_LDFLAGS", value: join(ldflags) },
        cfg::EnvVar { name: "PKG_CONFIG", value: b.pkgconfig_cmd() },
        cfg::EnvVar { name: "GOGCCFLAGS", value: join(cmd[3..]) }
    ]
    for i in 0..<ret.length() {
        let mutable ev = &ret[i]
        when ev.name is {
            "GOGCCFLAGS" => {
            }
            "CGO_CPPFLAGS" => {
                ev.changed = ev.value != ""
            }
            "PKG_CONFIG" => {
                ev.changed = ev.value != cfg::DEFAULT_PKG_CONFIG
            }
            "CGO_CXXFLAGS" | "CGO_CFLAGS" | "CGO_FFLAGS" | "CGO_LDFLAGS" => {
                ev.changed = ev.value != work::DEFAULT_C_FLAGS
            }
        }
    }
    return ret
}

// arg_key returns the KEY part of the arg KEY=VAL, or else arg itself.
function arg_key(arg: string) -> string {
    let i = strings::index(arg, "=")
    if i < 0 {
        return arg
    }
    return arg[..<i]
}

function run_env(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let module_loader = modload::new_loader()
    if *env_json and *env_u {
        base::fatalf("go: cannot use -json with -u")
    }
    if *env_json and *env_w {
        base::fatalf("go: cannot use -json with -w")
    }
    if *env_u and *env_w {
        base::fatalf("go: cannot use -u with -w")
    }
    if *env_w {
        run_env_w(args)
        return
    }
    if *env_u {
        run_env_u(args)
        return
    }
    buildcfg::check()
    if cfg::experiment_err != nil {
        base::fatal(cfg::experiment_err)
    }
    for arg in args {
        if strings::contains(arg, "=") {
            base::fatalf("go: invalid variable name %q (use -w to set variable)", arg)
        }
    }
    let mutable env = cfg::cmd_env
    env = env.extend(extra_env_vars(module_loader))
    {
        let err = fsys::init()
        if err != nil {
            base::fatal(err)
        }
    }
    let mutable need_costly = false
    if args.length() == 0 {
        need_costly = true
    } else {
        need_costly = false
        label 'check_costly:
        for arg in args {
            when arg_key(arg) is {
                "CGO_CFLAGS" | "CGO_CPPFLAGS" | "CGO_CXXFLAGS" | "CGO_FFLAGS" | "CGO_LDFLAGS" | "PKG_CONFIG" | "GOGCCFLAGS" => {
                    need_costly = true
                    break 'check_costly
                }
            }
        }
    }
    if need_costly {
        work::build_init(module_loader)
        env = env.extend(extra_env_vars_costly(module_loader))
    }
    if args.length() > 0 {
        if not (*env_changed) {
            if *env_json {
                let mutable es = ([cfg::EnvVar])::with_capacity(args.length())
                for name in args {
                    let e = cfg::EnvVar { name: name, value: find_env(env, name) }
                    es = es.appending(e)
                }
                env = es
            } else {
                for name in args {
                    fmt::printf("%s\n", find_env(env, name))
                }
                return
            }
        } else {
            let mutable es: [cfg::EnvVar] = nil
            for name in args {
                let canon = cfg::canonical_env_key(name)
                for e in env {
                    if e.name == name or e.name == canon {
                        es = es.appending(e)
                        break
                    }
                }
            }
            env = es
        }
    }
    if *env_json {
        print_env_as_json(env, *env_changed)
    } else {
        print_env(os::stdout, env, *env_changed)
    }
}

function run_env_w(args: [string]) {
    if args.length() == 0 {
        base::fatalf("go: no KEY=VALUE arguments given")
    }
    let mutable os_env = ({string: string})::new()
    for e in cfg::orig_env {
        {
            let i = strings::index(e, "=")
            if i >= 0 {
                os_env[e[..<i]] = e[i + 1..]
            }
        }
    }
    let mutable add = ({string: string})::new()
    for arg in args {
        let (mutable key, val, found) = strings::cut(arg, "=")
        if not found {
            base::fatalf("x: arguments must be KEY=VALUE: invalid argument: %s", arg)
        }
        key = cfg::canonical_env_key(key)
        {
            let err = check_env_write(key, val)
            if err != nil {
                base::fatal(err)
            }
        }
        {
            let (_, ok) = add[key]
            if ok {
                base::fatalf("go: multiple values for key: %s", key)
            }
        }
        add[key] = val
        {
            let os_val = os_env[key]
            if os_val != "" and os_val != val {
                fmt::fprintf(os::stderr, "warning: go env -w %s=... does not override conflicting OS environment variable\n", key)
            }
        }
    }
    {
        let err = check_build_config(add, nil)
        if err != nil {
            base::fatal(err)
        }
    }
    let (gotmp, ok_gotmp) = add["GOTMPDIR"]
    if ok_gotmp {
        if not filepath::is_abs(gotmp) and gotmp != "" {
            base::fatalf("go: GOTMPDIR must be an absolute path")
        }
    }
    update_env_file(add, nil)
}

function run_env_u(args: [string]) {
    if args.length() == 0 {
        base::fatalf("go: 'go env -u' requires an argument")
    }
    let mutable del = ({string: boolean})::new()
    for arg in args {
        arg = cfg::canonical_env_key(arg)
        {
            let err = check_env_write(arg, "")
            if err != nil {
                base::fatal(err)
            }
        }
        del[arg] = true
    }
    {
        let err = check_build_config(nil, del)
        if err != nil {
            base::fatal(err)
        }
    }
    update_env_file(nil, del)
}

// check_build_config checks whether the build configuration is valid
// after the specified configuration environment changes are applied.
function check_build_config(add: {string: string}, del: {string: boolean}) -> Error {
    let get = function(key: string, cur: string, def: string) -> (string, boolean) {
        {
            let (val, ok) = add[key]
            if ok {
                return (val, true)
            }
        }
        if del[key] {
            let mutable val = get_orig_env(key)
            if val == "" {
                val = def
            }
            return (val, true)
        }
        return (cur, false)
    }
    let (goos, ok_goos) = get("GOOS", cfg::goos, build::default.goos)
    let (goarch, ok_goarch) = get("GOARCH", cfg::goarch, build::default.goarch)
    if ok_goos or ok_goarch {
        {
            let err = work::check_goosarch_pair(goos, goarch)
            if err != nil {
                return err
            }
        }
    }
    let (goexperiment, ok_goexperiment) = get("GOEXPERIMENT", cfg::raw_goexperiment, buildcfg::DEFAULT_GOEXPERIMENT)
    if ok_goexperiment {
        {
            let (_, err) = buildcfg::parse_goexperiment(goos, goarch, goexperiment)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

// print_env prints the environment variables to w.
export function print_env(w: io::Writer, mutable env: [cfg::EnvVar], only_changed: boolean) {
    env = slices::clone(env)
    slices::sort_func(env, function(x: cfg::EnvVar, y: cfg::EnvVar) -> integer {
        return strings::compare(x.name, y.name)
    })
    for e in env {
        if e.name != "TERM" {
            if runtime::GOOS != "plan9" and bytes::contains(e.value as [byte], [0]) {
                base::fatalf("go: internal error: encountered null byte in environment variable %s on non-plan9 platform", e.name)
            }
            if only_changed and not e.changed {
                continue
            }
            let dname = cfg::go_to_x_env(e.name)
            when runtime::GOOS is {
                "plan9" => {
                    if strings::index_byte(e.value, '\x00') < 0 {
                        fmt::fprintf(w, "%s='%s'\n", dname, strings::replace_all(e.value, "'", "''"))
                    } else {
                        let v = strings::split(e.value, "\x00")
                        fmt::fprintf(w, "%s=(", dname)
                        for (x, s) in v {
                            if x > 0 {
                                fmt::fprintf(w, " ")
                            }
                            fmt::fprintf(w, "'%s'", strings::replace_all(s, "'", "''"))
                        }
                        fmt::fprintf(w, ")\n")
                    }
                }
                "windows" => {
                    if has_non_graphic(e.value) {
                        base::errorf("x: stripping unprintable or unescapable characters from %%%q%%", dname)
                    }
                    fmt::fprintf(w, "set %s=%s\n", dname, batch_escape(e.value))
                }
                _ => {
                    fmt::fprintf(w, "%s=%s\n", dname, shell_quote(e.value))
                }
            }
        }
    }
}

// is_windows_unquotable_rune reports whether r can't be quoted in a
// Windows "set" command.
// These characters will be replaced by the Unicode replacement character.
function is_windows_unquotable_rune(r: character) -> boolean {
    if r == '\r' or r == '\n' {
        return true
    }
    return not unicode::is_graphic(r) and not unicode::is_space(r)
}

function has_non_graphic(s: string) -> boolean {
    return strings::contains_func(s, is_windows_unquotable_rune)
}

function shell_quote(s: string) -> string {
    let mutable sb = strings::Builder {}
    sb.write_byte('\'')
    for r in s {
        if r == '\'' {
            sb.write_string("'\\''")
        } else {
            sb.write_rune(r)
        }
    }
    sb.write_byte('\'')
    return sb.string()
}

function batch_escape(s: string) -> string {
    let mutable sb = strings::Builder {}
    for r in s {
        if is_windows_unquotable_rune(r) {
            sb.write_rune(unicode::REPLACEMENT_CHAR)
            continue
        }
        when r is {
            '%' => {
                sb.write_string("%%")
            }
            '<' | '>' | '|' | '&' | '^' => {
                sb.write_byte('^')
                sb.write_rune(r)
            }
            _ => {
                sb.write_rune(r)
            }
        }
    }
    return sb.string()
}

function print_env_as_json(env: [cfg::EnvVar], only_changed: boolean) {
    let mutable m = ({string: string})::new()
    for e in env {
        if e.name == "TERM" {
            continue
        }
        if only_changed and not e.changed {
            continue
        }
        m[cfg::go_to_x_env(e.name)] = e.value
    }
    let mutable enc = json::new_encoder(os::stdout)
    enc.set_indent("", "\t")
    {
        let err = enc.encode(m)
        if err != nil {
            base::fatalf("go: %s", err)
        }
    }
}

function get_orig_env(key: string) -> string {
    for v in cfg::orig_env {
        {
            let (v, found) = strings::cut_prefix(v, key + "=")
            if found {
                return v
            }
        }
    }
    return ""
}

function check_env_write(key: string, val: string) -> Error {
    when key is {
        "GOEXE" | "GOGCCFLAGS" | "GOHOSTARCH" | "GOHOSTOS" | "GOMOD" | "GOROOT" | "GOTELEMETRY" | "GOTELEMETRYDIR" | "GOTOOLDIR" | "GOVERSION" | "GOWORK" => {
            return fmt::errorf("%s cannot be modified", key)
        }
        "GOENV" | "GODEBUG" => {
            return fmt::errorf("%s can only be set using the OS environment", key)
        }
    }
    if not cfg::can_getenv(key) {
        return fmt::errorf("unknown go command variable %s", key)
    }
    when key is {
        "GO111MODULE" => {
            when val is {
                "" | "auto" | "on" | "off" => {
                }
                _ => {
                    return fmt::errorf("invalid %s value %q", key, val)
                }
            }
        }
        "GOPATH" => {
            if strings::has_prefix(val, "~") {
                return fmt::errorf("GOPATH entry cannot start with shell metacharacter '~': %q", val)
            }
            if not filepath::is_abs(val) and val != "" {
                return fmt::errorf("GOPATH entry is relative; must be absolute path: %q", val)
            }
        }
        "GOMODCACHE" => {
            if not filepath::is_abs(val) and val != "" {
                return fmt::errorf("GOMODCACHE entry is relative; must be absolute path: %q", val)
            }
        }
        "CC" | "CXX" => {
            if val == "" {
                break
            }
            let (args, err) = quoted::split(val)
            if err != nil {
                return fmt::errorf("invalid %s: %v", key, err)
            }
            if args.length() == 0 {
                return fmt::errorf("%s entry cannot contain only space", key)
            }
            if not filepath::is_abs(args[0]) and args[0] != filepath::base(args[0]) {
                return fmt::errorf("%s entry is relative; must be absolute path: %q", key, args[0])
            }
        }
    }
    if not utf8::valid_string(val) {
        return fmt::errorf("invalid UTF-8 in %s=... value", key)
    }
    if strings::contains(val, "\x00") {
        return fmt::errorf("invalid NUL in %s=... value", key)
    }
    if strings::contains_any(val, "\v\r\n") {
        return fmt::errorf("invalid newline in %s=... value", key)
    }
    return nil
}

function read_env_file_lines(must_exist: boolean) -> [string] {
    let (file, _, mutable err) = cfg::env_file()
    if file == "" {
        if must_exist {
            base::fatalf("go: cannot find go env config: %v", err)
        }
        return nil
    }
    let mutable data: [byte] = nil
    (data, err) = os::read_file(file)
    if err != nil and (not os::is_not_exist(err) or must_exist) {
        base::fatalf("go: reading go env config: %v", err)
    }
    let mutable lines = strings::split_after(data as string, "\n")
    if lines[lines.length() - 1] == "" {
        lines = lines[..<lines.length() - 1]
    } else {
        lines[lines.length() - 1] += "\n"
    }
    return lines
}

function update_env_file(add: {string: string}, del: {string: boolean}) {
    let mutable lines = read_env_file_lines(add.length() == 0)
    let mutable prev = ({string: integer})::new()
    for (l, line) in lines {
        {
            let key = line_to_key(line)
            if key != "" {
                {
                    let (p, ok) = prev[key]
                    if ok {
                        lines[p] = ""
                    }
                }
                prev[key] = l
            }
        }
    }
    for (key, val) in add {
        {
            let (p, ok) = prev[key]
            if ok {
                lines[p] = key + "=" + val + "\n"
                add.remove(key)
            }
        }
    }
    for (key, val) in add {
        lines = lines.appending(key + "=" + val + "\n")
    }
    for key in del.keys() {
        {
            let (p, ok) = prev[key]
            if ok {
                lines[p] = ""
            }
        }
    }
    let mutable start = 0
    {
        let mutable i = 0
        while i <= lines.length() {
            if i == lines.length() or line_to_key(lines[i]) == "" {
                sort_key_values(lines[start..<i])
                start = i + 1
            }
            i += 1
        }
    }
    let (file, _, mutable err) = cfg::env_file()
    if file == "" {
        base::fatalf("go: cannot find go env config: %v", err)
    }
    let data = strings::join(lines, "") as [byte]
    err = os::write_file(file, data, 0o666)
    if err != nil {
        os::mkdir_all(filepath::dir(file), 0o777)
        err = os::write_file(file, data, 0o666)
        if err != nil {
            base::fatalf("go: writing go env config: %v", err)
        }
    }
}

// line_to_key returns the KEY part of the line KEY=VALUE or else an empty string.
function line_to_key(line: string) -> string {
    let i = strings::index(line, "=")
    if i < 0 or strings::contains(line[..<i], "#") {
        return ""
    }
    return line[..<i]
}

// sort_key_values sorts a sequence of lines by key.
// It differs from sort.Strings in that GO386= sorts after GO=.
function sort_key_values(lines: [string]) {
    sort::slice(lines, function(i: integer, j: integer) -> boolean {
        return line_to_key(lines[i]) < line_to_key(lines[j])
    })
}
