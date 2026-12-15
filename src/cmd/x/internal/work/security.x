// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Checking of compiler and linker flags.
// We must avoid flags like -fplugin=, which can allow
// arbitrary code execution during the build.
// Do not make changes here without carefully
// considering the implications.
// (That's why the code is isolated in a file named security.go.)
//
// Note that -Wl,foo means split foo on commas and pass to
// the linker, so that -Wl,-foo,bar means pass -foo bar to
// the linker. Similarly -Wa,foo for the assembler and so on.
// If any of these are permitted, the wildcard portion must
// disallow commas.
//
// Note also that GNU binutils accept any argument @foo
// as meaning "read more flags from the file foo", so we must
// guard against any command-line argument beginning with @,
// even things like "-I @foo".
// We use load.SafeArg (which is even more conservative)
// to reject these.
//
// Even worse, gcc -I@foo (one arg) turns into cc1 -I @foo (two args),
// so although gcc doesn't expand the @foo, cc1 will.
// So out of paranoia, we reject @ at the beginning of every
// flag argument that might be split into its own argument.

// X 0.0.2 — src/cmd/go/internal/work/security.x
module work

import bytes
import debug.elf
import debug.macho
import debug.pe
import debug.plan9obj
import encoding.binary
import fmt
import internal.lazyregexp
import internal.xcoff
import io
import os
import path.filepath
import regexp
import slices
import strconv
import strings
import unicode
import unicode.utf8
import cmd.x.internal.base
import cmd.x.internal.cfg
import cmd.x.internal.load
import cmd.x.internal.str

let re = lazyregexp::new

let valid_compiler_flags: [&lazyregexp::Regexp] = [
    re("-D([A-Za-z_][A-Za-z0-9_]*)(=[^@\\-]*)?"), re("-U([A-Za-z_][A-Za-z0-9_]*)"),
    re("-F([^@\\-].*)"), re("-I([^@\\-].*)"), re("-O"), re("-O([^@\\-].*)"), re("-W"),
    re("-W([^@,]+)"), re("-Wa,-mbig-obj"), re("-Wp,-D([A-Za-z_][A-Za-z0-9_]*)(=[^@,\\-]*)?"),
    re("-Wp,-U([A-Za-z_][A-Za-z0-9_]*)"), re("-ansi"),
    re("-f(no-)?asynchronous-unwind-tables"), re("-f(no-)?blocks"),
    re("-f(no-)builtin-[a-zA-Z0-9_]*"), re("-f(no-)?common"), re("-f(no-)?constant-cfstrings"),
    re("-fdebug-prefix-map=([^@]+)=([^@]+)"), re("-fdiagnostics-show-note-include-stack"),
    re("-ffile-prefix-map=([^@]+)=([^@]+)"), re("-fno-canonical-system-headers"),
    re("-f(no-)?eliminate-unused-debug-types"), re("-f(no-)?exceptions"),
    re("-f(no-)?fast-math"), re("-f(no-)?inline-functions"), re("-finput-charset=([^@\\-].*)"),
    re("-f(no-)?fat-lto-objects"), re("-f(no-)?keep-inline-dllexport"), re("-f(no-)?lto"),
    re("-fmacro-backtrace-limit=(.+)"), re("-fmessage-length=(.+)"), re("-f(no-)?modules"),
    re("-f(no-)?objc-arc"), re("-f(no-)?objc-nonfragile-abi"),
    re("-f(no-)?objc-legacy-dispatch"), re("-f(no-)?omit-frame-pointer"),
    re("-f(no-)?openmp(-simd)?"), re("-f(no-)?permissive"), re("-f(no-)?(pic|PIC|pie|PIE)"),
    re("-f(no-)?plt"), re("-f(no-)?rtti"), re("-f(no-)?split-stack"), re("-f(no-)?stack-(.+)"),
    re("-f(no-)?strict-aliasing"), re("-f(un)signed-char"), re("-f(no-)?use-linker-plugin"),
    re("-f(no-)?visibility-inlines-hidden"), re("-fsanitize=([^@\\-].*)"),
    re("-fsanitize-undefined-strip-path-components=(-)?[0-9]+"), re("-ftemplate-depth-(.+)"),
    re("-ftls-model=(global-dynamic|local-dynamic|initial-exec|local-exec)"),
    re("-fvisibility=(.+)"), re("-g([^@\\-].*)?"), re("-m32"), re("-m64"),
    re("-m(abi|arch|cpu|fpu|simd|tls-dialect|tune)=([^@\\-].*)"), re("-m(no-)?v?aes"),
    re("-marm"), re("-mcmodel=[0-9a-z-]+"), re("-mfloat-abi=([^@\\-].*)"),
    re("-m(soft|single|double)-float"), re("-mfpmath=[0-9a-z,+]*"),
    re("-m(no-)?avx[0-9a-z.]*"), re("-m(no-)?ms-bitfields"), re("-m(no-)?stack-(.+)"),
    re("-mmacosx-(.+)"), re("-m(no-)?relax"), re("-m(no-)?strict-align"),
    re("-m(no-)?(lsx|lasx|frecipe|div32|lam-bh|lamcas|ld-seq-sa)"),
    re("-mios-simulator-version-min=(.+)"), re("-miphoneos-version-min=(.+)"),
    re("-mlarge-data-threshold=[0-9]+"), re("-mtvos-simulator-version-min=(.+)"),
    re("-mtvos-version-min=(.+)"), re("-mwatchos-simulator-version-min=(.+)"),
    re("-mwatchos-version-min=(.+)"), re("-mnop-fun-dllimport"), re("-m(no-)?sse[0-9.]*"),
    re("-m(no-)?ssse3"), re("-mthumb(-interwork)?"), re("-mthreads"), re("-mwindows"),
    re("-no-canonical-prefixes"), re("--param=ssp-buffer-size=[0-9]*"),
    re("-pedantic(-errors)?"), re("-pipe"), re("-pthread"), re("--static"),
    re("-?-std=([^@\\-].*)"), re("-?-stdlib=([^@\\-].*)"), re("-w"),
    re("-x(c|c-header|cpp-output|c\\+\\+|c\\+\\+-header|c\\+\\+-cpp-output|objective-c|objective-c-header|objective-c-cpp-output|objective-c\\+\\+|objective-c\\+\\+-header|objective-c\\+\\+-cpp-output|assembler|assembler-with-cpp)"),
    re("-v")
]

let mutable valid_compiler_x_lang = re("^(c|c-header|cpp-output|c\\+\\+|c\\+\\+-header|c\\+\\+-cpp-output|objective-c|objective-c-header|objective-c-cpp-output|objective-c\\+\\+|objective-c\\+\\+-header|objective-c\\+\\+-cpp-output|assembler|assembler-with-cpp)$")

let valid_compiler_flags_with_next_arg = ["-arch", "-D", "-U", "-I", "-F", "-framework", "-include", "-isysroot", "-isystem", "-x"]

let invalid_compiler_flags: [&lazyregexp::Regexp] = [re("-gen-.*"), re("-gnat.*")]

let invalid_linker_flags: [&lazyregexp::Regexp] = [
    re("-lto_library"), re("-lazy_library"), re("-lazy_framework"), re("-load_hidden"),
    re("-library(-path)?(=.*)?"), re("-gen-.*"), re("-gnat.*"),
    re("-Wl,--warn-backrefs-exclude")
]

let valid_linker_flags: [&lazyregexp::Regexp] = [
    re("-F([^@\\-].*)"), re("-l([^@\\-:=/\\\\][^:=/\\\\]*)"), re("-L([^@\\-].*)"), re("-O"),
    re("-O([^@\\-].*)"), re("-f(no-)?(pic|PIC|pie|PIE)"), re("-f(no-)?openmp(-simd)?"),
    re("-fsanitize=([^@\\-].*)"), re("-flat_namespace"), re("-g([^@\\-].*)?"),
    re("-headerpad_max_install_names"),
    re("-m(abi|arch|cpu|fpu|simd|tls-dialect|tune)=([^@\\-].*)"), re("-mcmodel=[0-9a-z-]+"),
    re("-mfloat-abi=([^@\\-].*)"), re("-m(soft|single|double)-float"), re("-m(no-)?relax"),
    re("-m(no-)?strict-align"), re("-m(no-)?(lsx|lasx|frecipe|div32|lam-bh|lamcas|ld-seq-sa)"),
    re("-mmacosx-(.+)"), re("-mios-simulator-version-min=(.+)"),
    re("-miphoneos-version-min=(.+)"), re("-mthreads"), re("-mwindows"),
    re("-(pic|PIC|pie|PIE)"), re("-pthread"), re("-rdynamic"), re("-shared"),
    re("-?-static([-a-z0-9+]*)"), re("-?-stdlib=([^@\\-].*)"), re("-v"),
    re("-Wl,--(no-)?allow-multiple-definition"), re("-Wl,--(no-)?allow-shlib-undefined"),
    re("-Wl,--(no-)?as-needed"), re("-Wl,-Bdynamic"), re("-Wl,-berok"), re("-Wl,-Bstatic"),
    re("-Wl,-Bsymbolic-functions"), re("-Wl,-O[0-9]+"), re("-Wl,-d[ny]"),
    re("-Wl,--disable-new-dtags"), re("-Wl,-e[=,][a-zA-Z0-9]+"), re("-Wl,--enable-new-dtags"),
    re("-Wl,--end-group"), re("-Wl,--(no-)?export-dynamic"), re("-Wl,-E"),
    re("-Wl,-framework,[^,@\\-][^,]*"), re("-Wl,--hash-style=(sysv|gnu|both)"),
    re("-Wl,-headerpad_max_install_names"), re("-Wl,--no-undefined"), re("-Wl,--pop-state"),
    re("-Wl,--push-state"), re("-Wl,-R[,=]?([^@\\-,=][^,@]*$)"),
    re("-Wl,--just-symbols[=,]([^,@\\-][^,@]*)"), re("-Wl,-rpath(-link)?[=,]([^,@\\-][^,]*)"),
    re("-Wl,-s"), re("-Wl,-search_paths_first"),
    re("-Wl,-sectcreate,([^,@\\-][^,]*),([^,@\\-][^,]*),([^,@\\-][^,]*)"),
    re("-Wl,--start-group"), re("-Wl,-?-static"),
    re("-Wl,-?-subsystem,(native|windows|console|posix|xbox)"),
    re("-Wl,-syslibroot[=,]([^,@\\-][^,]*)"), re("-Wl,-undefined[=,]([^,@\\-][^,]*)"),
    re("-Wl,-?-unresolved-symbols=[^,]+"), re("-Wl,--(no-)?warn-([^,]+)"),
    re("-Wl,-?-wrap[=,][^,@\\-][^,]*"), re("-Wl(,-z,(relro|now|(no)?execstack))+"),
    re("[a-zA-Z0-9_/].*\\.(a|o|obj|dll|dylib|lib|so|tbd)"),
    re("\\./.*\\.(a|o|obj|dll|dylib|lib|so|tbd)")
]

let valid_linker_flags_with_next_arg = [
    "-arch", "-F", "-l", "-L", "-framework", "-isysroot", "-Wl,-framework", "-Wl,-rpath",
    "-Wl,-R", "-Wl,--just-symbols", "-Wl,-undefined"
]

// recombined_linker_flags_with_next_arg lists flags in validLinkerFlagsWithNextArg
// that GCC and Clang recombine with their following argument (e.g., "-l" "foo"
// becomes "-lfoo"), which must also be checked against invalidLinkerFlags.
let recombined_linker_flags_with_next_arg = ["-l"]

let valid_pkg_config_flags: [&lazyregexp::Regexp] = [
    re("--atleast-pkgconfig-version=\\d+\\.\\d+\\.\\d+"),
    re("--atleast-version=\\d+\\.\\d+\\.\\d+"), re("--cflags-only-I"), re("--cflags"),
    re("--define-prefix"), re("--define-variable=[A-Za-z_][A-Za-z0-9_]*=[^@\\-=$][^@\\-$]*"),
    re("--digraph"), re("--dont-define-prefix"), re("--dont-relocate-paths"),
    re("--dump-personality"), re("--env-only"), re("--errors-to-stdout"),
    re("--exact-version=\\d+\\.\\d+\\.\\d+"), re("--exists"),
    re("--fragment-filter=[A-Za-z_][a-zA-Z0-9_]*"), re("--ignore-conflicts"),
    re("--internal-cflags"), re("--keep-system-cflags"), re("--keep-system-libs"),
    re("--libs-only-l"), re("--libs-only-L"), re("--libs"), re("--list-all"),
    re("--list-package-names"), re("--max-version=\\d+\\.\\d+\\.\\d+"),
    re("--maximum-traverse-depth=[0-9]+"), re("--modversion"), re("--msvc-syntax"),
    re("--no-cache"), re("--no-provides"), re("--no-uninstalled"), re("--path"),
    re("--prefix-variable=[A-Za-z_][a-zA-Z0-9_]*"), re("--print-errors"),
    re("--print-provides"), re("--print-requires-private"), re("--print-requires"),
    re("--print-variables"), re("--pure"), re("--shared"), re("--short-errors"),
    re("--silence-errors"), re("--simulate"), re("--static"), re("--uninstalled"),
    re("--validate"), re("--variable=[A-Za-z_][a-zA-Z0-9_]*")
]

// has_gcc_spec_flags reports whether list contains linker flags that cause GCC's
// built-in *link_command spec to evaluate %:include(libgomp.spec) (-fopenmp or
// -fopenacc) or %:include(libsanitizer.spec) (-fsanitize=* combined with
// -static or -static-lib*).
function has_gcc_spec_flags(list: [string]) -> boolean {
    let mutable allow: &regexp::Regexp = nil
    {
        let env = cfg::getenv("CGO_LDFLAGS_ALLOW")
        if env != "" {
            (allow, _) = regexp::compile(env)
        }
    }
    return has_gcc_spec_flags_allow(list, allow)
}

function has_gcc_spec_flags_allow(list: [string], allow: &regexp::Regexp) -> boolean {
    let mutable has_sanitize = false
    let mutable has_static = false
    for arg in list {
        if match_allow(allow, arg) {
            continue
        }
        if arg == "-fopenmp" or arg == "-fopenacc" {
            return true
        }
        if strings::has_prefix(arg, "-fsanitize=") {
            has_sanitize = true
        }
        if arg == "-static" or arg == "--static" or strings::has_prefix(arg, "-static-") or strings::has_prefix(arg, "--static-") {
            has_static = true
        }
    }
    return has_sanitize and has_static
}

function match_allow(mutable allow: &regexp::Regexp, s: string) -> boolean {
    return allow != nil and allow.find_string(s) == s
}

function check_compiler_flags(name: string, source: string, list: [string]) -> Error {
    let check_overrides = true
    return check_flags(name, source, list, invalid_compiler_flags, valid_compiler_flags, nil, valid_compiler_flags_with_next_arg, check_overrides)
}

function check_linker_flags(name: string, source: string, list: [string]) -> Error {
    let check_overrides = true
    {
        let err = check_flags(name, source, list, invalid_linker_flags, valid_linker_flags, recombined_linker_flags_with_next_arg, valid_linker_flags_with_next_arg, check_overrides)
        if err != nil {
            return err
        }
    }
    let mutable allow: &regexp::Regexp = nil
    {
        let env = cfg::getenv("CGO_" + name + "_ALLOW")
        if env != "" {
            let (r, err) = regexp::compile(env)
            if err != nil {
                return fmt::errorf("parsing $CGO_%s_ALLOW: %v", name, err)
            }
            allow = r
        }
    }
    if has_gcc_spec_flags_allow(list, allow) {
        {
            let err = scan_linker_search_dir(source, ".", false, allow)
            if err != nil {
                return err
            }
        }
    }
    {
        let mutable i = 0
        while i < list.length() {
            let arg = list[i]
            when {
                strings::has_prefix(arg, "-L") => {
                    let mutable raw = arg
                    let mutable dir = arg[2..]
                    if dir == "" and i + 1 < list.length() {
                        i += 1
                        dir = list[i]
                        raw = arg + " " + dir
                    }
                    if dir != "" and not match_allow(allow, raw) and not match_allow(allow, "-L" + dir) and not match_allow(allow, dir) {
                        {
                            let err = check_linker_lib_dir(source, dir, allow)
                            if err != nil {
                                return err
                            }
                        }
                    }
                }
                arg == "-isysroot" and i + 1 < list.length() => {
                    i += 1
                    let raw = arg + " " + list[i]
                    if not match_allow(allow, raw) and not match_allow(allow, arg + list[i]) and not match_allow(allow, list[i]) {
                        {
                            let err = check_linker_sysroot(source, raw, list[i], allow)
                            if err != nil {
                                return err
                            }
                        }
                    }
                }
                arg == "-framework" and i + 1 < list.length() => {
                    i += 1
                    let raw = arg + " " + list[i]
                    if not match_allow(allow, raw) and not match_allow(allow, arg + list[i]) and not match_allow(allow, list[i]) {
                        {
                            let err = check_linker_non_path_non_file(source, raw, list[i])
                            if err != nil {
                                return err
                            }
                        }
                    }
                }
                strings::has_prefix(arg, "-Wl,") => {
                    let mutable raw = arg
                    let mutable warg = arg
                    if slices::contains(valid_linker_flags_with_next_arg, arg) and i + 1 < list.length() {
                        i += 1
                        raw = arg + " " + list[i]
                        warg = arg + "," + strings::trim_prefix(list[i], "-Wl,")
                    }
                    if not match_allow(allow, raw) and not match_allow(allow, warg) {
                        {
                            let err = check_linker_wl_flag(source, raw, warg, allow)
                            if err != nil {
                                return err
                            }
                        }
                    }
                }
                re_direct_linker_input.match_string(arg) and is_local_linker_path(arg) => {
                    if not match_allow(allow, arg) and not match_allow(allow, filepath::base(arg)) {
                        {
                            let err = check_linker_input_file(source, arg)
                            if err != nil {
                                return err
                            }
                        }
                    }
                }
            }
            i += 1
        }
    }
    return nil
}

// check_linker_sysroot verifies that the target of -isysroot or -Wl,-syslibroot
// does not name a regular file on disk, which GNU ld.bfd would treat as a
// positional linker script.
function check_linker_sysroot(source: string, flag: string, dir: string, allow: &regexp::Regexp) -> Error {
    {
        let (fi, err) = os::stat(dir)
        if err == nil and not fi.is_dir() {
            return fmt::errorf("invalid flag in %s: %s (not a directory)", source, flag)
        }
    }
    return scan_linker_search_dir(source, dir, false, allow)
}

// check_linker_non_path_non_file verifies that val (such as a framework or symbol
// name) is not a path and does not name a regular file in the current working
// directory. If a Darwin-only or symbol flag is misinterpreted by GNU ld.bfd
// (for example, -framework <val> parsed as -f ramework <val>, or -undefined
// <val> parsed as -u ndefined <val>), ld.bfd treats <val> as a positional
// input file and will execute it as a linker script if it is a regular file.
// Directories (such as "." in existing tests or subdirectories in the working
// directory that happen to share a framework or symbol name) are allowed
// because ld.bfd only parses regular files as linker scripts.
function check_linker_non_path_non_file(source: string, raw: string, val: string) -> Error {
    if strings::contains_any(val, "/\\") {
        return fmt::errorf("invalid flag in %s: %s (see https://go.dev/s/invalidflag)", source, raw)
    }
    {
        let (fi, err) = os::stat(val)
        if err == nil and not fi.is_dir() {
            return fmt::errorf("invalid flag in %s: %s (see https://go.dev/s/invalidflag)", source, raw)
        }
    }
    return nil
}

function check_linker_obj_or_dir(source: string, raw: string, val: string, allow: &regexp::Regexp) -> Error {
    if not is_local_linker_path(val) or match_allow(allow, val) or match_allow(allow, filepath::base(val)) {
        return nil
    }
    {
        let (fi, err) = os::stat(val)
        if err == nil and not fi.is_dir() {
            {
                let err = check_linker_input_file(source, val)
                if err != nil {
                    return fmt::errorf("invalid flag in %s: %s (%v)", source, raw, err)
                }
            }
        }
    }
    return nil
}

function check_linker_wl_flag(source: string, raw: string, arg: string, allow: &regexp::Regexp) -> Error {
    let mutable wargs = [arg]
    if strings::has_prefix(arg, "-Wl,--push-state,") {
        for sub in strings::split(arg, ",")[2..] {
            wargs = wargs.appending("-Wl," + sub)
        }
    }
    for warg in wargs {
        if match_allow(allow, warg) {
            continue
        }
        when {
            strings::has_prefix(warg, "-Wl,-syslibroot,") | strings::has_prefix(warg, "-Wl,-syslibroot=") => {
                let dir = warg["-Wl,-syslibroot,".length()..]
                if not match_allow(allow, dir) {
                    {
                        let err = check_linker_sysroot(source, raw, dir, allow)
                        if err != nil {
                            return err
                        }
                    }
                }
            }
            strings::has_prefix(warg, "-Wl,-framework,") => {
                {
                    let err = check_linker_non_path_non_file(source, raw, warg["-Wl,-framework,".length()..])
                    if err != nil {
                        return err
                    }
                }
            }
            strings::has_prefix(warg, "-Wl,-undefined,") | strings::has_prefix(warg, "-Wl,-undefined=") => {
                {
                    let err = check_linker_non_path_non_file(source, raw, warg["-Wl,-undefined,".length()..])
                    if err != nil {
                        return err
                    }
                }
            }
            strings::has_prefix(warg, "-Wl,--just-symbols,") | strings::has_prefix(warg, "-Wl,--just-symbols=") => {
                {
                    let err = check_linker_obj_or_dir(source, raw, warg["-Wl,--just-symbols,".length()..], allow)
                    if err != nil {
                        return err
                    }
                }
            }
            strings::has_prefix(warg, "-Wl,-R") => {
                let mutable val = warg["-Wl,-R".length()..]
                {
                    let (after, ok) = strings::cut_prefix(val, ",")
                    if ok {
                        val = after
                    } else {
                        {
                            let (after, ok) = strings::cut_prefix(val, "=")
                            if ok {
                                val = after
                            }
                        }
                    }
                }
                {
                    let err = check_linker_obj_or_dir(source, raw, val, allow)
                    if err != nil {
                        return err
                    }
                }
            }
            strings::has_prefix(warg, "-Wl,-subsystem,") => {
                if cfg::goos != "windows" {
                    {
                        let err = check_linker_non_path_non_file(source, raw, warg["-Wl,-subsystem,".length()..])
                        if err != nil {
                            return err
                        }
                    }
                }
            }
            strings::has_prefix(warg, "-Wl,-sectcreate,") => {
                let parts = strings::split_n(warg["-Wl,-sectcreate,".length()..], ",", 3)
                if parts.length() == 3 {
                    {
                        let err = check_linker_non_path_non_file(source, raw, parts[0])
                        if err != nil {
                            return err
                        }
                    }
                    {
                        let err = check_linker_non_path_non_file(source, raw, parts[1])
                        if err != nil {
                            return err
                        }
                    }
                    if cfg::goos != "darwin" and cfg::goos != "ios" {
                        {
                            let (fi, err) = os::stat(parts[2])
                            if err == nil and not fi.is_dir() {
                                return fmt::errorf("invalid flag in %s: %s (see https://go.dev/s/invalidflag)", source, raw)
                            }
                        }
                    }
                }
            }
        }
    }
    return nil
}

function trim_linker_sysroot_prefix(dir: string) -> string {
    if strings::has_prefix(dir, "=") {
        return dir[1..]
    }
    if strings::has_prefix(dir, "$SYSROOT") {
        return dir["$SYSROOT".length()..]
    }
    return dir
}

let mutable re_direct_linker_input = re("^(\\./|[a-zA-Z0-9_/]).*\\.(a|o|obj|dll|dylib|lib|so|tbd)$")

let mutable re_linker_lib_file = re("(\\.(a|o|obj|dll|dylib|lib|so|tbd)$|\\.so\\.)")

// is_local_linker_path reports whether path is local to the build (a relative
// path, or an absolute path within the working directory, module cache, or
// temp/work directory, such as from ${SRCDIR} expansion). Non-local host
// paths are outside the cmd/go threat model.
function is_local_linker_path(path: string) -> boolean {
    if not filepath::is_abs(path) {
        return true
    }
    let clean = filepath::clean(path)
    for root in ([string]) { base::cwd(), cfg::gomodcache, os::temp_dir() } {
        if root == "" {
            continue
        }
        if str::has_file_path_prefix(clean, filepath::clean(root)) {
            return true
        }
        {
            let (real_root, err) = filepath::eval_symlinks(root)
            if err == nil {
                {
                    let (real_clean, err) = filepath::eval_symlinks(clean)
                    if err == nil and str::has_file_path_prefix(real_clean, real_root) {
                        return true
                    }
                }
            }
        }
    }
    return false
}

function check_linker_spec_dir(source: string, dir: string) -> Error {
    let mutable allow: &regexp::Regexp = nil
    {
        let env = cfg::getenv("CGO_LDFLAGS_ALLOW")
        if env != "" {
            (allow, _) = regexp::compile(env)
        }
    }
    return scan_linker_search_dir(source, dir, false, allow)
}

function check_linker_lib_dir(source: string, dir: string, allow: &regexp::Regexp) -> Error {
    return scan_linker_search_dir(source, dir, true, allow)
}

// scan_linker_search_dir walks the directory rooted at dir and looks for .spec files,
// which can inject arbitrary linker flags, or cause execution of arbitrary
// commands. When checkLibs is true, it also validates library and object files in
// the directory via checkLinkerInputFile to reject GNU ld linker scripts and
// objects with embedded linker options or LTO sections.
// When GCC evaluates %:include(libgomp.spec) or %:include(libsanitizer.spec),
// which can be caused by -fopenmp, -fopenacc, or -fsanitize=..., it looks for the specific
// spec file in a number of places, including the current working directory and
// sysroot or -L directories. GCC uses a search strategy that looks for target-triple
// directories and GCC version directories inside of these directories, but since
// we don't want to hard code those values, we use a much less targeted approach,
// and just walk the directory looking for a spec file. In theory this can cause
// failure when we find a spec file that GCC wouldn't load, but it seems better to
// be safe here.
function scan_linker_search_dir(source: string, raw_dir: string, check_libs: boolean, allow: &regexp::Regexp) -> Error {
    let dir = trim_linker_sysroot_prefix(raw_dir)
    if dir == "" or not is_local_linker_path(dir) {
        return nil
    }
    let mutable visited = ({string: boolean})::new()
    let mutable check_tree: (string) -> Error = nil
    check_tree = function(mutable root: string) -> Error {
        {
            let (abs, err) = filepath::abs(root)
            if err == nil {
                root = abs
            } else {
                root = filepath::clean(root)
            }
        }
        if not is_local_linker_path(root) {
            return nil
        }
        {
            let (resolved, err) = filepath::eval_symlinks(root)
            if err == nil {
                root = resolved
            }
        }
        if visited[root] or not is_local_linker_path(root) {
            return nil
        }
        visited[root] = true
        {
            let (fi, err) = os::stat(root)
            if err != nil or not fi.is_dir() {
                return nil
            }
        }
        return filepath::walk_dir(root, function(path: string, d: os::DirEntry, err: Error) -> Error {
            if err != nil {
                return nil
            }
            if d.is_dir() {
                if path != root and not is_local_linker_path(path) {
                    return filepath::skip_dir
                }
                return nil
            }
            if d.type() & os::MODE_SYMLINK != 0 {
                {
                    let (fi, err) = os::stat(path)
                    if err == nil and fi.is_dir() {
                        return check_tree(path)
                    }
                }
            }
            let lower = strings::to_lower(d.name())
            if lower == "specs" or strings::has_suffix(lower, ".spec") {
                if not match_allow(allow, path) and not match_allow(allow, d.name()) {
                    return fmt::errorf("disallowed GCC spec file in %s: %s", source, path)
                }
            }
            if check_libs and re_linker_lib_file.match_string(lower) {
                if not match_allow(allow, path) and not match_allow(allow, d.name()) {
                    {
                        let err = check_linker_input_file(source, path)
                        if err != nil {
                            return err
                        }
                    }
                }
            }
            return nil
        })
    }
    {
        let err = check_tree(dir)
        if err != nil {
            return err
        }
    }
    if not check_libs {
        return nil
    }
    let mutable abs_dir = filepath::clean(dir)
    {
        let (abs, err) = filepath::abs(dir)
        if err == nil {
            abs_dir = abs
        }
    }
    let mutable bases = [abs_dir]
    {
        let (mutable resolved, err) = filepath::eval_symlinks(abs_dir)
        if err == nil {
            {
                let (abs, err) = filepath::abs(resolved)
                if err == nil {
                    resolved = abs
                }
            }
            if resolved != abs_dir {
                bases = bases.appending(resolved)
            }
        }
    }
    for base in bases {
        {
            let parent = filepath::dir(base)
            if parent == base or filepath::dir(parent) == parent {
                continue
            }
        }
        for sub in ([string]) { "lib", "lib32", "lib64", "libx32" } {
            {
                let err = check_tree(filepath::join(base, "..", sub))
                if err != nil {
                    return err
                }
            }
        }
    }
    return nil
}

// check_linker_input_file verifies that an existing linker input or .syso file
// is a valid binary object/archive (or macOS .tbd stub) rather than a GNU ld
// linker script, and does not contain embedded linker flags (unallowlisted
// .drectve directives, LC_LINKER_OPTION, or LTO IR sections).
function check_linker_input_file(source: string, path: string) -> Error {
    let (mutable f, mutable err) = os::open(path)
    if err != nil {
        if os::is_not_exist(err) {
            return nil
        }
        return err
    }
    defer f.close()
    let mutable fi: os::FileInfo = nil
    (fi, err) = f.stat()
    if err != nil {
        return err
    }
    if strings::has_suffix(strings::to_lower(path), ".tbd") and source != ".syso" {
        let hdr: [byte; 256] = ([byte; 256])::zero()
        let (n, _) = f.read(hdr[..])
        let s = strings::trim_space(hdr[..<n] as string)
        if not strings::has_prefix(s, "---") and not strings::has_prefix(s, "{") {
            return fmt::errorf("invalid .tbd file in %s: %s", source, path)
        }
        return nil
    }
    return check_linker_object_region(source, path, io::new_section_reader(f, 0, fi.size()), 0)
}

// is_disallowed_lto_section reports whether name is a section that triggers LTO
// code generation during linking. Note that passive embedded LLVM bitcode
// sections (.llvmbc and .llvmcmd, or Mach-O __LLVM,__bitcode and __LLVM,__cmdline
// emitted by clang -fembed-bitcode and rustc -C embed-bitcode=yes inside native
// relocatable object files) are ignored by ld/lld/ld64 unless LTO is active and
// are therefore permitted; standalone LLVM bitcode files and .llvm.lto
// (SHT_LLVM_LTO) sections remain disallowed.
function is_disallowed_lto_section(name: string) -> boolean {
    return strings::has_prefix(name, ".gnu.lto_") or strings::has_prefix(name, ".gnu.debuglto_") or strings::has_prefix(name, ".llvm.lto")
}

function is_coff_machine(mach: uint16) -> boolean {
    when mach is {
        pe::IMAGE_FILE_MACHINE_I386 | pe::IMAGE_FILE_MACHINE_AMD64 | pe::IMAGE_FILE_MACHINE_ARM | pe::IMAGE_FILE_MACHINE_ARMNT | pe::IMAGE_FILE_MACHINE_ARM64 | pe::IMAGE_FILE_MACHINE_LOONGARCH32 | pe::IMAGE_FILE_MACHINE_LOONGARCH64 | pe::IMAGE_FILE_MACHINE_RISCV32 | pe::IMAGE_FILE_MACHINE_RISCV64 | pe::IMAGE_FILE_MACHINE_RISCV128 => {
            return true
        }
    }
    return false
}

// CoffReaderAt wraps an io.SectionReader so debug/pe.NewFile's initial 96-byte
// DOS-header probe succeeds on valid headerless COFF .o files smaller than 96 bytes.
struct CoffReaderAt {
    r: &io::SectionReader,
}

export function (mutable c: CoffReaderAt).read_at(p: [byte], off: int64) -> (integer, Error) {
    if off == 0 and p.length() == 96 and c.r.size() >= 20 and c.r.size() < 96 {
        p.clear()
        {
            let (_, err) = c.r.read_at(p[..<c.r.size()], 0)
            if err != nil {
                return (0, err)
            }
        }
        return (p.length(), nil)
    }
    return c.r.read_at(p, off)
}

function check_linker_archive(source: string, path: string, mutable r: &io::SectionReader, depth: integer) -> Error {
    if source == ".syso" {
        return fmt::errorf("archive not allowed as .syso in %s: %s", source, path)
    }
    let mutable off = 8 as int64
    let mutable member_idx = 0
    let mutable slash_count = 0
    let mutable saw_long_names = false
    let arhdr: [byte; 60] = ([byte; 60])::zero()
    while off + 60 <= r.size() {
        {
            let (_, err) = r.read_at(arhdr[..], off)
            if err != nil {
                return fmt::errorf("malformed archive in %s: %s", source, path)
            }
        }
        if arhdr[58] != '`' or arhdr[59] != '\n' {
            return fmt::errorf("malformed archive header in %s: %s", source, path)
        }
        let name = strings::trim_space(arhdr[0..<16] as string)
        let size_str = strings::trim_space(arhdr[48..<58] as string)
        let (sz, err) = strconv::parse_int(size_str, 10, 64)
        if err != nil or sz < 0 or off + 60 + sz > r.size() {
            return fmt::errorf("malformed archive member size in %s: %s", source, path)
        }
        off += 60
        when {
            name == "__.SYMDEF" or name == "__.SYMDEF SORTED" => {
                if member_idx != 0 {
                    return fmt::errorf("unexpected archive symbol table member %q in %s: %s", name, source, path)
                }
            }
            name == "/" => {
                if member_idx != slash_count or slash_count >= 2 or saw_long_names {
                    return fmt::errorf("unexpected archive symbol table member %q in %s: %s", name, source, path)
                }
                if slash_count == 0 {
                    {
                        let err = check_archive_first_linker_member(source, path, r, off, sz)
                        if err != nil {
                            return err
                        }
                    }
                } else {
                    {
                        let err = check_pe_second_linker_member(source, path, r, off, sz)
                        if err != nil {
                            return err
                        }
                    }
                }
                slash_count += 1
            }
            name == "//" => {
                if member_idx != slash_count or saw_long_names {
                    return fmt::errorf("unexpected archive string table member in %s: %s", source, path)
                }
                saw_long_names = true
                if sz >= 4 {
                    {
                        let err = check_linker_object_region(source, path, io::new_section_reader(r, off, sz), depth + 1)
                        if err == nil {
                            return fmt::errorf("binary object disguised as archive string table in %s: %s", source, path)
                        } else if strings::contains(err.error(), "disallowed") {
                            return err
                        }
                    }
                }
            }
            strings::has_prefix(name, "#1/") => {
                let (name_len, err) = strconv::parse_int(name[3..], 10, 64)
                if err != nil or name_len <= 0 or name_len > 4096 or name_len > sz {
                    return fmt::errorf("malformed BSD archive member in %s: %s", source, path)
                }
                let name_bytes = ([byte])::with_length(name_len)
                {
                    let (_, err) = io::read_full(io::new_section_reader(r, off, name_len), name_bytes)
                    if err != nil {
                        return fmt::errorf("malformed BSD archive member name in %s: %s", source, path)
                    }
                }
                let real_name = strings::trim_right(name_bytes as string, "\x00")
                let is_symdef = member_idx == 0 and (real_name == "__.SYMDEF" or real_name == "__.SYMDEF SORTED")
                if not is_symdef {
                    if sz <= name_len {
                        return fmt::errorf("empty BSD archive member in %s: %s", source, path)
                    }
                    {
                        let err = check_linker_object_region(source, path, io::new_section_reader(r, off + name_len, sz - name_len), depth + 1)
                        if err != nil {
                            return err
                        }
                    }
                }
            }
            _ => {
                if sz <= 0 {
                    return fmt::errorf("empty archive member in %s: %s", source, path)
                }
                {
                    let err = check_linker_object_region(source, path, io::new_section_reader(r, off, sz), depth + 1)
                    if err != nil {
                        return err
                    }
                }
            }
        }
        off += sz
        if off & 1 != 0 {
            off += 1
        }
        member_idx += 1
    }
    if off != r.size() {
        return fmt::errorf("truncated or trailing data in archive in %s: %s", source, path)
    }
    return nil
}

// check_archive_first_linker_member validates the SVR4/GNU/PE first "/" archive
// symbol table member. When resolving a symbol from "/", linkers seek directly
// to the recorded file offset without checking the target member's header name.
// The big-endian symbol count check (4+4*numSyms <= sz) rejects binary object
// headers starting with a non-zero byte (\x7fELF, Mach-O, MZ, COFF); we also
// explicitly reject the PE short import header magic (00 00 ff ff, which would
// otherwise parse as numSyms = 65535).
function check_archive_first_linker_member(source: string, path: string, mutable r: &io::SectionReader, off: int64, sz: int64) -> Error {
    if sz == 0 {
        return nil
    }
    if sz < 4 {
        return fmt::errorf("malformed archive symbol table in %s: %s", source, path)
    }
    let shdr: [byte; 4] = ([byte; 4])::zero()
    {
        let (_, err) = r.read_at(shdr[..], off)
        if err != nil {
            return fmt::errorf("malformed archive symbol table in %s: %s", source, path)
        }
    }
    if shdr == ([byte; 4]) { 0, 0, 0xff, 0xff } {
        return fmt::errorf("binary object disguised as archive symbol table in %s: %s", source, path)
    }
    let num_syms = binary::big_endian.uint32(shdr[..]) as int64
    if 4 + 4 * num_syms > sz {
        return fmt::errorf("malformed archive symbol table in %s: %s", source, path)
    }
    return nil
}

// check_pe_second_linker_member validates the optional second "/" linker member in
// a Microsoft PE/COFF archive (which lists little-endian member count, member
// file offsets, symbol count, and symbol indices). The numMembers <= r.Size()/60
// bound rejects binary object headers disguised as a second "/" member.
function check_pe_second_linker_member(source: string, path: string, mutable r: &io::SectionReader, off: int64, sz: int64) -> Error {
    if sz < 8 {
        return fmt::errorf("malformed PE archive second linker member in %s: %s", source, path)
    }
    let mhdr: [byte; 8] = ([byte; 8])::zero()
    {
        let (_, err) = r.read_at(mhdr[..], off)
        if err != nil {
            return fmt::errorf("malformed PE archive second linker member in %s: %s", source, path)
        }
    }
    let num_members = binary::little_endian.uint32(mhdr[0..<4]) as int64
    if num_members > r.size() / 60 or 4 + 4 * num_members + 4 > sz {
        return fmt::errorf("malformed PE archive second linker member in %s: %s", source, path)
    }
    let sym_count_buf: [byte; 4] = ([byte; 4])::zero()
    {
        let (_, err) = r.read_at(sym_count_buf[..], off + 4 + 4 * num_members)
        if err != nil {
            return fmt::errorf("malformed PE archive second linker member in %s: %s", source, path)
        }
    }
    let num_syms = binary::little_endian.uint32(sym_count_buf[..]) as int64
    if 4 + 4 * num_members + 4 + 2 * num_syms > sz {
        return fmt::errorf("malformed PE archive second linker member in %s: %s", source, path)
    }
    return nil
}

// check_pe_import_object validates a PE short import library member
// (IMPORT_OBJECT_HEADER: Sig1=0x0000, Sig2=0xFFFF, Version=0 followed by
// null-terminated symbol and DLL name strings, which cannot contain .drectve).
function check_pe_import_object(source: string, path: string, mutable r: &io::SectionReader) -> Error {
    if r.size() < 20 {
        return fmt::errorf("invalid PE import object header in %s: %s", source, path)
    }
    let hdr: [byte; 20] = ([byte; 20])::zero()
    {
        let (_, err) = r.read_at(hdr[..], 0)
        if err != nil {
            return fmt::errorf("invalid PE import object header in %s: %s", source, path)
        }
    }
    let mach = binary::little_endian.uint16(hdr[6..<8])
    if not is_coff_machine(mach) {
        return fmt::errorf("invalid PE import object machine %#x in %s: %s", mach, source, path)
    }
    let size_of_data = binary::little_endian.uint32(hdr[12..<16])
    if size_of_data < 4 or size_of_data > 1 << 20 or 20 + (size_of_data as int64) != r.size() {
        return fmt::errorf("invalid PE import object size in %s: %s", source, path)
    }
    let flags = binary::little_endian.uint16(hdr[18..<20])
    let typ = flags & 0x3
    let name_type = (flags >> 2) & 0x7
    if typ > 2 or name_type > 3 or flags >> 5 != 0 {
        return fmt::errorf("invalid PE import object type flags %#x in %s: %s", flags, source, path)
    }
    let data = ([byte])::with_length(size_of_data)
    {
        let (_, err) = io::read_full(io::new_section_reader(r, 20, size_of_data as int64), data)
        if err != nil {
            return fmt::errorf("cannot read PE import object data in %s: %s: %v", source, path, err)
        }
    }
    let sep = bytes::index_byte(data, 0)
    if sep <= 0 or sep >= data.length() - 2 or data[data.length() - 1] != 0 or bytes::index_byte(data[sep + 1..<data.length() - 1], 0) >= 0 {
        return fmt::errorf("invalid PE import object strings in %s: %s", source, path)
    }
    return nil
}

function check_linker_big_archive(source: string, path: string, mutable r: &io::SectionReader, depth: integer) -> Error {
    if source == ".syso" {
        return fmt::errorf("archive not allowed as .syso in %s: %s", source, path)
    }
    if r.size() < 128 {
        return fmt::errorf("malformed AIX big archive header in %s: %s", source, path)
    }
    let fhdr: [byte; 128] = ([byte; 128])::zero()
    {
        let (_, err) = r.read_at(fhdr[..], 0)
        if err != nil {
            return fmt::errorf("malformed AIX big archive header in %s: %s", source, path)
        }
    }
    let parse_dec = function(b: [byte]) -> (int64, Error) {
        return strconv::parse_int(strings::trim_space(b as string), 10, 64)
    }
    let (mutable off, mutable err) = parse_dec(fhdr[68..<88])
    if err != nil or off < 0 or (off > 0 and off < 128) or off > r.size() {
        return fmt::errorf("malformed AIX big archive first member offset in %s: %s", source, path)
    }
    if off == 0 {
        return nil
    }
    let mutable lastoff: int64 = 0
    (lastoff, err) = parse_dec(fhdr[88..<108])
    if err != nil or lastoff < off or lastoff > r.size() {
        return fmt::errorf("malformed AIX big archive last member offset in %s: %s", source, path)
    }
    let mhdr: [byte; 112] = ([byte; 112])::zero()
    loop {
        if off + 112 > r.size() {
            return fmt::errorf("malformed AIX big archive member header in %s: %s", source, path)
        }
        {
            let (_, err) = r.read_at(mhdr[..], off)
            if err != nil {
                return fmt::errorf("malformed AIX big archive member header in %s: %s", source, path)
            }
        }
        let (sz, mutable err) = parse_dec(mhdr[0..<20])
        if err != nil or sz < 0 {
            return fmt::errorf("malformed AIX big archive member size in %s: %s", source, path)
        }
        let mutable namlen: int64 = 0
        (namlen, err) = parse_dec(mhdr[108..<112])
        if err != nil or namlen <= 0 or namlen > 4096 {
            return fmt::errorf("malformed AIX big archive member name length in %s: %s", source, path)
        }
        let mutable fileoff = off + 112 + namlen
        if fileoff & 1 != 0 {
            fileoff += 1
        }
        let fmag: [byte; 2] = ([byte; 2])::zero()
        if fileoff + 2 > r.size() or sz > r.size() - (fileoff + 2) {
            return fmt::errorf("malformed AIX big archive member bounds in %s: %s", source, path)
        }
        {
            let (_, err) = r.read_at(fmag[..], fileoff)
            if err != nil or fmag[0] != '`' or fmag[1] != '\n' {
                return fmt::errorf("malformed AIX big archive member magic in %s: %s", source, path)
            }
        }
        fileoff += 2
        if namlen > 0 {
            if sz == 0 {
                return fmt::errorf("empty AIX big archive member in %s: %s", source, path)
            }
            {
                let err = check_linker_object_region(source, path, io::new_section_reader(r, fileoff, sz), depth + 1)
                if err != nil {
                    return err
                }
            }
        }
        if off == lastoff {
            break
        }
        let mutable nextoff: int64 = 0
        (nextoff, err) = parse_dec(mhdr[20..<40])
        if err != nil or nextoff < fileoff + sz or nextoff > lastoff {
            return fmt::errorf("malformed AIX big archive next member offset in %s: %s", source, path)
        }
        off = nextoff
    }
    return nil
}

// has_coff_control_before_comment reports whether buf contains a non-whitespace C0
// control/null byte (or DEL) before any "/*" linker-script block comment can open.
// This rejects ASCII polyglot linker scripts starting with a COFF machine magic
// such as "db" (0x6264) or "dP" (0x5064) while allowing COFF objects with >= 256 sections.
function has_coff_control_before_comment(buf: [byte]) -> boolean {
    {
        let mutable i = 0
        while i < buf.length() {
            if i + 1 < buf.length() and buf[i] == '/' and buf[i + 1] == '*' {
                return false
            }
            if buf[i] < 0x09 or (buf[i] > 0x0d and buf[i] < 0x20) or buf[i] == 0x7f {
                return true
            }
            i += 1
        }
    }
    return false
}

function check_linker_object_region(source: string, path: string, mutable r: &io::SectionReader, depth: integer) -> Error {
    if depth > 4 {
        return fmt::errorf("nested archive/fat object too deep in %s: %s", source, path)
    }
    let hdr: [byte; 64] = ([byte; 64])::zero()
    let (n, _) = io::read_full(r, hdr[..])
    if n < 4 {
        return fmt::errorf("invalid object file in %s: %s", source, path)
    }
    let buf = hdr[..<n]
    if bytes::has_prefix(buf, "!<arch>\n" as [byte]) {
        return check_linker_archive(source, path, r, depth)
    }
    if bytes::has_prefix(buf, "<bigaf>\n" as [byte]) {
        return check_linker_big_archive(source, path, r, depth)
    }
    if source != ".syso" and n >= 6 and binary::little_endian.uint16(buf[0..<2]) == 0x0000 and binary::little_endian.uint16(buf[2..<4]) == 0xffff and binary::little_endian.uint16(buf[4..<6]) == 0 {
        return check_pe_import_object(source, path, r)
    }
    let mach = binary::little_endian.uint16(buf[0..<2])
    let is_mz = bytes::has_prefix(buf, "MZ" as [byte]) and source != ".syso" and binary::little_endian.uint16(buf[2..<4]) < 0x200
    let is_coff = not is_mz and n >= 20 and is_coff_machine(mach) and has_coff_control_before_comment(buf[..<20])
    if is_coff or is_mz {
        let mutable coff_base: int64 = 0
        if is_mz {
            if n < 0x40 {
                return fmt::errorf("invalid PE DOS header in %s: %s", source, path)
            }
            let signoff = binary::little_endian.uint32(buf[0x3c..<0x40]) as int64
            if signoff < 0 or signoff + 4 > r.size() {
                return fmt::errorf("invalid PE signature offset in %s: %s", source, path)
            }
            coff_base = signoff + 4
        }
        let mutable r_at: io::ReaderAt = r
        if not is_mz {
            r_at = CoffReaderAt { r: r }
        }
        let (pf, err) = pe::new_file(r_at)
        if err != nil {
            return fmt::errorf("invalid PE/COFF object in %s: %s: %v", source, path, err)
        }
        if not is_coff_machine(pf.file_header.machine) or (is_mz and pf.optional_header == nil) or pf.sections.length() == 0 {
            return fmt::errorf("invalid PE/COFF header or missing sections in %s: %s", source, path)
        }
        let hdr_end = coff_base + 20 + (pf.file_header.size_of_optional_header as int64) + (pf.file_header.number_of_sections as int64) * 40
        if hdr_end > r.size() {
            return fmt::errorf("truncated PE/COFF section table in %s: %s", source, path)
        }
        if pf.file_header.pointer_to_symbol_table != 0 {
            let sym_off = pf.file_header.pointer_to_symbol_table as int64
            let sym_end = sym_off + (pf.file_header.number_of_symbols as int64) * 18
            if sym_off < hdr_end or sym_end > r.size() {
                return fmt::errorf("invalid PE/COFF symbol table bounds in %s: %s", source, path)
            }
        }
        for sec in pf.sections {
            if sec.section_header.offset != 0 {
                let sec_end = (sec.section_header.offset as int64) + (sec.section_header.size as int64)
                if sec_end > r.size() or (sec.section_header.size > 0 and sec.section_header.offset as int64 < hdr_end) {
                    return fmt::errorf("invalid PE/COFF section %q bounds in %s: %s", sec.section_header.name, source, path)
                }
            }
            let sec_name = strings::trim_space(sec.section_header.name)
            if is_disallowed_lto_section(sec_name) {
                return fmt::errorf("disallowed LTO section %q in %s: %s", sec_name, source, path)
            }
            if sec_name == ".drectve" {
                if sec.section_header.size == 0 or sec.section_header.size > 1 << 20 {
                    return fmt::errorf("suspicious .drectve section size (%d) in %s: %s", sec.section_header.size, source, path)
                }
                let (data, err) = sec.data()
                if err != nil {
                    return fmt::errorf("cannot read .drectve section in %s: %s: %v", source, path, err)
                }
                {
                    let err = check_drectve_directives(source, path, data)
                    if err != nil {
                        return err
                    }
                }
            }
        }
        return nil
    }
    let magic_le = binary::little_endian.uint32(buf[0..<4])
    let magic_be = binary::big_endian.uint32(buf[0..<4])
    if magic_le == macho::MAGIC32 or magic_le == macho::MAGIC64 or magic_be == macho::MAGIC32 or magic_be == macho::MAGIC64 {
        let (mf, err) = macho::new_file(r)
        if err != nil {
            return fmt::errorf("invalid Mach-O object in %s: %s: %v", source, path, err)
        }
        for l in mf.loads {
            {
                let raw = l.raw()
                if raw.length() >= 4 and mf.byte_order.uint32(raw[..<4]) == 0x2d {
                    {
                        let err = check_mach_o_linker_option(source, path, mf.byte_order, raw)
                        if err != nil {
                            return err
                        }
                    }
                }
            }
            {
                let (seg, ok) = try_as<&macho::Segment>(l)
                if ok {
                    if seg.segment_header.name == "__GNU_LTO" {
                        return fmt::errorf("disallowed LTO segment %q in %s: %s", seg.segment_header.name, source, path)
                    }
                }
            }
        }
        for sec in mf.sections {
            if sec.section_header.seg == "__GNU_LTO" or is_disallowed_lto_section(sec.section_header.name) {
                return fmt::errorf("disallowed LTO section %s,%s in %s: %s", sec.section_header.seg, sec.section_header.name, source, path)
            }
        }
        return nil
    }
    if magic_be == macho::MAGIC_FAT {
        if n < 8 {
            return fmt::errorf("truncated universal Mach-O header in %s: %s", source, path)
        }
        let nfat = binary::big_endian.uint32(buf[4..<8]) as integer
        if nfat <= 0 or nfat > 32 {
            return fmt::errorf("invalid universal Mach-O arch count in %s: %s", source, path)
        }
        let sr = io::new_section_reader(r, 8, (nfat as int64) * 20)
        {
            let mutable i = 0
            while i < nfat {
                let mutable fa = macho::FatArchHeader {}
                {
                    let err = binary::read(sr, binary::big_endian, &fa)
                    if err != nil {
                        return fmt::errorf("truncated universal Mach-O arch header in %s: %s", source, path)
                    }
                }
                let slice_off = fa.offset as int64
                let slice_sz = fa.size as int64
                if slice_off < 0 or slice_sz <= 0 or slice_off + slice_sz > r.size() {
                    return fmt::errorf("invalid universal Mach-O slice bounds in %s: %s", source, path)
                }
                {
                    let err = check_linker_object_region(source, path, io::new_section_reader(r, slice_off, slice_sz), depth + 1)
                    if err != nil {
                        return err
                    }
                }
                i += 1
            }
        }
        return nil
    }
    if bytes::has_prefix(buf, elf::ELFMAG as [byte]) {
        let (ef, err) = elf::new_file(r)
        if err != nil {
            return fmt::errorf("invalid ELF object in %s: %s: %v", source, path, err)
        }
        if ef.file_header.type == elf::ET_REL and ef.sections.length() == 0 {
            return fmt::errorf("ELF relocatable object missing section headers in %s: %s", source, path)
        }
        for sec in ef.sections {
            if sec.section_header.type == 0x6fff4c01 or sec.section_header.type == 0x6fff4c04 {
                return fmt::errorf("disallowed ELF embedded linker options section in %s: %s", source, path)
            }
            if sec.section_header.type == 0x6fff4c0c {
                return fmt::errorf("disallowed LLVM LTO section in %s: %s", source, path)
            }
            if is_disallowed_lto_section(sec.section_header.name) {
                return fmt::errorf("disallowed LTO section %q in %s: %s", sec.section_header.name, source, path)
            }
        }
        return nil
    }
    let magic_be16 = binary::big_endian.uint16(buf[0..<2])
    if magic_be16 == xcoff::U802_TOCMAGIC or magic_be16 == xcoff::U64_TOCMAGIC {
        {
            let (_, err) = xcoff::new_file(r)
            if err != nil {
                return fmt::errorf("invalid XCOFF object in %s: %s: %v", source, path, err)
            }
        }
        return nil
    }
    if magic_be == plan9obj::MAGIC386 or magic_be == plan9obj::MAGIC_AMD64 or magic_be == plan9obj::MAGIC_ARM {
        {
            let (_, err) = plan9obj::new_file(r)
            if err != nil {
                return fmt::errorf("invalid Plan 9 object in %s: %s: %v", source, path, err)
            }
        }
        return nil
    }
    if bytes::has_prefix(buf, "\x00asm\x01\x00\x00\x00" as [byte]) {
        return nil
    }
    return fmt::errorf("invalid linker input file in %s: %s (unrecognized binary format)", source, path)
}

// check_mach_o_linker_option validates an LC_LINKER_OPTION (0x2d) load command,
// allowing safe library (-l<name>) and framework (-framework/-weak_framework <name>)
// auto-link directives emitted by Clang (-fmodules) and Rust/Swift staticlibs
// while rejecting arbitrary linker flags (such as -lto_library or -lazy_library).
function check_mach_o_linker_option(source: string, path: string, bo: binary::ByteOrder, raw: [byte]) -> Error {
    if raw.length() < 12 {
        return fmt::errorf("malformed LC_LINKER_OPTION in %s: %s", source, path)
    }
    let count = bo.uint32(raw[8..<12])
    if count == 0 or count > 2 {
        return fmt::errorf("disallowed LC_LINKER_OPTION in %s: %s", source, path)
    }
    let mutable rest = raw[12..]
    let mutable opts = ([string])::with_capacity(count)
    for _ in 0..<count {
        let nul = bytes::index_byte(rest, 0)
        if nul <= 0 {
            return fmt::errorf("disallowed LC_LINKER_OPTION in %s: %s", source, path)
        }
        opts = opts.appending(rest[..<nul] as string)
        rest = rest[nul + 1..]
    }
    for b in rest {
        if b != 0 {
            return fmt::errorf("disallowed LC_LINKER_OPTION in %s: %s", source, path)
        }
    }
    when opts.length() is {
        1 => {
            let arg = opts[0]
            if not strings::has_prefix(arg, "-l") or arg.length() <= 2 or not load::safe_arg(arg[2..]) or strings::contains_any(arg[2..], ":=/\\") {
                return fmt::errorf("disallowed LC_LINKER_OPTION %q in %s: %s", arg, source, path)
            }
            for re in invalid_linker_flags {
                if re.find_string(arg) == arg {
                    return fmt::errorf("disallowed LC_LINKER_OPTION %q in %s: %s", arg, source, path)
                }
            }
            return nil
        }
        2 => {
            if (opts[0] == "-framework" or opts[0] == "-weak_framework") and load::safe_arg(opts[1]) {
                {
                    let err = check_linker_non_path_non_file(source, opts[0] + " " + opts[1], opts[1])
                    if err == nil {
                        return nil
                    }
                }
            }
            return fmt::errorf("disallowed LC_LINKER_OPTION %q in %s: %s", strings::join(opts, " "), source, path)
        }
    }
    return fmt::errorf("disallowed LC_LINKER_OPTION in %s: %s", source, path)
}

// check_drectve_directives validates the content of a COFF .drectve section,
// allowlisting known-safe MSVC and MinGW linker directives while rejecting
// anything that could inject dangerous linker behavior (e.g. --plugin, -T,
// --script, -L, --library-path, --dynamic-linker).
function check_drectve_directives(source: string, path: string, data: [byte]) -> Error {
    let mutable content = strings::trim_prefix(data as string, "\xef\xbb\xbf")
    content = strings::trim_right(content, "\x00 \t\r\n")
    if content == "" {
        return nil
    }
    let tokens = tokenize_drectve(content)
    for tok in tokens {
        if not is_allowed_drectve(tok) {
            return fmt::errorf("disallowed .drectve directive %q in %s: %s", tok, source, path)
        }
    }
    return nil
}

const DRECTVE_SPACE = " \t\r\n\v\f\x00"

function tokenize_drectve(mutable s: string) -> [string] {
    let mutable tokens: [string] = nil
    s = strings::trim_left(s, DRECTVE_SPACE)
    while s.length() > 0 {
        let mutable tok = strings::Builder {}
        let mutable in_quote = false
        let mutable i = 0
        while i < s.length() {
            if s[i] == '"' {
                in_quote = not in_quote
                i += 1
                continue
            }
            if not in_quote and strings::index_byte(DRECTVE_SPACE, s[i]) >= 0 {
                break
            }
            tok.write_byte(s[i])
            i += 1
        }
        if tok.len() > 0 {
            tokens = tokens.appending(tok.string())
        }
        s = strings::trim_left(s[i..], DRECTVE_SPACE)
    }
    return tokens
}

let mutable re_drectve_safe_name = lazyregexp::new("^[a-zA-Z0-9_.][a-zA-Z0-9_.+\\-@$=]*$")

function is_allowed_drectve(tok: string) -> boolean {
    if strings::contains_any(tok, "\r\n\v\f\x00") {
        return false
    }
    let mutable norm = strings::to_upper(tok)
    if strings::has_prefix(norm, "-") and not strings::has_prefix(norm, "--") {
        norm = "/" + norm[1..]
    }
    if strings::has_prefix(norm, "/DEFAULTLIB:") or strings::has_prefix(norm, "/DISALLOWLIB:") or strings::has_prefix(norm, "/EXPORT:") or strings::has_prefix(norm, "/INCLUDE:") or strings::has_prefix(norm, "/ALTERNATENAME:") or strings::has_prefix(norm, "/MERGE:") or strings::has_prefix(norm, "/SECTION:") or strings::has_prefix(norm, "/ALIGNCOMM:") or strings::has_prefix(norm, "/EXCLUDE-SYMBOLS:") or strings::has_prefix(norm, "/FAILIFMISMATCH:") or strings::has_prefix(norm, "/MANIFESTDEPENDENCY:") {
        let mutable val = tok[strings::index_byte(tok, ':') + 1..]
        val = strings::trim(val, "\"")
        if val == "" {
            return false
        }
        if strings::contains_any(val, "/\\") and not strings::has_prefix(norm, "/MANIFESTDEPENDENCY:") {
            return false
        }
        if (strings::has_prefix(norm, "/DEFAULTLIB:") or strings::has_prefix(norm, "/DISALLOWLIB:")) and (strings::contains(val, ":") or strings::has_prefix(val, "@")) {
            return false
        }
        if strings::contains(val, "..") {
            return false
        }
        return true
    }
    if norm == "/NODEFAULTLIB" {
        return true
    }
    if strings::has_prefix(norm, "/NODEFAULTLIB:") {
        let val = strings::trim(tok[strings::index_byte(tok, ':') + 1..], "\"")
        return val != "" and not strings::contains_any(val, "/\\:") and not strings::has_prefix(val, "@") and not strings::contains(val, "..")
    }
    if norm == "/SAFESEH" or norm == "/SAFESEH:NO" {
        return true
    }
    if norm == "/GUARD:CF" or norm == "/GUARD:NO" or norm == "/GUARD:EHCONT" or norm == "/GUARD:LONGJMP" {
        return true
    }
    if norm == "/DYNAMICBASE" or norm == "/DYNAMICBASE:NO" or norm == "/NXCOMPAT" or norm == "/NXCOMPAT:NO" or norm == "/CETCOMPAT" or norm == "/CETCOMPAT:NO" or norm == "/HIGHENTROPYVA" or norm == "/HIGHENTROPYVA:NO" or norm == "/LARGEADDRESSAWARE" or norm == "/LARGEADDRESSAWARE:NO" or norm == "/TSAWARE" or norm == "/TSAWARE:NO" or norm == "/EXPORT-ALL-SYMBOLS" or norm == "/EXCLUDE-ALL-SYMBOLS" {
        return true
    }
    if strings::has_prefix(tok, "-l") and tok.length() > 2 {
        let lib_name = tok[2..]
        return re_drectve_safe_name.match_string(lib_name) and not strings::contains(lib_name, "..")
    }
    when tok is {
        "--enable-auto-import" | "--disable-auto-import" | "--enable-runtime-pseudo-reloc" | "--disable-runtime-pseudo-reloc" | "--enable-stdcall-fixup" | "--disable-stdcall-fixup" | "--export-all-symbols" | "--exclude-all-symbols" => {
            return true
        }
    }
    return false
}

function check_pkg_config_flags(name: string, source: string, list: [string]) -> Error {
    let check_overrides = false
    return check_flags(name, source, list, nil, valid_pkg_config_flags, nil, nil, check_overrides)
}

function valid_pkg_config_name(pkg: string) -> boolean {
    if not load::safe_arg(pkg) or not utf8::valid_string(pkg) {
        return false
    }
    if strings::contains_any(pkg, "/\\:") or strings::contains(pkg, "..") {
        return false
    }
    let fields = strings::fields_func(pkg, function(r: character) -> boolean {
        return r == ',' or unicode::is_space(r)
    })
    if fields.length() == 0 {
        return false
    }
    for field in fields {
        let lower = strings::to_lower(field)
        if strings::has_suffix(lower, ".pc") {
            return false
        }
        for i in 0..<lower.length() {
            if strings::index_byte("<>=!", lower[i]) >= 0 and strings::has_suffix(lower[..<i], ".pc") {
                return false
            }
        }
    }
    return true
}

// check_compiler_flags_for_internal_link returns an error if 'list'
// contains a flag or flags that may not be fully supported by
// internal linking (meaning that we should punt the link to the
// external linker).
function check_compiler_flags_for_internal_link(name: string, source: string, list: [string]) -> Error {
    let check_overrides = false
    {
        let err = check_flags(name, source, list, invalid_compiler_flags, valid_compiler_flags, nil, valid_compiler_flags_with_next_arg, check_overrides)
        if err != nil {
            return err
        }
    }
    for fl in list {
        if strings::has_prefix(fl, "-flto") {
            return fmt::errorf("flag %q triggers external linking", fl)
        }
        if fl == "-static" or fl == "--static" {
            return fmt::errorf("flag %q triggers external linking", fl)
        }
    }
    return nil
}

// check_linker_flags_for_internal_link returns an error if 'list'
// contains linker flags that are not compatible with internal linking.
function check_linker_flags_for_internal_link(name: string, source: string, list: [string]) -> Error {
    let check_overrides = false
    {
        let err = check_flags(name, source, list, invalid_linker_flags, valid_linker_flags, recombined_linker_flags_with_next_arg, valid_linker_flags_with_next_arg, check_overrides)
        if err != nil {
            return err
        }
    }
    for fl in list {
        if fl == "-static" or fl == "--static" or fl == "-Wl,-static" or fl == "-Wl,--static" or fl == "-Wl,-Bstatic" {
            return fmt::errorf("flag %q triggers external linking", fl)
        }
    }
    return nil
}

function check_flags(name: string, source: string, list: [string], invalid: [&lazyregexp::Regexp], valid: [&lazyregexp::Regexp], recombine_next: [string], valid_next: [string], check_overrides: boolean) -> Error {
    let mutable allow: &regexp::Regexp = nil
    let mutable disallow: &regexp::Regexp = nil
    if check_overrides {
        {
            let env = cfg::getenv("CGO_" + name + "_ALLOW")
            if env != "" {
                let (r, err) = regexp::compile(env)
                if err != nil {
                    return fmt::errorf("parsing $CGO_%s_ALLOW: %v", name, err)
                }
                allow = r
            }
        }
        {
            let env = cfg::getenv("CGO_" + name + "_DISALLOW")
            if env != "" {
                let (r, err) = regexp::compile(env)
                if err != nil {
                    return fmt::errorf("parsing $CGO_%s_DISALLOW: %v", name, err)
                }
                disallow = r
            }
        }
    }
    label 'args:
    let mutable i = 0
    while i < list.length() {
        let arg = list[i]
        if match_allow(disallow, arg) {
            jump 'bad
        }
        if slices::contains(valid_next, arg) and i + 1 < list.length() {
            let next = list[i + 1]
            if match_allow(disallow, next) or match_allow(disallow, arg + " " + next) or match_allow(disallow, arg + next) {
                jump 'bad
            }
            if match_allow(allow, arg + " " + next) or match_allow(allow, arg + next) {
                i += 1
                i += 1
                continue 'args
            }
        } else if match_allow(allow, arg) {
            i += 1
            continue 'args
        }
        for re in invalid {
            if re.find_string(arg) == arg {
                jump 'bad
            }
        }
        for re in valid {
            {
                let match = re.find_string(arg)
                if match == arg {
                    i += 1
                    continue 'args
                } else if strings::has_prefix(arg, "-Wl,--push-state,") {
                    let args = strings::split(arg, ",")
                    for a in args[1..] {
                        a = "-Wl," + a
                        let mutable found: boolean = false
                        for re in valid {
                            if re.find_string(a) == a {
                                found = true
                                break
                            }
                        }
                        if not found {
                            jump 'bad
                        }
                        for re in invalid {
                            if re.find_string(a) == a {
                                jump 'bad
                            }
                        }
                    }
                    i += 1
                    continue 'args
                }
            }
        }
        if slices::contains(recombine_next, arg) and i + 1 < list.length() {
            let combined = arg + list[i + 1]
            if disallow != nil and disallow.find_string(combined) == combined {
                jump 'bad
            }
            if allow == nil or allow.find_string(combined) != combined {
                for re in invalid {
                    if re.find_string(combined) == combined {
                        jump 'bad
                    }
                }
            }
        }
        for x in valid_next {
            if arg == x {
                if arg == "-x" {
                    if i + 1 < list.length() and valid_compiler_x_lang.match_string(list[i + 1]) {
                        i += 1
                        i += 1
                        continue 'args
                    }
                    if i + 1 < list.length() {
                        return fmt::errorf("invalid flag in %s: %s %s (see https://go.dev/s/invalidflag)", source, arg, list[i + 1])
                    }
                    return fmt::errorf("invalid flag in %s: %s without argument (see https://go.dev/s/invalidflag)", source, arg)
                }
                if strings::has_prefix(arg, "-Wl,") {
                    if i + 1 < list.length() and strings::has_prefix(list[i + 1], "-Wl,") and load::safe_arg(list[i + 1][4..]) and not strings::contains(list[i + 1][4..], ",") {
                        i += 1
                        i += 1
                        continue 'args
                    }
                    if arg == "-Wl,-R" and i + 1 < list.length() and load::safe_arg(list[i + 1]) {
                        i += 1
                        i += 1
                        continue 'args
                    }
                    if i + 1 < list.length() {
                        return fmt::errorf("invalid flag in %s: %s %s (see https://go.dev/s/invalidflag)", source, arg, list[i + 1])
                    }
                    return fmt::errorf("invalid flag in %s: %s without argument (see https://go.dev/s/invalidflag)", source, arg)
                }
                if arg == "-l" {
                    if i + 1 < list.length() and load::safe_arg(list[i + 1]) and not strings::contains_any(list[i + 1], ":=/\\") {
                        i += 1
                        i += 1
                        continue 'args
                    }
                    if i + 1 < list.length() {
                        return fmt::errorf("invalid flag in %s: %s %s (see https://go.dev/s/invalidflag)", source, arg, list[i + 1])
                    }
                    return fmt::errorf("invalid flag in %s: %s without argument (see https://go.dev/s/invalidflag)", source, arg)
                }
                if i + 1 < list.length() and load::safe_arg(list[i + 1]) {
                    i += 1
                    i += 1
                    continue 'args
                }
                if i + 1 < list.length() and arg == "-I" {
                    if (strings::has_prefix(list[i + 1], "=") or strings::has_prefix(list[i + 1], "$SYSROOT")) and load::safe_arg(list[i + 1][1..]) {
                        i += 1
                        i += 1
                        continue 'args
                    }
                }
                if i + 1 < list.length() {
                    return fmt::errorf("invalid flag in %s: %s %s (see https://go.dev/s/invalidflag)", source, arg, list[i + 1])
                }
                return fmt::errorf("invalid flag in %s: %s without argument (see https://go.dev/s/invalidflag)", source, arg)
            }
        }
        label 'bad:
        return fmt::errorf("invalid flag in %s: %s (see https://go.dev/s/invalidflag)", source, arg)
        i += 1
    }
    return nil
}
