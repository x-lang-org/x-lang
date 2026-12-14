// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/work/build.go
module work

import context
import errors
import flag
import fmt
import go.build
import os
import path.filepath
import runtime
import strconv
import strings
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.fsys
import cmd.go.internal.load
import cmd.go.internal.modload
import cmd.go.internal.search
import cmd.go.internal.trace
import cmd.internal.pathcache

export let mutable cmd_build = &base::Command { usage_line: "go build [-o output] [build flags] [packages]", short: "compile packages and dependencies", long: "\nBuild compiles the packages named by the import paths,\nalong with their dependencies, but it does not install the results.\n\nIf the arguments to build are a list of .go files from a single directory,\nbuild treats them as a list of source files specifying a single package.\n\nWhen compiling packages, build ignores files that end in '_test.go'.\n\nWhen compiling a single main package, build writes the resulting\nexecutable to an output file named after the last non-major-version\ncomponent of the package import path. The '.exe' suffix is added\nwhen writing a Windows executable.\nSo 'go build example/sam' writes 'sam' or 'sam.exe'.\n'go build example.com/foo/v2' writes 'foo' or 'foo.exe', not 'v2.exe'.\n\nWhen compiling a package from a list of .go files, the executable\nis named after the first source file.\n'go build ed.go rx.go' writes 'ed' or 'ed.exe'.\n\nWhen compiling multiple packages or a single non-main package,\nbuild compiles the packages but discards the resulting object,\nserving only as a check that the packages can be built.\n\nThe -o flag forces build to write the resulting executable or object\nto the named output file or directory, instead of the default behavior described\nin the last two paragraphs. If the named output is an existing directory or\nends with a slash or backslash, then any resulting executables\nwill be written to that directory.\n\nThe build flags are shared by the build, clean, get, install, list, run,\nand test commands:\n\n\t-C dir\n\t\tChange to dir before running the command.\n\t\tAny files named on the command line are interpreted after\n\t\tchanging directories.\n\t\tIf used, this flag must be the first one in the command line.\n\t-a\n\t\tforce rebuilding of packages that are already up-to-date.\n\t-n\n\t\tprint the commands but do not run them.\n\t-p n\n\t\tthe number of programs, such as build commands or\n\t\ttest binaries, that can be run in parallel.\n\t\tThe default is GOMAXPROCS, normally the number of CPUs available.\n\t-race\n\t\tenable data race detection.\n\t\tSupported only on darwin/amd64, darwin/arm64, freebsd/amd64, linux/amd64,\n\t\tlinux/arm64 (only for 48-bit VMA), linux/ppc64le, linux/riscv64 and\n\t\twindows/amd64.\n\t-msan\n\t\tenable interoperation with memory sanitizer.\n\t\tSupported only on linux/amd64, linux/arm64, linux/loong64, freebsd/amd64\n\t\tand only with Clang/LLVM as the host C compiler.\n\t\tPIE build mode will be used on all platforms except linux/amd64.\n\t-asan\n\t\tenable interoperation with address sanitizer.\n\t\tSupported only on linux/arm64, linux/amd64, linux/loong64.\n\t\tSupported on linux/amd64 or linux/arm64 and only with GCC 7 and higher\n\t\tor Clang/LLVM 9 and higher.\n\t\tAnd supported on linux/loong64 only with Clang/LLVM 16 and higher.\n\t-cover\n\t\tenable code coverage instrumentation.\n\t-covermode set,count,atomic\n\t\tset the mode for coverage analysis.\n\t\tThe default is \"set\" unless -race is enabled,\n\t\tin which case it is \"atomic\".\n\t\tThe values:\n\t\tset: bool: does this statement run?\n\t\tcount: int: how many times does this statement run?\n\t\tatomic: int: count, but correct in multithreaded tests;\n\t\t\tsignificantly more expensive.\n\t\tSets -cover.\n\t-coverpkg pattern1,pattern2,pattern3\n\t\tFor a build that targets package 'main' (e.g. building a Go\n\t\texecutable), apply coverage analysis to each package whose\n\t\timport path matches the patterns. The default is to apply\n\t\tcoverage analysis to packages in the main Go module. See\n\t\t'go help packages' for a description of package patterns.\n\t\tSets -cover.\n\t-v\n\t\tprint the names of packages as they are compiled.\n\t-work\n\t\tprint the name of the temporary work directory and\n\t\tdo not delete it when exiting.\n\t-x\n\t\tprint the commands.\n\t-asmflags '[pattern=]arg list'\n\t\targuments to pass on each go tool asm invocation.\n\t-buildmode mode\n\t\tbuild mode to use. See 'go help buildmode' for more.\n\t-buildvcs\n\t\tWhether to stamp binaries with version control information\n\t\t(\"true\", \"false\", or \"auto\"). By default (\"auto\"), version control\n\t\tinformation is stamped into a binary if the main package, the main module\n\t\tcontaining it, and the current directory are all in the same repository.\n\t\tUse -buildvcs=false to always omit version control information, or\n\t\t-buildvcs=true to error out if version control information is available but\n\t\tcannot be included due to a missing tool or ambiguous directory structure.\n\t-compiler name\n\t\tname of compiler to use, as in runtime.Compiler (gccgo or gc).\n\t-gccgoflags '[pattern=]arg list'\n\t\targuments to pass on each gccgo compiler/linker invocation.\n\t-gcflags '[pattern=]arg list'\n\t\targuments to pass on each go tool compile invocation.\n\t-installsuffix suffix\n\t\ta suffix to use in the name of the package installation directory,\n\t\tin order to keep output separate from default builds.\n\t\tIf using the -race flag, the install suffix is automatically set to race\n\t\tor, if set explicitly, has _race appended to it. Likewise for the -msan\n\t\tand -asan flags. Using a -buildmode option that requires non-default compile\n\t\tflags has a similar effect.\n\t-json\n\t\tEmit build output in JSON suitable for automated processing.\n\t\tSee 'go help buildjson' for the encoding details.\n\t-ldflags '[pattern=]arg list'\n\t\targuments to pass on each go tool link invocation.\n\t-linkshared\n\t\tbuild code that will be linked against shared libraries previously\n\t\tcreated with -buildmode=shared.\n\t-mod mode\n\t\tmodule download mode to use: readonly, vendor, or mod.\n\t\tBy default, if a vendor directory is present and the go version in go.mod\n\t\tis 1.14 or higher, the go command acts as if -mod=vendor were set.\n\t\tOtherwise, the go command acts as if -mod=readonly were set.\n\t\tSee https://go.dev/ref/mod#build-commands for details.\n\t-modcacherw\n\t\tleave newly-created directories in the module cache read-write\n\t\tinstead of making them read-only.\n\t-modfile file\n\t\tin module aware mode, read (and possibly write) an alternate go.mod\n\t\tfile instead of the one in the module root directory. A file named\n\t\t\"go.mod\" must still be present in order to determine the module root\n\t\tdirectory, but it is not accessed. When -modfile is specified, an\n\t\talternate go.sum file is also used: its path is derived from the\n\t\t-modfile flag by trimming the \".mod\" extension and appending \".sum\".\n\t-overlay file\n\t\tread a JSON config file that provides an overlay for build operations.\n\t\tThe file is a JSON object with a single field, named 'Replace', that\n\t\tmaps each disk file path (a string) to its backing file path, so that\n\t\ta build will run as if the disk file path exists with the contents\n\t\tgiven by the backing file paths, or as if the disk file path does not\n\t\texist if its backing file path is empty. Support for the -overlay flag\n\t\thas some limitations: importantly, cgo files included from outside the\n\t\tinclude path must be in the same directory as the Go package they are\n\t\tincluded from, overlays will not appear when binaries and tests are\n\t\trun through go run and go test respectively, and files beneath\n\t\tGOMODCACHE may not be replaced.\n\t-pgo file\n\t\tspecify the file path of a profile for profile-guided optimization (PGO).\n\t\tWhen the special name \"auto\" is specified, for each main package in the\n\t\tbuild, the go command selects a file named \"default.pgo\" in the package's\n\t\tdirectory if that file exists, and applies it to the (transitive)\n\t\tdependencies of the main package (other packages are not affected).\n\t\tSpecial name \"off\" turns off PGO. The default is \"auto\".\n\t-pkgdir dir\n\t\tinstall and load all packages from dir instead of the usual locations.\n\t\tFor example, when building with a non-standard configuration,\n\t\tuse -pkgdir to keep generated packages in a separate location.\n\t-tags tag,list\n\t\ta comma-separated list of additional build tags to consider satisfied\n\t\tduring the build. For more information about build tags, see\n\t\t'go help buildconstraint'. (Earlier versions of Go used a\n\t\tspace-separated list, and that form is deprecated but still recognized.)\n\t-trimpath\n\t\tremove all file system paths from the resulting executable.\n\t\tInstead of absolute file system paths, the recorded file names\n\t\twill begin either a module path@version (when using modules),\n\t\tor a plain import path (when using the standard library, or GOPATH).\n\t-toolexec 'cmd args'\n\t\ta program to use to invoke toolchain programs like vet and asm.\n\t\tFor example, instead of running asm, the go command will run\n\t\t'cmd args /path/to/asm <arguments for asm>'.\n\t\tThe TOOLEXEC_IMPORTPATH environment variable will be set,\n\t\tmatching 'go list -f {{.ImportPath}}' for the package being built.\n\nThe -asmflags, -gccgoflags, -gcflags, and -ldflags flags accept a\nspace-separated list of arguments to pass to an underlying tool\nduring the build. To embed spaces in an element in the list, surround\nit with either single or double quotes. The argument list may be\npreceded by a package pattern and an equal sign, which restricts\nthe use of that argument list to the building of packages matching\nthat pattern (see 'go help packages' for a description of package\npatterns). Without a pattern, the argument list applies only to the\npackages named on the command line. The flags may be repeated\nwith different patterns in order to specify different arguments for\ndifferent sets of packages. If a package matches patterns given in\nmultiple flags, the latest match on the command line wins.\nFor example, 'go build -gcflags=-S fmt' prints the disassembly\nonly for package fmt, while 'go build -gcflags=all=-S fmt'\nprints the disassembly for fmt and all its dependencies.\n\nFor more about specifying packages, see 'go help packages'.\nFor more about where binaries are installed, run 'go help gopath'.\nFor more about calling between Go and C/C++, run 'go help c'.\nFor more about project organization, run 'go help modules'.\n\nNote: go build adheres to certain conventions for organizing projects:\nit primarily supports go modules (see 'go help modules') while\nalso supporting an alternative GOPATH mode (see 'go help gopath').\nNot all projects can follow these conventions,\nhowever. Installations that have their own conventions or that use\na separate software build system may choose to use lower-level\ninvocations such as 'go tool compile' and 'go tool link' to avoid\nsome of the overheads and design decisions of the build tool.\n\nSee also: go install, go get, go clean.\n\t" }

function init() {
    cmd_build.run = run_build
    cmd_install.run = run_install
    cmd_build.flag.string_var(&cfg::build_o, "o", "", "output file or directory")
    add_build_flags(cmd_build, DEFAULT_BUILD_FLAGS)
    add_build_flags(cmd_install, DEFAULT_BUILD_FLAGS)
    add_cover_flags(cmd_build, nil)
    add_cover_flags(cmd_install, nil)
}

let mutable forced_asmflags: [string] = nil

let mutable forced_gcflags: [string] = nil

let mutable forced_ldflags: [string] = nil

let mutable forced_gccgoflags: [string] = nil

export let mutable build_toolchain: Toolchain = NoToolchain {}

let mutable ld_buildmode: string = ""

// BuildCompiler implements flag.Var.
// It implements Set by updating both
// BuildToolchain and buildContext.Compiler.
struct BuildCompiler {}

export function (c: BuildCompiler).set(value: string) -> Error {
    when value is {
        "gc" => {
            build_toolchain = GcToolchain {}
        }
        "gccgo" => {
            build_toolchain = GccgoToolchain {}
        }
        _ => {
            return fmt::errorf("unknown compiler %q", value)
        }
    }
    cfg::build_toolchain_name = value
    cfg::build_context.compiler = value
    return nil
}

export function (c: BuildCompiler).string() -> string {
    return cfg::build_context.compiler
}

function init() {
    when build::default.compiler is {
        "gc" | "gccgo" => {
            BuildCompiler {}.set(build::default.compiler)
        }
    }
}

export type BuildFlagMask = integer

export const DEFAULT_BUILD_FLAGS: BuildFlagMask = 0

export const OMIT_MOD_FLAG: BuildFlagMask = 2

export const OMIT_MOD_COMMON_FLAGS: BuildFlagMask = 4

export const OMIT_V_FLAG: BuildFlagMask = 8

export const OMIT_BUILD_ONLY_FLAGS: BuildFlagMask = 16

export const OMIT_JSON_FLAG: BuildFlagMask = 32

// add_build_flags adds the flags common to the build, clean, get,
// install, list, run, and test commands.
export function add_build_flags(mutable cmd: &base::Command, mask: BuildFlagMask) {
    base::add_build_flags_nx(&cmd.flag)
    base::add_chdir_flag(&cmd.flag)
    cmd.flag.bool_var(&cfg::build_a, "a", false, "")
    cmd.flag.int_var(&cfg::build_p, "p", cfg::build_p, "")
    if mask & OMIT_V_FLAG == 0 {
        cmd.flag.bool_var(&cfg::build_v, "v", false, "")
    }
    cmd.flag.bool_var(&cfg::build_a_san, "asan", false, "")
    cmd.flag.var(&load::build_asmflags, "asmflags", "")
    cmd.flag.var(BuildCompiler {}, "compiler", "")
    cmd.flag.string_var(&cfg::build_buildmode, "buildmode", "default", "")
    cmd.flag.var((&cfg::build_buildvcs) as &BuildvcsFlag, "buildvcs", "")
    cmd.flag.var(&load::build_gcflags, "gcflags", "")
    cmd.flag.var(&load::build_gccgoflags, "gccgoflags", "")
    if mask & OMIT_MOD_FLAG == 0 {
        base::add_mod_flag(&cmd.flag)
    }
    if mask & OMIT_MOD_COMMON_FLAGS == 0 {
        base::add_mod_common_flags(&cmd.flag)
    } else {
        cmd.flag.string_var(&fsys::overlay_file, "overlay", "", "")
    }
    cmd.flag.string_var(&cfg::build_context.install_suffix, "installsuffix", "", "")
    if mask & (OMIT_BUILD_ONLY_FLAGS | OMIT_JSON_FLAG) == 0 {
        cmd.flag.bool_var(&cfg::build_json, "json", false, "")
    }
    cmd.flag.var(&load::build_ldflags, "ldflags", "")
    cmd.flag.bool_var(&cfg::build_linkshared, "linkshared", false, "")
    cmd.flag.bool_var(&cfg::build_m_san, "msan", false, "")
    cmd.flag.string_var(&cfg::build_pgo, "pgo", "auto", "")
    cmd.flag.string_var(&cfg::build_pkgdir, "pkgdir", "", "")
    cmd.flag.bool_var(&cfg::build_race, "race", false, "")
    cmd.flag.var((&cfg::build_context.build_tags) as &TagsFlag, "tags", "")
    cmd.flag.var((&cfg::build_toolexec) as &base::StringsFlag, "toolexec", "")
    cmd.flag.bool_var(&cfg::build_trimpath, "trimpath", false, "")
    cmd.flag.bool_var(&cfg::build_work, "work", false, "")
    cmd.flag.string_var(&cfg::debug_actiongraph, "debug-actiongraph", "", "")
    cmd.flag.string_var(&cfg::debug_runtime_trace, "debug-runtime-trace", "", "")
    cmd.flag.string_var(&cfg::debug_trace, "debug-trace", "", "")
}

// add_cover_flags adds coverage-related flags to "cmd".
// We add -cover{mode,pkg} to the build command and only
// -coverprofile to the test command.
export function add_cover_flags(mutable cmd: &base::Command, cover_profile_flag: &string) {
    cmd.flag.bool_var(&cfg::build_cover, "cover", false, "")
    cmd.flag.var(CoverFlag { v: (&cfg::build_cover_mode) as &CoverModeFlag }, "covermode", "")
    cmd.flag.var(CoverFlag { v: CommaListFlag { vals: &cfg::build_cover_pkg } }, "coverpkg", "")
    if cover_profile_flag != nil {
        cmd.flag.var(CoverFlag { v: StringFlag { val: cover_profile_flag } }, "coverprofile", "")
    }
}

// TagsFlag is the implementation of the -tags flag.
type TagsFlag = [string]

export function (mutable v: &TagsFlag).set(s: string) -> Error {
    if strings::contains(s, " ") or strings::contains(s, "'") {
        return (v as &base::StringsFlag).set(s)
    }
    *v = []
    for s in strings::split_seq(s, ",") {
        if s != "" {
            *v = (*v).appending(s)
        }
    }
    return nil
}

export function (v: &TagsFlag).string() -> string {
    return "<TagsFlag>"
}

// BuildvcsFlag is the implementation of the -buildvcs flag.
type BuildvcsFlag = string

export function (f: &BuildvcsFlag).is_bool_flag() -> boolean {
    return true
}

export function (mutable f: &BuildvcsFlag).set(s: string) -> Error {
    if s == "" or s == "auto" {
        *f = "auto"
        return nil
    }
    let (b, err) = strconv::parse_bool(s)
    if err != nil {
        return errors::new("value is neither 'auto' nor a valid bool")
    }
    *f = strconv::format_bool(b) as BuildvcsFlag
    return nil
}

export function (f: &BuildvcsFlag).string() -> string {
    return (*f) as string
}

// file_ext_split expects a filename and returns the name
// and ext (without the dot). If the file has no
// extension, ext will be empty.
function file_ext_split(file: string) -> (string, string) {
    let mutable name: string = ""
    let mutable ext: string = ""
    let dot_ext = filepath::ext(file)
    name = file[..<file.length() - dot_ext.length()]
    if dot_ext != "" {
        ext = dot_ext[1..]
    }
    return (name, ext)
}

function pkgs_main(pkgs: [&load::Package]) -> [&load::Package] {
    let mutable res: [&load::Package] = nil
    for p in pkgs {
        if p.package_public.name == "main" {
            res = res.appending(p)
        }
    }
    return res
}

function pkgs_not_main(pkgs: [&load::Package]) -> [&load::Package] {
    let mutable res: [&load::Package] = nil
    for p in pkgs {
        if p.package_public.name != "main" {
            res = res.appending(p)
        }
    }
    return res
}

function one_main_pkg(pkgs: [&load::Package]) -> [&load::Package] {
    if pkgs.length() != 1 or pkgs[0].package_public.name != "main" {
        base::fatalf("-buildmode=%s requires exactly one main package", cfg::build_buildmode)
    }
    return pkgs
}

let mutable pkgs_filter = function(pkgs: [&load::Package]) -> [&load::Package] {
    return pkgs
}

function run_build(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    module_loader.init_workfile()
    build_init(module_loader)
    let mutable b = new_builder("", module_loader.vendor_dir_or_empty)
    defer function() {
        {
            let err = b.close()
            if err != nil {
                base::fatal(err)
            }
        }
    }()
    let mutable pkgs = load::packages_and_errors(module_loader, ctx, load::PackageOpts { auto_vcs: true }, args)
    load::check_package_errors(pkgs)
    let explicit_o = cfg::build_o.length() > 0
    if pkgs.length() == 1 and pkgs[0].package_public.name == "main" and cfg::build_o == "" {
        cfg::build_o = pkgs[0].default_exec_name()
        cfg::build_o += cfg::exe_suffix
    }
    when cfg::build_context.compiler is {
        "gccgo" => {
            if load::build_gcflags.present() {
                fmt::println("go build: when using gccgo toolchain, please pass compiler flags using -gccgoflags, not -gcflags")
            }
            if load::build_ldflags.present() {
                fmt::println("go build: when using gccgo toolchain, please pass linker flags using -gccgoflags, not -ldflags")
            }
        }
        "gc" => {
            if load::build_gccgoflags.present() {
                fmt::println("go build: when using gc toolchain, please pass compile flags using -gcflags, and linker flags using -ldflags")
            }
        }
    }
    let dep_mode = MODE_BUILD
    pkgs = omit_test_only(pkgs_filter(pkgs))
    if base::is_null(cfg::build_o) {
        cfg::build_o = ""
    }
    if cfg::build_cover {
        load::prepare_for_coverage_build(module_loader, pkgs)
    }
    if cfg::build_o != "" {
        {
            let (fi, err) = os::stat(cfg::build_o)
            if (err == nil and fi.is_dir()) or strings::has_suffix(cfg::build_o, "/") or strings::has_suffix(cfg::build_o, os::PATH_SEPARATOR as string) {
                if not explicit_o {
                    base::fatalf("go: build output %q already exists and is a directory", cfg::build_o)
                }
                let mutable a = &Action { mode: "go build" }
                for p in pkgs {
                    if p.package_public.name != "main" {
                        continue
                    }
                    p.package_public.target = filepath::join(cfg::build_o, p.default_exec_name())
                    p.package_public.target += cfg::exe_suffix
                    p.package_public.stale = true
                    p.package_public.stale_reason = "build -o flag in use"
                    a.deps = a.deps.appending(b.auto_action(module_loader, MODE_INSTALL, dep_mode, p))
                }
                if a.deps.length() == 0 {
                    base::fatalf("go: no main packages to build")
                }
                b.do(ctx, a)
                return
            }
        }
        if pkgs.length() > 1 {
            base::fatalf("go: cannot write multiple packages to non-directory %s", cfg::build_o)
        } else if pkgs.length() == 0 {
            base::fatalf("no packages to build")
        }
        let mutable p = pkgs[0]
        p.package_public.target = cfg::build_o
        p.package_public.stale = true
        p.package_public.stale_reason = "build -o flag in use"
        let a = b.auto_action(module_loader, MODE_INSTALL, dep_mode, p)
        b.do(ctx, a)
        return
    }
    let mutable a = &Action { mode: "go build" }
    for p in pkgs {
        a.deps = a.deps.appending(b.auto_action(module_loader, MODE_BUILD, dep_mode, p))
    }
    if cfg::build_buildmode == "shared" {
        a = b.buildmode_shared(module_loader, MODE_BUILD, dep_mode, args, pkgs, a)
    }
    b.do(ctx, a)
}

export let mutable cmd_install = &base::Command { usage_line: "go install [build flags] [packages]", short: "compile and install packages and dependencies", long: "\nInstall compiles and installs the packages named by the import paths.\n\nExecutables are installed in the directory named by the GOBIN environment\nvariable, which defaults to $GOPATH/bin or $HOME/go/bin if the GOPATH\nenvironment variable is not set. Executables in $GOROOT\nare installed in $GOROOT/bin or $GOTOOLDIR instead of $GOBIN.\nCross compiled binaries are installed in $GOOS_$GOARCH subdirectories\nof the above.\n\nIf the arguments have version suffixes (like @latest or @v1.0.0), \"go install\"\nbuilds packages in module-aware mode, ignoring the go.mod file in the current\ndirectory or any parent directory, if there is one. This is useful for\ninstalling executables without affecting the dependencies of the main module.\nTo eliminate ambiguity about which module versions are used in the build, the\narguments must satisfy the following constraints:\n\n- Arguments must be package paths or package patterns (with \"...\" wildcards).\nThey must not be standard packages (like fmt), meta-patterns (std, cmd,\nall), or relative or absolute file paths.\n\n- All arguments must have the same version suffix. Different queries are not\nallowed, even if they refer to the same version.\n\n- All arguments must refer to packages in the same module at the same version.\n\n- Package path arguments must refer to main packages. Pattern arguments\nwill only match main packages.\n\n- No module is considered the \"main\" module. If the module containing\npackages named on the command line has a go.mod file, it must not contain\ndirectives (replace and exclude) that would cause it to be interpreted\ndifferently than if it were the main module. The module must not require\na higher version of itself.\n\n- Vendor directories are not used in any module. (Vendor directories are not\nincluded in the module zip files downloaded by 'go install'.)\n\nIf the arguments don't have version suffixes, \"go install\" may run in\nmodule-aware mode or GOPATH mode, depending on the GO111MODULE environment\nvariable and the presence of a go.mod file. See 'go help modules' for details.\nIf module-aware mode is enabled, \"go install\" runs in the context of the main\nmodule.\n\nWhen module-aware mode is disabled, non-main packages are installed in the\ndirectory $GOPATH/pkg/$GOOS_$GOARCH. When module-aware mode is enabled,\nnon-main packages are built and cached but not installed.\n\nBefore Go 1.20, the standard library was installed to\n$GOROOT/pkg/$GOOS_$GOARCH.\nStarting in Go 1.20, the standard library is built and cached but not installed.\nSetting GODEBUG=installgoroot=all restores the use of\n$GOROOT/pkg/$GOOS_$GOARCH.\n\nFor more about build flags, see 'go help build'.\n\nFor more about specifying packages, see 'go help packages'.\n\nSee also: go build, go get, go clean.\n\t" }

// libname returns the filename to use for the shared library when using
// -buildmode=shared. The rules we use are:
// Use arguments for special 'meta' packages:
// std --> libstd.so
// std cmd --> libstd,cmd.so
// A single non-meta argument with trailing "/..." is special cased:
// foo/... --> libfoo.so
// (A relative path like "./..."  expands the "." first)
// Use import paths for other cases, changing '/' to '-':
// somelib --> libsubdir-somelib.so
// ./ or ../ --> libsubdir-somelib.so
// gopkg.in/tomb.v2 -> libgopkg.in-tomb.v2.so
// a/... b/... ---> liba/c,b/d.so - all matching import paths
// Name parts are joined with ','.
function libname(args: [string], pkgs: [&load::Package]) -> (string, Error) {
    let mutable libname: string = ""
    let append_name = function(arg: string) {
        if libname == "" {
            libname = arg
        } else {
            libname += "," + arg
        }
    }
    let mutable have_non_meta: boolean = false
    for arg in args {
        if search::is_meta_package(arg) {
            append_name(arg)
        } else {
            have_non_meta = true
        }
    }
    if libname.length() == 0 {
        if args.length() == 1 and strings::has_suffix(args[0], "/...") {
            let mutable arg = strings::trim_suffix(args[0], "/...")
            if build::is_local_import(arg) {
                let (cwd, _) = os::getwd()
                let (bp, _) = cfg::build_context.import_dir(filepath::join(cwd, arg), build::FIND_ONLY)
                if bp.import_path != "" and bp.import_path != "." {
                    arg = bp.import_path
                }
            }
            append_name(strings::replace_all(arg, "/", "-"))
        } else {
            for pkg in pkgs {
                append_name(strings::replace_all(pkg.package_public.import_path, "/", "-"))
            }
        }
    } else if have_non_meta {
        return ("", errors::new("mixing of meta and non-meta packages is not allowed"))
    }
    return ("lib" + libname + ".so", nil)
}

function run_install(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    for arg in args {
        if strings::contains(arg, "@") and not build::is_local_import(arg) and not filepath::is_abs(arg) {
            install_outside_module(module_loader, ctx, args)
            return
        }
    }
    module_loader.init_workfile()
    build_init(module_loader)
    let pkgs = load::packages_and_errors(module_loader, ctx, load::PackageOpts { auto_vcs: true }, args)
    if cfg::modules_enabled and not module_loader.has_mod_root() {
        let mutable have_errors = false
        let mutable all_missing_errors = true
        for pkg in pkgs {
            if pkg.package_public.error == nil {
                continue
            }
            have_errors = true
            {
                let (_, ok) = errors::as_type<&modload::ImportMissingError>(pkg.package_public.error)
                if not ok {
                    all_missing_errors = false
                    break
                }
            }
        }
        if have_errors and all_missing_errors {
            let mutable latest_args = ([string])::with_length(args.length())
            for i in 0..<args.length() {
                latest_args[i] = args[i] + "@latest"
            }
            let hint = strings::join(latest_args, " ")
            base::fatalf("go: 'go install' requires a version when current directory is not in a module\n\tTry 'go install %s' to install the latest version", hint)
        }
    }
    load::check_package_errors(pkgs)
    if cfg::build_cover {
        load::prepare_for_coverage_build(module_loader, pkgs)
    }
    install_packages(module_loader, ctx, args, pkgs)
}

// omit_test_only returns pkgs with test-only packages removed.
function omit_test_only(pkgs: [&load::Package]) -> [&load::Package] {
    let mutable list: [&load::Package] = nil
    for p in pkgs {
        if p.package_public.go_files.length() + p.package_public.cgo_files.length() == 0 and not p.internal.cmdline_pkg_literal {
            continue
        }
        list = list.appending(p)
    }
    return list
}

export function install_packages(ld: &modload::Loader, mutable ctx: context::Context, patterns: [string], mutable pkgs: [&load::Package]) {
    let mutable span: &trace::Span = nil
    (ctx, span) = trace::start_span(ctx, "InstallPackages " + strings::join(patterns, " "))
    defer span.done()
    if cfg::gobin != "" and not filepath::is_abs(cfg::gobin) {
        base::fatalf("cannot install, GOBIN must be an absolute path")
    }
    pkgs = omit_test_only(pkgs_filter(pkgs))
    for p in pkgs {
        if p.package_public.target == "" {
            when {
                p.package_public.name != "main" and p.internal.local and p.package_public.conflict_dir == "" => {
                }
                p.package_public.name != "main" and p.package_public.module != nil => {
                }
                p.package_public.name != "main" and p.package_public.standard and p.internal.build.pkg_obj == "" => {
                }
                p.internal.gobin_subdir => {
                    base::errorf("go: cannot install cross-compiled binaries when GOBIN is set")
                }
                p.internal.cmdline_files => {
                    base::errorf("go: no install location for .go files listed on command line (GOBIN not set)")
                }
                p.package_public.conflict_dir != "" => {
                    base::errorf("go: no install location for %s: hidden by %s", p.package_public.dir, p.package_public.conflict_dir)
                }
                _ => {
                    base::errorf("go: no install location for directory %s outside GOPATH\n" + "\tFor more details see: 'go help gopath'", p.package_public.dir)
                }
            }
        }
    }
    base::exit_if_errors()
    let mutable b = new_builder("", ld.vendor_dir_or_empty)
    defer function() {
        {
            let err = b.close()
            if err != nil {
                base::fatal(err)
            }
        }
    }()
    let dep_mode = MODE_BUILD
    let mutable a = &Action { mode: "go install" }
    let mutable tools: [&Action] = nil
    for p in pkgs {
        let mutable a1 = b.auto_action(ld, MODE_INSTALL, dep_mode, p)
        if load::install_target_dir(p) == load::TO_TOOL {
            a.deps = a.deps.extend(a1.deps)
            a1.deps = a1.deps.appending(a)
            tools = tools.appending(a1)
            continue
        }
        a.deps = a.deps.appending(a1)
    }
    if tools.length() > 0 {
        a = &Action { mode: "go install (tools)", deps: tools }
    }
    if cfg::build_buildmode == "shared" {
        a = b.buildmode_shared(ld, MODE_INSTALL, MODE_INSTALL, patterns, pkgs, a)
    }
    b.do(ctx, a)
    base::exit_if_errors()
    if patterns.length() == 0 and pkgs.length() == 1 and pkgs[0].package_public.name == "main" {
        let mutable targ = pkgs[0].default_exec_name()
        targ += cfg::exe_suffix
        if filepath::join(pkgs[0].package_public.dir, targ) != pkgs[0].package_public.target {
            let (fi, err) = os::stat(targ)
            if err == nil {
                let m = fi.mode()
                if m.is_regular() {
                    if m & 0o111 != 0 or cfg::goos == "windows" {
                        os::remove(targ)
                    }
                }
            }
        }
    }
}

// install_outside_module implements 'go install pkg@version'. It builds and
// installs one or more main packages in module mode while ignoring any go.mod
// in the current directory or parent directories.
// See golang.org/issue/40276 for details and rationale.
function install_outside_module(mutable ld: &modload::Loader, ctx: context::Context, args: [string]) {
    ld.force_use_modules = true
    ld.root_mode = modload::NO_ROOT
    ld.allow_missing_module_imports()
    modload::init(ld)
    build_init(ld)
    let pkg_opts = load::PackageOpts { main_only: true }
    let (pkgs, err) = load::packages_and_errors_outside_module(ld, ctx, pkg_opts, args)
    if err != nil {
        base::fatal(err)
    }
    load::check_package_errors(pkgs)
    let mutable patterns = ([string])::with_length(args.length())
    for (i, arg) in args {
        patterns[i] = arg[..<strings::index(arg, "@")]
    }
    install_packages(ld, ctx, patterns, pkgs)
}

// exec_cmd is the command to use to run user binaries.
// Normally it is empty, meaning run the binaries directly.
// If cross-compiling and running on a remote system or
// simulator, it is typically go_GOOS_GOARCH_exec, with
// the target GOOS and GOARCH substituted.
// The -exec flag overrides these defaults.
export let mutable exec_cmd: [string] = nil

// find_exec_cmd derives the value of ExecCmd to use.
// It returns that value and leaves ExecCmd set for direct use.
export function find_exec_cmd() -> [string] {
    if exec_cmd != nil {
        return exec_cmd
    }
    exec_cmd = []
    if cfg::goos == runtime::GOOS and cfg::goarch == runtime::GOARCH {
        return exec_cmd
    }
    let (path, err) = pathcache::look_path(fmt::sprintf("go_%s_%s_exec", cfg::goos, cfg::goarch))
    if err == nil {
        exec_cmd = [path]
    }
    return exec_cmd
}

// A coverFlag is a flag.Value that also implies -cover.
struct CoverFlag {
    export v: flag::Value,
}

export function (f: CoverFlag).string() -> string {
    return f.v.string()
}

export function (f: CoverFlag).set(value: string) -> Error {
    {
        let err = f.v.set(value)
        if err != nil {
            return err
        }
    }
    cfg::build_cover = true
    return nil
}

type CoverModeFlag = string

export function (f: &CoverModeFlag).string() -> string {
    return (*f) as string
}

export function (mutable f: &CoverModeFlag).set(value: string) -> Error {
    when value is {
        "" | "set" | "count" | "atomic" => {
            *f = value as CoverModeFlag
            cfg::build_cover_mode = value
            return nil
        }
        _ => {
            return errors::new("valid modes are \"set\", \"count\", or \"atomic\"")
        }
    }
}

// A commaListFlag is a flag.Value representing a comma-separated list.
struct CommaListFlag {
    export vals: &[string],
}

export function (f: CommaListFlag).string() -> string {
    return strings::join(*f.vals, ",")
}

export function (mutable f: CommaListFlag).set(value: string) -> Error {
    if value == "" {
        *f.vals = nil
    } else {
        *f.vals = strings::split(value, ",")
    }
    return nil
}

// A stringFlag is a flag.Value representing a single string.
struct StringFlag {
    val: &string,
}

export function (f: StringFlag).string() -> string {
    return *f.val
}

export function (mutable f: StringFlag).set(value: string) -> Error {
    *f.val = value
    return nil
}
