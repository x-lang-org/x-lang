// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package list implements the “go list” command.

// Translated from go1.27.5 src/cmd/go/internal/list/list.go
module list

import bufio
import bytes
import context
import encoding.json
import errors
import fmt
import io
import os
import reflect
import runtime
import sort
import strconv
import strings
import sync
import text.template
import "golang.org/x/sync/semaphore"
import cmd.go.internal.base
import cmd.go.internal.cache
import cmd.go.internal.cfg
import cmd.go.internal.load
import cmd.go.internal.modinfo
import cmd.go.internal.modload
import cmd.go.internal.str
import cmd.go.internal.work

export let mutable cmd_list = &base::Command { usage_line: "go list [-f format] [-json] [-m] [list flags] [build flags] [packages]", short: "list packages or modules", long: "\nList lists the named packages, one per line.\nThe most commonly-used flags are -f and -json, which control the form\nof the output printed for each package. Other list flags, documented below,\ncontrol more specific details.\n\nThe default output shows the package import path:\n\n    bytes\n    encoding/json\n    github.com/gorilla/mux\n    golang.org/x/net/html\n\nThe -f flag specifies an alternate format for the list, using the\nsyntax of package template. The default output is equivalent\nto -f '{{.ImportPath}}'. The struct being passed to the template is:\n\n    type Package struct {\n        Dir            string   // directory containing package sources\n        ImportPath     string   // import path of package in dir\n        ImportComment  string   // path in import comment on package statement\n        Name           string   // package name\n        Doc            string   // package documentation string\n        Target         string   // install path\n        Shlib          string   // the shared library that contains this package (only set when -linkshared)\n        Goroot         bool     // is this package in the Go root?\n        Standard       bool     // is this package part of the standard Go library?\n        Stale          bool     // would 'go install' do anything for this package?\n        StaleReason    string   // explanation for Stale==true\n        Root           string   // Go root or Go path dir containing this package\n        ConflictDir    string   // this directory shadows Dir in $GOPATH\n        BinaryOnly     bool     // binary-only package (no longer supported)\n        ForTest        string   // package is only for use in named test\n        Export         string   // file containing export data (when using -export)\n        BuildID        string   // build ID of the compiled package (when using -export)\n        Module         *Module  // info about package's containing module, if any (can be nil)\n        Match          []string // command-line patterns matching this package\n        DepOnly        bool     // package is only a dependency, not explicitly listed\n        DefaultGODEBUG string  // default GODEBUG setting, for main packages\n\n        // Source files\n        GoFiles           []string   // .go source files (excluding CgoFiles, TestGoFiles, XTestGoFiles)\n        CgoFiles          []string   // .go source files that import \"C\"\n        CompiledGoFiles   []string   // .go files presented to compiler (when using -compiled)\n        IgnoredGoFiles    []string   // .go source files ignored due to build constraints\n        IgnoredOtherFiles []string // non-.go source files ignored due to build constraints\n        CFiles            []string   // .c source files\n        CXXFiles          []string   // .cc, .cxx and .cpp source files\n        MFiles            []string   // .m source files\n        HFiles            []string   // .h, .hh, .hpp and .hxx source files\n        FFiles            []string   // .f, .F, .for and .f90 Fortran source files\n        SFiles            []string   // .s source files\n        SwigFiles         []string   // .swig files\n        SwigCXXFiles      []string   // .swigcxx files\n        SysoFiles         []string   // .syso object files to add to archive\n        TestGoFiles       []string   // _test.go files in package\n        XTestGoFiles      []string   // _test.go files outside package\n\n        // Embedded files\n        EmbedPatterns      []string // //go:embed patterns\n        EmbedFiles         []string // files matched by EmbedPatterns\n        TestEmbedPatterns  []string // //go:embed patterns in TestGoFiles\n        TestEmbedFiles     []string // files matched by TestEmbedPatterns\n        XTestEmbedPatterns []string // //go:embed patterns in XTestGoFiles\n        XTestEmbedFiles    []string // files matched by XTestEmbedPatterns\n\n        // Cgo directives\n        CgoCFLAGS    []string // cgo: flags for C compiler\n        CgoCPPFLAGS  []string // cgo: flags for C preprocessor\n        CgoCXXFLAGS  []string // cgo: flags for C++ compiler\n        CgoFFLAGS    []string // cgo: flags for Fortran compiler\n        CgoLDFLAGS   []string // cgo: flags for linker\n        CgoPkgConfig []string // cgo: pkg-config names\n\n        // Dependency information\n        Imports      []string          // import paths used by this package\n        ImportMap    map[string]string // map from source import to ImportPath (identity entries omitted)\n        Deps         []string          // all (recursively) imported dependencies\n        TestImports  []string          // imports from TestGoFiles\n        XTestImports []string          // imports from XTestGoFiles\n\n        // Error information\n        Incomplete bool            // this package or a dependency has an error\n        Error      *PackageError   // error loading package\n        DepsErrors []*PackageError // errors loading dependencies\n    }\n\nPackages stored in vendor directories report an ImportPath that includes the\npath to the vendor directory (for example, \"d/vendor/p\" instead of \"p\"),\nso that the ImportPath uniquely identifies a given copy of a package.\nThe Imports, Deps, TestImports, and XTestImports lists also contain these\nexpanded import paths. See golang.org/s/go15vendor for more about vendoring.\n\nThe error information, if any, is\n\n    type PackageError struct {\n        ImportStack   []string // shortest path from package named on command line to this one\n        Pos           string   // position of error (if present, file:line:col)\n        Err           string   // the error itself\n    }\n\nThe module information is a Module struct, defined in the discussion\nof list -m below.\n\nThe template function \"join\" calls strings.Join.\n\nThe template function \"context\" returns the build context, defined as:\n\n    type Context struct {\n        GOARCH        string   // target architecture\n        GOOS          string   // target operating system\n        GOROOT        string   // Go root\n        GOPATH        string   // Go path\n        CgoEnabled    bool     // whether cgo can be used\n        UseAllFiles   bool     // use files regardless of //go:build lines, file names\n        Compiler      string   // compiler to assume when computing target paths\n        BuildTags     []string // build constraints to match in //go:build lines\n        ToolTags      []string // toolchain-specific build constraints\n        ReleaseTags   []string // releases the current release is compatible with\n        InstallSuffix string   // suffix to use in the name of the install dir\n    }\n\nFor more information about the meaning of these fields see the documentation\nfor the go/build package's Context type.\n\nThe -json flag causes the package data to be printed in JSON format\ninstead of using the template format. The JSON flag can optionally be\nprovided with a set of comma-separated required field names to be output.\nIf so, those required fields will always appear in JSON output, but\nothers may be omitted to save work in computing the JSON struct.\n\nThe -compiled flag causes list to set CompiledGoFiles to the Go source\nfiles presented to the compiler. Typically this means that it repeats\nthe files listed in GoFiles and then also adds the Go code generated\nby processing CgoFiles and SwigFiles. The Imports list contains the\nunion of all imports from both GoFiles and CompiledGoFiles.\n\nThe -deps flag causes list to iterate over not just the named packages\nbut also all their dependencies. It visits them in a depth-first post-order\ntraversal, so that a package is listed only after all its dependencies.\nPackages not explicitly listed on the command line will have the DepOnly\nfield set to true.\n\nThe -e flag changes the handling of erroneous packages, those that\ncannot be found or are malformed. By default, the list command\nprints an error to standard error for each erroneous package and\nomits the packages from consideration during the usual printing.\nWith the -e flag, the list command never prints errors to standard\nerror and instead processes the erroneous packages with the usual\nprinting. Erroneous packages will have a non-empty ImportPath and\na non-nil Error field; other information may or may not be missing\n(zeroed).\n\nThe -export flag causes list to set the Export field to the name of a\nfile containing up-to-date export information for the given package,\nand the BuildID field to the build ID of the compiled package.\n\nThe -find flag causes list to identify the named packages but not\nresolve their dependencies: the Imports and Deps lists will be empty.\nWith the -find flag, the -deps, -test and -export commands cannot be\nused.\n\nThe -test flag causes list to report not only the named packages\nbut also their test binaries (for packages with tests), to convey to\nsource code analysis tools exactly how test binaries are constructed.\nThe reported import path for a test binary is the import path of\nthe package followed by a \".test\" suffix, as in \"math/rand.test\".\nWhen building a test, it is sometimes necessary to rebuild certain\ndependencies specially for that test (most commonly the tested\npackage itself). The reported import path of a package recompiled\nfor a particular test binary is followed by a space and the name of\nthe test binary in brackets, as in \"math/rand [math/rand.test]\"\nor \"regexp [sort.test]\". The ForTest field is also set to the name\nof the package being tested (\"math/rand\" or \"sort\" in the previous\nexamples).\n\nThe Dir, Target, Shlib, Root, ConflictDir, and Export file paths\nare all absolute paths.\n\nBy default, the lists GoFiles, CgoFiles, and so on hold names of files in Dir\n(that is, paths relative to Dir, not absolute paths).\nThe generated files added when using the -compiled and -test flags\nare absolute paths referring to cached copies of generated Go source files.\nAlthough they are Go source files, the paths may not end in \".go\".\n\nThe -m flag causes list to list modules instead of packages.\n\nWhen listing modules, the -f flag still specifies a format template\napplied to a Go struct, but now a Module struct:\n\n    type Module struct {\n        Path       string        // module path\n        Query      string        // version query corresponding to this version\n        Version    string        // module version\n        Versions   []string      // available module versions\n        Replace    *Module       // replaced by this module\n        Time       *time.Time    // time version was created\n        Update     *Module       // available update (with -u)\n        Main       bool          // is this the main module?\n        Indirect   bool          // module is only indirectly needed by main module\n        Dir        string        // directory holding local copy of files, if any\n        GoMod      string        // path to go.mod file describing module, if any\n        GoVersion  string        // go version used in module\n        Retracted  []string      // retraction information, if any (with -retracted or -u)\n        Deprecated string        // deprecation message, if any (with -u)\n        Error      *ModuleError  // error loading module\n        Sum        string        // checksum for path, version (as in go.sum)\n        GoModSum   string        // checksum for go.mod (as in go.sum)\n        Origin     any           // provenance of module\n        Reuse      bool          // reuse of old module info is safe\n    }\n\n    type ModuleError struct {\n        Err string // the error itself\n    }\n\nThe file GoMod refers to may be outside the module directory if the\nmodule is in the module cache or if the -modfile flag is used.\n\nThe default output is to print the module path and then\ninformation about the version and replacement if any.\nFor example, 'go list -m all' might print:\n\n    my/main/module\n    golang.org/x/text v0.3.0 => /tmp/text\n    rsc.io/pdf v0.1.1\n\nThe Module struct has a String method that formats this\nline of output, so that the default format is equivalent\nto -f '{{.String}}'.\n\nNote that when a module has been replaced, its Replace field\ndescribes the replacement module, and its Dir field is set to\nthe replacement's source code, if present. (That is, if Replace\nis non-nil, then Dir is set to Replace.Dir, with no access to\nthe replaced source code.)\n\nThe -u flag adds information about available upgrades.\nWhen the latest version of a given module is newer than\nthe current one, list -u sets the Module's Update field\nto information about the newer module. list -u will also set\nthe module's Retracted field if the current version is retracted.\nThe Module's String method indicates an available upgrade by\nformatting the newer version in brackets after the current version.\nIf a version is retracted, the string \"(retracted)\" will follow it.\nFor example, 'go list -m -u all' might print:\n\n    my/main/module\n    golang.org/x/text v0.3.0 [v0.4.0] => /tmp/text\n    rsc.io/pdf v0.1.1 (retracted) [v0.1.2]\n\n(For tools, 'go list -m -u -json all' may be more convenient to parse.)\n\nThe -versions flag causes list to set the Module's Versions field\nto a list of all known versions of that module, ordered according\nto semantic versioning, earliest to latest. The flag also changes\nthe default output format to display the module path followed by the\nspace-separated version list.\n\nThe -retracted flag causes list to report information about retracted\nmodule versions. When -retracted is used with -f or -json, the Retracted\nfield explains why the version was retracted.\nThe strings are taken from comments on the retract directive in the\nmodule's go.mod file. When -retracted is used with -versions, retracted\nversions are listed together with unretracted versions. The -retracted\nflag may be used with or without -m.\n\nThe arguments to list -m are interpreted as a list of modules, not packages.\nThe main module is the module containing the current directory.\nThe active modules are the main module and its dependencies.\nWith no arguments, list -m shows the main module.\nWith arguments, list -m shows the modules specified by the arguments.\nAny of the active modules can be specified by its module path.\nThe special pattern \"all\" specifies all the active modules, first the main\nmodule and then dependencies sorted by module path.\nA pattern containing \"...\" specifies the active modules whose\nmodule paths match the pattern.\nA query of the form path@version specifies the result of that query,\nwhich is not limited to active modules.\nSee 'go help modules' for more about module queries.\n\nThe template function \"module\" takes a single string argument\nthat must be a module path or query and returns the specified\nmodule as a Module struct. If an error occurs, the result will\nbe a Module struct with a non-nil Error field.\n\nWhen using -m, the -reuse=old.json flag accepts the name of file containing\nthe JSON output of a previous 'go list -m -json' invocation with the\nsame set of modifier flags (such as -u, -retracted, and -versions).\nThe go command may use this file to determine that a module is unchanged\nsince the previous invocation and avoid redownloading information about it.\nModules that are not redownloaded will be marked in the new output by\nsetting the Reuse field to true. Normally the module cache provides this\nkind of reuse automatically; the -reuse flag can be useful on systems that\ndo not preserve the module cache.\n\nFor more about build flags, see 'go help build'.\n\nFor more about specifying packages, see 'go help packages'.\n\nFor more about modules, see https://go.dev/ref/mod.\n\t" }

function init() {
    cmd_list.run = run_list
    work::add_build_flags(cmd_list, work::OMIT_JSON_FLAG)
    work::add_cover_flags(cmd_list, nil)
    cmd_list.flag.var(&list_json_fields, "json", "")
}

let list_compiled = cmd_list.flag.bool("compiled", false, "")

let list_deps = cmd_list.flag.bool("deps", false, "")

let list_e = cmd_list.flag.bool("e", false, "")

let list_export = cmd_list.flag.bool("export", false, "")

let mutable list_fmt = cmd_list.flag.string("f", "", "")

let list_find = cmd_list.flag.bool("find", false, "")

let mutable list_json: boolean = false

let mutable list_json_fields: JsonFlag = nil

let list_m = cmd_list.flag.bool("m", false, "")

let list_retracted = cmd_list.flag.bool("retracted", false, "")

let list_reuse = cmd_list.flag.string("reuse", "", "")

let list_test = cmd_list.flag.bool("test", false, "")

let list_u = cmd_list.flag.bool("u", false, "")

let list_versions = cmd_list.flag.bool("versions", false, "")

// A StringsFlag is a command-line flag that interprets its argument
// as a space-separated list of possibly-quoted strings.
type JsonFlag = {string: boolean}

export function (mutable v: &JsonFlag).set(s: string) -> Error {
    {
        let (v, err) = strconv::parse_bool(s)
        if err == nil {
            list_json = v
            return nil
        }
    }
    list_json = true
    if *v == nil {
        *v = ({string: boolean})::new()
    }
    for f in strings::split_seq(s, ",") {
        (*v)[f] = true
    }
    return nil
}

export function (v: &JsonFlag).string() -> string {
    let mutable fields = ([string])::with_capacity((*v).length())
    for f in (*v).keys() {
        fields = fields.appending(f)
    }
    sort::strings(fields)
    return strings::join(fields, ",")
}

export function (v: &JsonFlag).is_bool_flag() -> boolean {
    return true
}

function (v: &JsonFlag).need_all() -> boolean {
    return (*v).length() == 0
}

function (mutable v: &JsonFlag).need_any(fields: [string]...) -> boolean {
    if v.need_all() {
        return true
    }
    for f in fields {
        if (*v)[f] {
            return true
        }
    }
    return false
}

let nl: [byte] = ['\n']

function run_list(ctx: context::Context, cmd: &base::Command, args: [string]) {
    for arg in args {
        if arg == "" {
            base::fatalf("go: invalid package: %q", arg)
        }
    }
    let mutable module_loader = modload::new_loader()
    module_loader.init_workfile()
    if *list_fmt != "" and list_json {
        base::fatalf("go list -f cannot be used with -json")
    }
    if *list_reuse != "" and not (*list_m) {
        base::fatalf("go list -reuse cannot be used without -m")
    }
    if *list_reuse != "" and module_loader.has_mod_root() {
        base::fatalf("go list -reuse cannot be used inside a module")
    }
    work::build_init(module_loader)
    let mutable out = new_tracking_writer(os::stdout)
    defer out.w.flush()
    if *list_fmt == "" {
        if *list_m {
            *list_fmt = "{{.String}}"
            if *list_versions {
                *list_fmt = "{{.Path}}{{range .Versions}} {{.}}{{end}}{{if .Deprecated}} (deprecated){{end}}"
            }
        } else {
            *list_fmt = "{{.ImportPath}}"
        }
    }
    let mutable do: (any) -> unit = nil
    if list_json {
        do = function(mutable x: any) {
            if not list_json_fields.need_all() {
                let v = reflect::new(reflect::type_of(x).elem()).elem()
                v.set(reflect::value_of(x).elem())
                {
                    let mutable i = 0
                    while i < v.num_field() {
                        if not list_json_fields.need_any(v.type().field(i).name) {
                            v.field(i).set_zero()
                        }
                        i += 1
                    }
                }
                x = v.interface()
            }
            let (b, err) = json::marshal_indent(x, "", "\t")
            if err != nil {
                out.flush()
                base::fatalf("%s", err)
            }
            out.write(b)
            out.write(nl)
        }
    } else {
        let mutable cached_ctxt: &Context = nil
        let context = function() -> &Context {
            if cached_ctxt == nil {
                cached_ctxt = new_context(&cfg::build_context)
            }
            return cached_ctxt
        }
        let fm = {
            "join": strings::join,
            "context": context,
            "module": function(path: string) -> &modinfo::ModulePublic {
                return modload::module_info(module_loader, ctx, path)
            },
        }
        let (mutable tmpl, err) = template::new("main").funcs(fm).parse(*list_fmt)
        if err != nil {
            base::fatalf("%s", err)
        }
        do = function(x: any) {
            {
                let err = tmpl.execute(out, x)
                if err != nil {
                    out.flush()
                    base::fatalf("%s", err)
                }
            }
            if out.need_nl() {
                out.write(nl)
            }
        }
    }
    modload::init(module_loader)
    if *list_retracted {
        if cfg::build_mod == "vendor" {
            base::fatalf("go list -retracted cannot be used when vendoring is enabled")
        }
        if not module_loader.enabled() {
            base::fatalf("go list -retracted can only be used in module-aware mode")
        }
    }
    if *list_m {
        if *list_compiled {
            base::fatalf("go list -compiled cannot be used with -m")
        }
        if *list_deps {
            base::fatalf("go list -deps cannot be used with -m")
        }
        if *list_export {
            base::fatalf("go list -export cannot be used with -m")
        }
        if *list_find {
            base::fatalf("go list -find cannot be used with -m")
        }
        if *list_test {
            base::fatalf("go list -test cannot be used with -m")
        }
        {
            modload::init(module_loader)
            if not module_loader.enabled() {
                base::fatalf("go: list -m cannot be used with GO111MODULE=off")
            }
        }
        modload::load_mod_file(module_loader, ctx)
        if cfg::build_mod == "vendor" {
            const ACTION_DISABLED_FORMAT = "go: can't %s using the vendor directory\n\t(Use -mod=mod or -mod=readonly to bypass.)"
            if *list_versions {
                base::fatalf(ACTION_DISABLED_FORMAT, "determine available versions")
            }
            if *list_u {
                base::fatalf(ACTION_DISABLED_FORMAT, "determine available upgrades")
            }
            for arg in args {
                if arg == "all" {
                    base::fatalf(ACTION_DISABLED_FORMAT, "compute 'all'")
                }
                if strings::contains(arg, "...") {
                    base::fatalf(ACTION_DISABLED_FORMAT, "match module patterns")
                }
            }
        }
        let mutable mode: modload::ListMode = 0
        if *list_u {
            mode |= modload::LIST_U | modload::LIST_RETRACTED | modload::LIST_DEPRECATED
        }
        if *list_retracted {
            mode |= modload::LIST_RETRACTED
        }
        if *list_versions {
            mode |= modload::LIST_VERSIONS
            if *list_retracted {
                mode |= modload::LIST_RETRACTED_VERSIONS
            }
        }
        if *list_reuse != "" and args.length() == 0 {
            base::fatalf("go: list -m -reuse only has an effect with module@version arguments")
        }
        let (mods, err) = modload::list_modules(module_loader, ctx, args, mode, *list_reuse)
        if not (*list_e) {
            for m in mods {
                if m.error != nil {
                    base::error(errors::new(m.error.err))
                }
            }
            if err != nil {
                base::error(err)
            }
            base::exit_if_errors()
        }
        for m in mods {
            do(m)
        }
        return
    }
    if *list_u {
        base::fatalf("go list -u can only be used with -m")
    }
    if *list_versions {
        base::fatalf("go list -versions can only be used with -m")
    }
    if *list_find and *list_deps {
        base::fatalf("go list -deps cannot be used with -find")
    }
    if *list_find and *list_test {
        base::fatalf("go list -test cannot be used with -find")
    }
    if *list_find and *list_export {
        base::fatalf("go list -export cannot be used with -find")
    }
    let pkg_opts = load::PackageOpts {
        ignore_imports: *list_find,
        mod_resolve_tests: *list_test,
        auto_vcs: true,
        suppress_build_info: not (*list_export) and not list_json_fields.need_any("Stale", "StaleReason"),
        suppress_embed_files: not (*list_export) and not list_json_fields.need_any("EmbedFiles", "TestEmbedFiles", "XTestEmbedFiles"),
    }
    let mutable pkgs = load::packages_and_errors(module_loader, ctx, pkg_opts, args)
    if not (*list_e) {
        let mutable w = 0
        for pkg in pkgs {
            if pkg.package_public.error != nil {
                base::errorf("%v", pkg.package_public.error)
                continue
            }
            pkgs[w] = pkg
            w += 1
        }
        pkgs = pkgs[..<w]
        base::exit_if_errors()
    }
    if *list_test {
        let c = cache::default()
        let mutable wg = sync::WaitGroup {}
        let mutable sema = semaphore::new_weighted(runtime::gomaxprocs(0) as int64)
        struct TestPackageSet {
            p: &load::Package,
            pmain: &load::Package,
            ptest: &load::Package,
            pxtest: &load::Package,
        }
        let mutable test_packages: [TestPackageSet] = nil
        for p in pkgs {
            if p.package_public.test_go_files.length() + p.package_public.x_test_go_files.length() > 0 {
                let mutable pmain: &load::Package = nil
                let mutable ptest: &load::Package = nil
                let mutable pxtest: &load::Package = nil
                if *list_e {
                    sema.acquire(ctx, 1)
                    wg.add(1)
                    let done = function() {
                        sema.release(1)
                        wg.done()
                    }
                    (pmain, ptest, pxtest) = load::test_packages_and_errors(module_loader, ctx, done, pkg_opts, p, nil)
                } else {
                    let mutable perr: &load::Package = nil
                    (pmain, ptest, pxtest, perr) = load::test_packages_for(module_loader, ctx, pkg_opts, p, nil)
                    if perr != nil {
                        base::fatalf("go: can't load test package: %s", perr.package_public.error)
                    }
                }
                test_packages = test_packages.appending(TestPackageSet { p: p, pmain: pmain, ptest: ptest, pxtest: pxtest })
            }
        }
        wg.wait()
        for pkgset in test_packages {
            let p = pkgset.p
            let mutable pmain = pkgset.pmain
            let ptest = pkgset.ptest
            let pxtest = pkgset.pxtest
            if pmain != nil {
                pkgs = pkgs.appending(pmain)
                let data = *pmain.internal.testmain_go
                sema.acquire(ctx, 1)
                wg.add(1)
                concurrently { function() {
                    let mutable h = cache::new_hash("testmain")
                    h.write("testmain\n" as [byte])
                    h.write(data)
                    let (out, _, err) = c.put(h.sum(), bytes::new_reader(data))
                    if err != nil {
                        base::fatalf("%s", err)
                    }
                    pmain.package_public.go_files[0] = c.output_file(out)
                    sema.release(1)
                    wg.done()
                }() }
            }
            if ptest != nil and ptest != p {
                pkgs = pkgs.appending(ptest)
            }
            if pxtest != nil {
                pkgs = pkgs.appending(pxtest)
            }
        }
        wg.wait()
    }
    let mutable cmdline = ({&load::Package: boolean})::new()
    for p in pkgs {
        cmdline[p] = true
    }
    if *list_deps {
        pkgs = load_package_list(pkgs)
    }
    let need_stale = (list_json and list_json_fields.need_any("Stale", "StaleReason")) or strings::contains(*list_fmt, ".Stale")
    if need_stale or *list_export or *list_compiled {
        let mutable b = work::new_builder("", module_loader.vendor_dir_or_empty)
        if *list_e {
            b.allow_errors = true
        }
        defer function() {
            {
                let err = b.close()
                if err != nil {
                    base::fatal(err)
                }
            }
        }()
        b.is_cmd_list = true
        b.need_export = *list_export
        b.need_compiled_go_files = *list_compiled
        if cfg::build_cover {
            load::prepare_for_coverage_build(module_loader, pkgs)
        }
        let mutable a = &work::Action {}
        for p in pkgs {
            if p.package_public.go_files.length() + p.package_public.cgo_files.length() > 0 {
                a.deps = a.deps.appending(b.auto_action(module_loader, work::MODE_INSTALL, work::MODE_INSTALL, p))
            }
        }
        b.do(ctx, a)
    }
    for p in pkgs {
        p.package_public.test_imports = p.resolve(module_loader, p.package_public.test_imports)
        p.package_public.x_test_imports = p.resolve(module_loader, p.package_public.x_test_imports)
        p.package_public.dep_only = not cmdline[p]
        if *list_compiled {
            p.package_public.imports = str::string_list(p.package_public.imports, p.internal.compiled_imports)
        }
    }
    if *list_test or (cfg::build_pgo == "auto" and cmdline.length() > 1) {
        let mutable all = pkgs
        if not (*list_deps) {
            all = load_package_list(pkgs)
        }
        let mutable old = ({string: string})::new()
        for p in all {
            if p.package_public.for_test != "" or p.internal.for_main != "" {
                let new = p.desc()
                old[new] = p.package_public.import_path
                p.package_public.import_path = new
            }
            p.package_public.dep_only = not cmdline[p]
        }
        let mutable m = ({string: string})::new()
        for p in all {
            for p1 in p.internal.imports {
                if p1.package_public.for_test != "" or p1.internal.for_main != "" {
                    m[old[p1.package_public.import_path]] = p1.package_public.import_path
                }
            }
            for (i, old) in p.package_public.imports {
                {
                    let new = m[old]
                    if new != "" {
                        p.package_public.imports[i] = new
                    }
                }
            }
            m.clear()
        }
    }
    if list_json_fields.need_any("Deps", "DepsErrors") {
        let mutable all = pkgs
        if not (*list_deps) {
            all = load::package_list(pkgs)
        }
        if list_json_fields.need_any("Deps") {
            for p in all {
                collect_deps(p)
            }
        }
        if list_json_fields.need_any("DepsErrors") {
            for p in all {
                collect_deps_errors(p)
            }
        }
    }
    if *list_retracted {
        let mutable mod_to_arg = ({&modinfo::ModulePublic: string})::new()
        let mutable arg_to_mods = ({string: [&modinfo::ModulePublic]})::new()
        let mutable args: [string] = nil
        let add_module = function(mod: &modinfo::ModulePublic) {
            if mod.version == "" {
                return
            }
            let arg = fmt::sprintf("%s@%s", mod.path, mod.version)
            if arg_to_mods[arg] == nil {
                args = args.appending(arg)
            }
            arg_to_mods[arg] = arg_to_mods[arg].appending(mod)
            mod_to_arg[mod] = arg
        }
        for p in pkgs {
            if p.package_public.module == nil {
                continue
            }
            add_module(p.package_public.module)
            if p.package_public.module.replace != nil {
                add_module(p.package_public.module.replace)
            }
        }
        if args.length() > 0 {
            let mutable mode: modload::ListMode = 0
            if *list_retracted {
                mode |= modload::LIST_RETRACTED
            }
            let (rmods, err) = modload::list_modules(module_loader, ctx, args, mode, *list_reuse)
            if err != nil and not (*list_e) {
                base::error(err)
            }
            for (i, arg) in args {
                let rmod = rmods[i]
                for mod in arg_to_mods[arg] {
                    mod.retracted = rmod.retracted
                    if rmod.error != nil and mod.error == nil {
                        mod.error = rmod.error
                    }
                }
            }
        }
    }
    for p in pkgs {
        let n_raw = p.internal.raw_imports.length()
        for (i, path) in p.package_public.imports {
            let mutable src_path: string = ""
            if i < n_raw {
                src_path = p.internal.raw_imports[i]
            } else {
                src_path = p.internal.compiled_imports[i - n_raw]
            }
            if path != src_path {
                if p.package_public.import_map == nil {
                    p.package_public.import_map = ({string: string})::new()
                }
                p.package_public.import_map[src_path] = path
            }
        }
    }
    for p in pkgs {
        do(&p.package_public)
    }
}

// load_package_list is like load.PackageList, but prints error messages and exits
// with nonzero status if listE is not set and any package in the expanded list
// has errors.
function load_package_list(roots: [&load::Package]) -> [&load::Package] {
    let pkgs = load::package_list(roots)
    if not (*list_e) {
        for pkg in pkgs {
            if pkg.package_public.error != nil {
                base::errorf("%v", pkg.package_public.error)
            }
        }
    }
    return pkgs
}

// collect_deps populates p.Deps by iterating over p.Internal.Imports.
// collectDeps must be called on all of p's Imports before being called on p.
function collect_deps(mutable p: &load::Package) {
    let mutable deps = ({string: boolean})::new()
    for p in p.internal.imports {
        deps[p.package_public.import_path] = true
        for q in p.package_public.deps {
            deps[q] = true
        }
    }
    p.package_public.deps = ([string])::with_capacity(deps.length())
    for dep in deps.keys() {
        p.package_public.deps = p.package_public.deps.appending(dep)
    }
    sort::strings(p.package_public.deps)
}

// collect_deps_errors populates p.DepsErrors by iterating over p.Internal.Imports.
// collectDepsErrors must be called on all of p's Imports before being called on p.
function collect_deps_errors(mutable p: &load::Package) {
    let mutable deps_errors = ({&load::PackageError: boolean})::new()
    for p in p.internal.imports {
        if p.package_public.error != nil {
            deps_errors[p.package_public.error] = true
        }
        for q in p.package_public.deps_errors {
            deps_errors[q] = true
        }
    }
    p.package_public.deps_errors = ([&load::PackageError])::with_capacity(deps_errors.length())
    for deperr in deps_errors.keys() {
        p.package_public.deps_errors = p.package_public.deps_errors.appending(deperr)
    }
    sort::slice(p.package_public.deps_errors, function(i: integer, j: integer) -> boolean {
        let stki = p.package_public.deps_errors[i].import_stack
        let stkj = p.package_public.deps_errors[j].import_stack
        if stki.length() == 0 {
            if stkj.length() != 0 {
                return true
            }
            return p.package_public.deps_errors[i].err.error() < p.package_public.deps_errors[j].err.error()
        } else if stkj.length() == 0 {
            return false
        }
        let pathi = stki[stki.length() - 1]
        let pathj = stkj[stkj.length() - 1]
        return pathi.pkg < pathj.pkg
    })
}

// TrackingWriter tracks the last byte written on every write so
// we can avoid printing a newline if one was already written or
// if there is no output at all.
export struct TrackingWriter {
    w: &bufio::Writer,
    last: byte,
}

function new_tracking_writer(w: io::Writer) -> &TrackingWriter {
    return &TrackingWriter { w: bufio::new_writer(w), last: '\n' }
}

export function (mutable t: &TrackingWriter).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = t.w.write(p)
    if n > 0 {
        t.last = p[n - 1]
    }
    return (n, err)
}

export function (mutable t: &TrackingWriter).flush() {
    t.w.flush()
}

export function (t: &TrackingWriter).need_nl() -> boolean {
    return t.last != '\n'
}
