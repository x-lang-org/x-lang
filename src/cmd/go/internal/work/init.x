// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Build initialization (after flag parsing).

// X 0.0.1 — src/cmd/go/internal/work/init.x
module work

import bytes
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.fsys
import cmd.go.internal.modload
import cmd.internal.quoted
import fmt
import internal.platform
import os
import os.exec
import path.filepath
import regexp
import runtime
import slices
import strconv
import sync

let mutable build_init_started = false

// makeCfgChangedEnv is the environment to set to
// override the current environment for GOOS, GOARCH, and the GOARCH-specific
// architecture environment variable to the configuration used by
// the go command. They may be different because go tool <tool> for builtin
// tools need to be built using the host configuration, so the configuration
// used will be changed from that set in the environment. It is clipped
// so its can append to it without changing it.
let mutable cfg_changed_env: [string]

function make_cfg_changed_env() -> [string] {
    let mutable env: [string] = nil
    if cfg::getenv("GOOS") != cfg::goos {
        env = env.appending("GOOS=" + cfg::goos)
    }
    if cfg::getenv("GOARCH") != cfg::goarch {
        env = env.appending("GOARCH=" + cfg::goarch)
    }
    {
        let (archenv, val, changed) = cfg::get_arch_env()
        if changed {
            env = env.appending(archenv + "=" + val)
        }
    }
    return slices::clip(env)
}

export function build_init(ld: &modload::Loader) {
    if build_init_started {
        base::fatalf("go: internal error: work.BuildInit called more than once")
    }
    build_init_started = true
    base::at_exit(close_builders)
    modload::init(ld)
    instrument_init()
    build_mode_init()
    init_compiler_concurrency_pool()
    cfg_changed_env = make_cfg_changed_env()
    {
        let err = fsys::init()
        if err != nil {
            base::fatal(err)
        }
    }
    {
        let (from, replaced) = fsys::dir_contains_replacement(cfg::gomodcache)
        if replaced {
            base::fatalf("go: overlay contains a replacement for %s. Files beneath GOMODCACHE (%s) must not be replaced.", from, cfg::gomodcache)
        }
    }
    if cfg::build_pkgdir != "" and not filepath::is_abs(cfg::build_pkgdir) {
        let (p, err) = filepath::abs(cfg::build_pkgdir)
        if err != nil {
            fmt::fprintf(os::stderr, "go: evaluating -pkgdir: %v\n", err)
            base::set_exit_status(2)
            base::exit()
        }
        cfg::build_pkgdir = p
    }
    if cfg::build_p <= 0 {
        base::fatalf("go: -p must be a positive integer: %v\n", cfg::build_p)
    }
    for key in (([string]) { "CC", "CXX", "FC" }) {
        let value = cfg::getenv(key)
        let (args, err) = quoted::split(value)
        if err != nil {
            base::fatalf("go: %s environment variable could not be parsed: %v", key, err)
        }
        if args.length() == 0 {
            continue
        }
        let path = args[0]
        if not filepath::is_abs(path) and path != filepath::base(path) {
            base::fatalf("go: %s environment variable is relative; must be absolute path: %s\n", key, path)
        }
    }
    if cfg::build_cover_mode == "" {
        cfg::build_cover_mode = "set"
        if cfg::build_race {
            cfg::build_cover_mode = "atomic"
        }
    }
    if cfg::build_race and cfg::build_cover_mode != "atomic" {
        base::fatalf("-covermode must be \"atomic\", not %q, when -race is enabled", cfg::build_cover_mode)
    }
}

// fuzz_instrument_flags returns compiler flags that enable fuzzing instrumentation
// on supported platforms.
// On unsupported platforms, fuzzInstrumentFlags returns nil, meaning no
// instrumentation is added. 'go test -fuzz' still works without coverage,
// but it generates random inputs without guidance, so it's much less effective.
function fuzz_instrument_flags() -> [string] {
    if not platform::fuzz_instrumented(cfg::goos, cfg::goarch) {
        return nil
    }
    return ["-d=libfuzzer"]
}

function instrument_init() {
    if not cfg::build_race and not cfg::build_m_san and not cfg::build_a_san {
        return
    }
    if cfg::build_race and cfg::build_m_san {
        fmt::fprintf(os::stderr, "go: may not use -race and -msan simultaneously\n")
        base::set_exit_status(2)
        base::exit()
    }
    if cfg::build_race and cfg::build_a_san {
        fmt::fprintf(os::stderr, "go: may not use -race and -asan simultaneously\n")
        base::set_exit_status(2)
        base::exit()
    }
    if cfg::build_m_san and cfg::build_a_san {
        fmt::fprintf(os::stderr, "go: may not use -msan and -asan simultaneously\n")
        base::set_exit_status(2)
        base::exit()
    }
    if cfg::build_m_san and not platform::m_san_supported(cfg::goos, cfg::goarch) {
        fmt::fprintf(os::stderr, "-msan is not supported on %s/%s\n", cfg::goos, cfg::goarch)
        base::set_exit_status(2)
        base::exit()
    }
    if cfg::build_race and not platform::race_detector_supported(cfg::goos, cfg::goarch) {
        fmt::fprintf(os::stderr, "-race is not supported on %s/%s\n", cfg::goos, cfg::goarch)
        base::set_exit_status(2)
        base::exit()
    }
    if cfg::build_a_san and not platform::a_san_supported(cfg::goos, cfg::goarch) {
        fmt::fprintf(os::stderr, "-asan is not supported on %s/%s\n", cfg::goos, cfg::goarch)
        base::set_exit_status(2)
        base::exit()
    }
    if cfg::build_a_san {
        {
            let err = compiler_required_asan_version()
            if err != nil {
                fmt::fprintf(os::stderr, "%v\n", err)
                base::set_exit_status(2)
                base::exit()
            }
        }
    }
    let mutable mode = "race"
    if cfg::build_m_san {
        mode = "msan"
        if cfg::build_buildmode == "default" and (cfg::goos != "linux" or cfg::goarch != "amd64") {
            cfg::build_buildmode = "pie"
        }
    }
    if cfg::build_a_san {
        mode = "asan"
    }
    let mode_flag = "-" + mode
    if not cfg::build_context.cgo_enabled and (cfg::goos != "darwin" or cfg::build_a_san or cfg::build_m_san) {
        if runtime::GOOS != cfg::goos or runtime::GOARCH != cfg::goarch {
            fmt::fprintf(os::stderr, "go: %s requires cgo\n", mode_flag)
        } else {
            fmt::fprintf(os::stderr, "go: %s requires cgo; enable cgo by setting CGO_ENABLED=1\n", mode_flag)
        }
        base::set_exit_status(2)
        base::exit()
    }
    forced_gcflags = forced_gcflags.appending(mode_flag)
    forced_ldflags = forced_ldflags.appending(mode_flag)
    if cfg::build_context.install_suffix != "" {
        cfg::build_context.install_suffix += "_"
    }
    cfg::build_context.install_suffix += mode
    cfg::build_context.tool_tags = cfg::build_context.tool_tags.appending(mode)
}

function build_mode_init() {
    let gccgo = cfg::build_toolchain_name == "gccgo"
    let mutable codegen_arg: string = ""
    when cfg::build_buildmode is {
        "archive" => {
            pkgs_filter = pkgs_not_main
        }
        "c-archive" => {
            pkgs_filter = one_main_pkg
            if gccgo {
                codegen_arg = "-fPIC"
            } else {
                when cfg::goos is {
                    "darwin" | "ios" => {
                        when cfg::goarch is {
                            "arm64" => {
                                codegen_arg = "-shared"
                            }
                        }
                    }
                    "dragonfly" | "freebsd" | "illumos" | "linux" | "netbsd" | "openbsd" | "solaris" => {
                        codegen_arg = "-shared"
                    }
                }
            }
            cfg::exe_suffix = ".a"
            ld_buildmode = "c-archive"
        }
        "c-shared" => {
            pkgs_filter = one_main_pkg
            if gccgo {
                codegen_arg = "-fPIC"
            } else {
                when cfg::goos is {
                    "linux" | "android" | "freebsd" => {
                        codegen_arg = "-shared"
                    }
                    "windows" => {
                        cfg::exe_suffix = ""
                    }
                }
            }
            ld_buildmode = "c-shared"
        }
        "default" => {
            ld_buildmode = "exe"
            if platform::default_pie(cfg::goos, cfg::goarch, cfg::build_race) {
                ld_buildmode = "pie"
                if cfg::goos != "windows" and not gccgo {
                    codegen_arg = "-shared"
                }
            }
        }
        "exe" => {
            pkgs_filter = pkgs_main
            ld_buildmode = "exe"
            if cfg::build_o != "" {
                pkgs_filter = one_main_pkg
            }
        }
        "pie" => {
            if cfg::build_race and not platform::default_pie(cfg::goos, cfg::goarch, cfg::build_race) {
                base::fatalf("-buildmode=pie not supported when -race is enabled on %s/%s", cfg::goos, cfg::goarch)
            }
            if gccgo {
                codegen_arg = "-fPIE"
            } else {
                when cfg::goos is {
                    "aix" | "windows" => {
                    }
                    _ => {
                        codegen_arg = "-shared"
                    }
                }
            }
            ld_buildmode = "pie"
        }
        "shared" => {
            pkgs_filter = pkgs_not_main
            if gccgo {
                codegen_arg = "-fPIC"
            } else {
                codegen_arg = "-dynlink"
            }
            if cfg::build_o != "" {
                base::fatalf("-buildmode=shared and -o not supported together")
            }
            ld_buildmode = "shared"
        }
        "plugin" => {
            pkgs_filter = one_main_pkg
            if gccgo {
                codegen_arg = "-fPIC"
            } else {
                codegen_arg = "-dynlink"
            }
            cfg::exe_suffix = ".so"
            ld_buildmode = "plugin"
        }
        _ => {
            base::fatalf("buildmode=%s not supported", cfg::build_buildmode)
        }
    }
    if cfg::build_buildmode != "default" and not platform::build_mode_supported(cfg::build_toolchain_name, cfg::build_buildmode, cfg::goos, cfg::goarch) {
        base::fatalf("-buildmode=%s not supported on %s/%s\n", cfg::build_buildmode, cfg::goos, cfg::goarch)
    }
    if cfg::build_linkshared {
        if not platform::build_mode_supported(cfg::build_toolchain_name, "shared", cfg::goos, cfg::goarch) {
            base::fatalf("-linkshared not supported on %s/%s\n", cfg::goos, cfg::goarch)
        }
        if gccgo {
            codegen_arg = "-fPIC"
        } else {
            forced_asmflags = forced_asmflags.appending_all(["-D=GOBUILDMODE_shared=1", "-linkshared"])
            codegen_arg = "-dynlink"
            forced_gcflags = forced_gcflags.appending("-linkshared")
            forced_ldflags = forced_ldflags.appending_all(["-linkshared", "-w"])
        }
    }
    if codegen_arg != "" {
        if gccgo {
            forced_gccgoflags = ([string]) { codegen_arg }.extend(forced_gccgoflags)
        } else {
            forced_asmflags = ([string]) { codegen_arg }.extend(forced_asmflags)
            forced_gcflags = ([string]) { codegen_arg }.extend(forced_gcflags)
        }
        if cfg::build_buildmode != "default" or cfg::build_linkshared {
            if cfg::build_context.install_suffix != "" {
                cfg::build_context.install_suffix += "_"
            }
            cfg::build_context.install_suffix += codegen_arg[1..]
        }
    }
    when cfg::build_mod is {
        "" => {
        }
        "readonly" | "vendor" | "mod" => {
            if not cfg::modules_enabled and not base::in_goflags("-mod") {
                base::fatalf("build flag -mod=%s only valid when using modules", cfg::build_mod)
            }
        }
        _ => {
            base::fatalf("-mod=%s not supported (can be '', 'mod', 'readonly', or 'vendor')", cfg::build_mod)
        }
    }
    if not cfg::modules_enabled {
        if cfg::mod_cache_rw and not base::in_goflags("-modcacherw") {
            base::fatalf("build flag -modcacherw only valid when using modules")
        }
        if cfg::mod_file != "" and not base::in_goflags("-mod") {
            base::fatalf("build flag -modfile only valid when using modules")
        }
    }
}

struct Version {
    name: string,
    major: integer,
    minor: integer,
}

let mutable compiler: struct { export once: sync::Once, version: Version, err: Error }

// compiler_version detects the version of $(go env CC).
// It returns a non-nil error if the compiler matches a known version schema but
// the version could not be parsed, or if $(go env CC) could not be determined.
function compiler_version() -> (Version, Error) {
    compiler.once.do(function() {
        compiler.err = function() -> Error {
            compiler.version.name = "unknown"
            let cc = os::getenv("CC")
            let mutable cmd = exec::command(cc, "--version")
            cmd.env = cmd.environ().appending("LANG=C")
            let (out, mutable err) = cmd.output()
            if err != nil {
                return err
            }
            let mutable match: [[byte]] = nil
            if bytes::has_prefix(out, "gcc" as [byte]) {
                compiler.version.name = "gcc"
                let mutable cmd = exec::command(cc, "-v")
                cmd.env = cmd.environ().appending("LANG=C")
                let (out, err) = cmd.combined_output()
                if err != nil {
                    return err
                }
                let mutable gcc_re = regexp::must_compile("gcc version (\\d+)\\.(\\d+)")
                match = gcc_re.find_submatch(out)
            } else {
                let mutable clang_re = regexp::must_compile("clang version (\\d+)\\.(\\d+)")
                {
                    match = clang_re.find_submatch(out)
                    if match.length() > 0 {
                        compiler.version.name = "clang"
                    }
                }
            }
            if match.length() < 3 {
                return nil
            }
            {
                (compiler.version.major, err) = strconv::atoi(match[1] as string)
                if err != nil {
                    return err
                }
            }
            {
                (compiler.version.minor, err) = strconv::atoi(match[2] as string)
                if err != nil {
                    return err
                }
            }
            return nil
        }()
    })
    return (compiler.version, compiler.err)
}

// compiler_required_asan_version is a copy of the function defined in
// cmd/cgo/internal/testsanitizers/cc_test.go
// compilerRequiredAsanVersion reports whether the compiler is the version
// required by Asan.
function compiler_required_asan_version() -> Error {
    let (compiler, err) = compiler_version()
    if err != nil {
        return fmt::errorf("-asan: the version of $(go env CC) could not be parsed")
    }
    when compiler.name is {
        "gcc" => {
            if runtime::GOARCH == "ppc64le" and compiler.major < 9 {
                return fmt::errorf("-asan is not supported with %s compiler %d.%d\n", compiler.name, compiler.major, compiler.minor)
            }
            if compiler.major < 7 {
                return fmt::errorf("-asan is not supported with %s compiler %d.%d\n", compiler.name, compiler.major, compiler.minor)
            }
        }
        "clang" => {
            if compiler.major < 9 {
                return fmt::errorf("-asan is not supported with %s compiler %d.%d\n", compiler.name, compiler.major, compiler.minor)
            }
        }
        _ => {
            return fmt::errorf("-asan: C compiler is not gcc or clang")
        }
    }
    return nil
}
