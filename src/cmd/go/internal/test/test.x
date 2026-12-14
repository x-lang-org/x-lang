// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/test/test.go
module test

import bytes
import context
import errors
import fmt
import internal.coverage
import internal.platform
import io
import io.fs
import os
import os.exec
import path.filepath
import regexp
import slices
import strconv
import strings
import sync
import sync.atomic
import time
import cmd.go.internal.base
import cmd.go.internal.cache
import cmd.go.internal.cfg
import cmd.go.internal.load
import cmd.go.internal.lockedfile
import cmd.go.internal.modload
import cmd.go.internal.search
import cmd.go.internal.str
import cmd.go.internal.trace
import cmd.go.internal.work
import cmd.internal.test2json
import "golang.org/x/mod/module" as module_val

// Break init loop.
function init() {
    cmd_test.run = run_test
}

const TEST_USAGE = "go test [build/test flags] [packages] [build/test flags & test binary flags]"

export let mutable cmd_test = &base::Command {
    custom_flags: true,
    usage_line: TEST_USAGE,
    short: "test packages",
    long: "\n'Go test' automates testing the packages named by the import paths.\nIt prints a summary of the test results in the format:\n\n\tok   archive/tar   0.011s\n\tFAIL archive/zip   0.022s\n\tok   compress/gzip 0.033s\n\t...\n\nfollowed by detailed output for each failed package.\n\n'Go test' recompiles each package along with any files with names matching\nthe file pattern \"*_test.go\".\nThese additional files can contain test functions, benchmark functions, fuzz\ntests and example functions. See 'go help testfunc' for more.\nEach listed package causes the execution of a separate test binary.\nFiles whose names begin with \"_\" (including \"_test.go\") or \".\" are ignored.\n\nTest files that declare a package with the suffix \"_test\" will be compiled as a\nseparate package, and then linked and run with the main test binary.\n\nThe go tool will ignore a directory named \"testdata\", making it available\nto hold ancillary data needed by the tests.\n\nAs part of building a test binary, go test runs go vet on the package\nand its test source files to identify significant problems. If go vet\nfinds any problems, go test reports those and does not run the test\nbinary. Only a high-confidence subset of the default go vet checks are\nused. That subset is: atomic, bools, buildtag, directive, errorsas,\nifaceassert, nilfunc, printf, stdversion, stringintconv, and tests.\nYou can see the documentation for these and other vet tests via\n\"go doc cmd/vet\". To disable the running of go vet, use the -vet=off flag.\nTo run all checks, use the -vet=all flag.\n\nAll test output and summary lines are printed to the go command's\nstandard output, even if the test printed them to its own standard\nerror. (The go command's standard error is reserved for printing\nerrors building the tests.)\n\nThe go command places $GOROOT/bin at the beginning of $PATH\nin the test's environment, so that tests that execute\n'go' commands use the same 'go' as the parent 'go test' command.\n\nGo test runs in two different modes:\n\nThe first, called local directory mode, occurs when go test is\ninvoked with no package arguments (for example, 'go test' or 'go\ntest -v'). In this mode, go test compiles the package sources and\ntests found in the current directory and then runs the resulting\ntest binary. In this mode, caching (discussed below) is disabled.\nAfter the package test finishes, go test prints a summary line\nshowing the test status ('ok' or 'FAIL'), package name, and elapsed\ntime.\n\nThe second, called package list mode, occurs when go test is invoked\nwith explicit package arguments (for example 'go test math', 'go\ntest ./...', and even 'go test .'). In this mode, go test compiles\nand tests each of the packages listed on the command line. If a\npackage test passes, go test prints only the final 'ok' summary\nline. If a package test fails, go test prints the full test output.\nIf invoked with the -bench or -v flag, go test prints the full\noutput even for passing package tests, in order to display the\nrequested benchmark results or verbose logging. After the package\ntests for all of the listed packages finish, and their output is\nprinted, go test prints a final 'FAIL' status if any package test\nhas failed.\n\nIn package list mode only, go test caches successful package test\nresults to avoid unnecessary repeated running of tests. When the\nresult of a test can be recovered from the cache, go test will\nredisplay the previous output instead of running the test binary\nagain. When this happens, go test prints '(cached)' in place of the\nelapsed time in the summary line.\n\nThe rule for a match in the cache is that the run involves the same\ntest binary and the flags on the command line come entirely from a\nrestricted set of 'cacheable' test flags, defined as -benchtime,\n-coverprofile, -cpu, -failfast, -fullpath, -list, -outputdir, -parallel,\n-run, -short, -skip, -timeout and -v.\nIf a run of go test has any test or non-test flags outside this set,\nthe result is not cached. To disable test caching, use any test flag\nor argument other than the cacheable flags. The idiomatic way to disable\ntest caching explicitly is to use -count=1. Tests that open files within\nthe package's module or that consult environment variables only\nmatch future runs in which the files and environment variables are\nunchanged. A cached test result is treated as executing in no time\nat all, so a successful package test result will be cached and\nreused regardless of -timeout setting.\n\nIn addition to the build flags, the flags handled by 'go test' itself are:\n\n\t-args\n\t    Pass the remainder of the command line (everything after -args)\n\t    to the test binary, uninterpreted and unchanged.\n\t    Because this flag consumes the remainder of the command line,\n\t    the package list (if present) must appear before this flag.\n\n\t-c\n\t    Compile the test binary to pkg.test in the current directory but do not run it\n\t    (where pkg is the last element of the package's import path).\n\t    The file name or target directory can be changed with the -o flag.\n\n\t-exec xprog\n\t    Run the test binary using xprog. The behavior is the same as\n\t    in 'go run'. See 'go help run' for details.\n\n\t-json\n\t    Convert test output to JSON suitable for automated processing.\n\t    See 'go doc test2json' for the encoding details.\n\t    Also emits build output in JSON. See 'go help buildjson'.\n\n\t-o file\n\t    Save a copy of the test binary to the named file.\n\t    The test still runs (unless -c is specified).\n\t    If file ends in a slash or names an existing directory,\n\t    the test is written to pkg.test in that directory.\n\nThe test binary also accepts flags that control execution of the test; these\nflags are also accessible by 'go test'. See 'go help testflag' for details.\n\nFor more about build flags, see 'go help build'.\nFor more about specifying packages, see 'go help packages'.\n\nSee also: go build, go vet.\n",
}

export let mutable help_testflag = &base::Command { usage_line: "testflag", short: "testing flags", long: "\nThe 'go test' command takes both flags that apply to 'go test' itself\nand flags that apply to the resulting test binary.\n\nSeveral of the flags control profiling and write an execution profile\nsuitable for \"go tool pprof\"; run \"go tool pprof -h\" for more\ninformation. The -sample_index=alloc_space, -sample_index=alloc_objects,\nand -show_bytes options of pprof control how the information is presented.\n\nThe following flags are recognized by the 'go test' command and\ncontrol the execution of any test:\n\n\t-artifacts\n\t    Save test artifacts in the directory specified by -outputdir.\n\t    See 'go doc testing.T.ArtifactDir'.\n\n\t-bench regexp\n\t    Run only those benchmarks matching a regular expression.\n\t    By default, no benchmarks are run.\n\t    To run all benchmarks, use '-bench .' or '-bench=.'.\n\t    The regular expression is split by unbracketed slash (/)\n\t    characters into a sequence of regular expressions, and each\n\t    part of a benchmark's identifier must match the corresponding\n\t    element in the sequence, if any. Possible parents of matches\n\t    are run with b.N=1 to identify sub-benchmarks. For example,\n\t    given -bench=X/Y, top-level benchmarks matching X are run\n\t    with b.N=1 to find any sub-benchmarks matching Y, which are\n\t    then run in full.\n\n\t-benchtime t\n\t    Run enough iterations of each benchmark to take t, specified\n\t    as a time.Duration (for example, -benchtime 1h30s).\n\t    The default is 1 second (1s).\n\t    The special syntax Nx means to run the benchmark N times\n\t    (for example, -benchtime 100x).\n\n\t-count n\n\t    Run each test, benchmark, and fuzz seed n times (default 1).\n\t    If -cpu is set, run n times for each GOMAXPROCS value.\n\t    Examples are always run once. -count does not apply to\n\t    fuzz tests matched by -fuzz.\n\n\t-cover\n\t    Enable coverage analysis.\n\t    Note that because coverage works by annotating the source\n\t    code before compilation, compilation and test failures with\n\t    coverage enabled may report line numbers that don't correspond\n\t    to the original sources.\n\n\t-covermode set,count,atomic\n\t    Set the mode for coverage analysis for the package[s]\n\t    being tested. The default is \"set\" unless -race is enabled,\n\t    in which case it is \"atomic\".\n\t    The values:\n\t\tset: bool: does this statement run?\n\t\tcount: int: how many times does this statement run?\n\t\tatomic: int: count, but correct in multithreaded tests;\n\t\t\tsignificantly more expensive.\n\t    Sets -cover.\n\n\t-coverpkg pattern1,pattern2,pattern3\n\t    Apply coverage analysis in each test to packages whose import paths\n\t    match the patterns. The default is for each test to analyze only\n\t    the package being tested. See 'go help packages' for a description\n\t    of package patterns. Sets -cover.\n\n\t-cpu 1,2,4\n\t    Specify a list of GOMAXPROCS values for which the tests, benchmarks or\n\t    fuzz tests should be executed. The default is the current value\n\t    of GOMAXPROCS. -cpu does not apply to fuzz tests matched by -fuzz.\n\n\t-failfast\n\t    Do not start new tests after the first test failure.\n\n\t-fullpath\n\t    Show full file names in the error messages.\n\n\t-fuzz regexp\n\t    Run the fuzz test matching the regular expression. When specified,\n\t    the command line argument must match exactly one package within the\n\t    main module, and regexp must match exactly one fuzz test within\n\t    that package. Fuzzing will occur after tests, benchmarks, seed corpora\n\t    of other fuzz tests, and examples have completed. See the Fuzzing\n\t    section of the testing package documentation for details.\n\n\t-fuzztime t\n\t    Run enough iterations of the fuzz target during fuzzing to take t,\n\t    specified as a time.Duration (for example, -fuzztime 1h30s).\n\t\tThe default is to run forever.\n\t    The special syntax Nx means to run the fuzz target N times\n\t    (for example, -fuzztime 1000x).\n\n\t-fuzzminimizetime t\n\t    Run enough iterations of the fuzz target during each minimization\n\t    attempt to take t, as specified as a time.Duration (for example,\n\t    -fuzzminimizetime 30s).\n\t\tThe default is 60s.\n\t    The special syntax Nx means to run the fuzz target N times\n\t    (for example, -fuzzminimizetime 100x).\n\n\t-json\n\t    Log verbose output and test results in JSON. This presents the\n\t    same information as the -v flag in a machine-readable format.\n\n\t-list regexp\n\t    List tests, benchmarks, fuzz tests, or examples matching the regular\n\t    expression. No tests, benchmarks, fuzz tests, or examples will be run.\n\t    This will only list top-level tests. No subtest or subbenchmarks will be\n\t    shown.\n\n\t-outputdir directory\n\t    Place output files from profiling and test artifacts in the\n\t    specified directory, by default the directory in which \"go test\" is running.\n\n\t-parallel n\n\t    Allow parallel execution of test functions that call t.Parallel, and\n\t    fuzz targets that call t.Parallel when running the seed corpus.\n\t    The value of this flag is the maximum number of tests to run\n\t    simultaneously.\n\t    While fuzzing, the value of this flag is the maximum number of\n\t    subprocesses that may call the fuzz function simultaneously, regardless of\n\t    whether T.Parallel is called.\n\t    By default, -parallel is set to the value of GOMAXPROCS.\n\t    Setting -parallel to values higher than GOMAXPROCS may cause degraded\n\t    performance due to CPU contention, especially when fuzzing.\n\t    Note that -parallel only applies within a single test binary.\n\t    The 'go test' command may run tests for different packages\n\t    in parallel as well, according to the setting of the -p flag\n\t    (see 'go help build').\n\n\t-run regexp\n\t    Run only those tests, examples, and fuzz tests matching the regular\n\t    expression. For tests, the regular expression is split by unbracketed\n\t    slash (/) characters into a sequence of regular expressions, and each\n\t    part of a test's identifier must match the corresponding element in\n\t    the sequence, if any. Note that possible parents of matches are\n\t    run too, so that -run=X/Y matches and runs and reports the result\n\t    of all tests matching X, even those without sub-tests matching Y,\n\t    because it must run them to look for those sub-tests.\n\t    See also -skip.\n\n\t-short\n\t    Tell long-running tests to shorten their run time.\n\t    It is off by default but set during all.bash so that installing\n\t    the Go tree can run a sanity check but not spend time running\n\t    exhaustive tests.\n\n\t-shuffle off,on,N\n\t    Randomize the execution order of tests and benchmarks.\n\t    It is off by default. If -shuffle is set to on, then it will seed\n\t    the randomizer using the system clock. If -shuffle is set to an\n\t    integer N, then N will be used as the seed value. In both cases,\n\t    the seed will be reported for reproducibility.\n\n\t-skip regexp\n\t    Run only those tests, examples, fuzz tests, and benchmarks that\n\t    do not match the regular expression. Like for -run and -bench,\n\t    for tests and benchmarks, the regular expression is split by unbracketed\n\t    slash (/) characters into a sequence of regular expressions, and each\n\t    part of a test's identifier must match the corresponding element in\n\t    the sequence, if any.\n\n\t-timeout d\n\t    If a test binary runs longer than duration d, panic.\n\t    If d is 0, the timeout is disabled.\n\t    The default is 10 minutes (10m).\n\n\t-v\n\t    Verbose output: log all tests as they are run. Also print all\n\t    text from Log and Logf calls even if the test succeeds.\n\n\t-vet list\n\t    Configure the invocation of \"go vet\" during \"go test\"\n\t    to use the comma-separated list of vet checks.\n\t    If list is empty, \"go test\" runs \"go vet\" with a curated list of\n\t    checks believed to be always worth addressing.\n\t    If list is \"off\", \"go test\" does not run \"go vet\" at all.\n\nThe following flags are also recognized by 'go test' and can be used to\nprofile the tests during execution:\n\n\t-benchmem\n\t    Print memory allocation statistics for benchmarks.\n\t    Allocations made in C or using C.malloc are not counted.\n\n\t-blockprofile block.out\n\t    Write a goroutine blocking profile to the specified file\n\t    when all tests are complete.\n\t    Writes test binary as -c would.\n\n\t-blockprofilerate n\n\t    Control the detail provided in goroutine blocking profiles by\n\t    calling runtime.SetBlockProfileRate with n.\n\t    See 'go doc runtime.SetBlockProfileRate'.\n\t    The profiler aims to sample, on average, one blocking event every\n\t    n nanoseconds the program spends blocked. By default,\n\t    if -test.blockprofile is set without this flag, all blocking events\n\t    are recorded, equivalent to -test.blockprofilerate=1.\n\n\t-coverprofile cover.out\n\t    Write a coverage profile to the file after all tests have passed.\n\t    Sets -cover.\n\n\t-cpuprofile cpu.out\n\t    Write a CPU profile to the specified file before exiting.\n\t    Writes test binary as -c would.\n\n\t-memprofile mem.out\n\t    Write an allocation profile to the file after all tests have passed.\n\t    Writes test binary as -c would.\n\n\t-memprofilerate n\n\t    Enable more precise (and expensive) memory allocation profiles by\n\t    setting runtime.MemProfileRate. See 'go doc runtime.MemProfileRate'.\n\t    To profile all memory allocations, use -test.memprofilerate=1.\n\n\t-mutexprofile mutex.out\n\t    Write a mutex contention profile to the specified file\n\t    when all tests are complete.\n\t    Writes test binary as -c would.\n\n\t-mutexprofilefraction n\n\t    Sample 1 in n stack traces of goroutines holding a\n\t    contended mutex.\n\n\t-trace trace.out\n\t    Write an execution trace to the specified file before exiting.\n\nEach of these flags is also recognized with an optional 'test.' prefix,\nas in -test.v. When invoking the generated test binary (the result of\n'go test -c') directly, however, the prefix is mandatory.\n\nThe 'go test' command rewrites or removes recognized flags,\nas appropriate, both before and after the optional package list,\nbefore invoking the test binary.\n\nFor instance, the command\n\n\tgo test -v -myflag testdata -cpuprofile=prof.out -x\n\nwill compile the test binary and then run it as\n\n\tpkg.test -test.v -myflag testdata -test.cpuprofile=prof.out\n\n(The -x flag is removed because it applies only to the go command's\nexecution, not to the test itself.)\n\nThe test flags that generate profiles (other than for coverage) also\nleave the test binary in pkg.test for use when analyzing the profiles.\n\nWhen 'go test' runs a test binary, it does so from within the\ncorresponding package's source code directory. Depending on the test,\nit may be necessary to do the same when invoking a generated test\nbinary directly. Because that directory may be located within the\nmodule cache, which may be read-only and is verified by checksums, the\ntest must not write to it or any other directory within the module\nunless explicitly requested by the user (such as with the -fuzz flag,\nwhich writes failures to testdata/fuzz).\n\nThe command-line package list, if present, must appear before any\nflag not known to the go test command. Continuing the example above,\nthe package list would have to appear before -myflag, but could appear\non either side of -v.\n\nWhen 'go test' runs in package list mode, 'go test' caches successful\npackage test results to avoid unnecessary repeated running of tests. To\ndisable test caching, use any test flag or argument other than the\ncacheable flags. The idiomatic way to disable test caching explicitly\nis to use -count=1.\n\nTo keep an argument for a test binary from being interpreted as a\nknown flag or a package name, use -args (see 'go help test') which\npasses the remainder of the command line through to the test binary\nuninterpreted and unaltered.\n\nFor instance, the command\n\n\tgo test -v -args -x -v\n\nwill compile the test binary and then run it as\n\n\tpkg.test -test.v -x -v\n\nSimilarly,\n\n\tgo test -args math\n\nwill compile the test binary and then run it as\n\n\tpkg.test math\n\nIn the first example, the -x and the second -v are passed through to the\ntest binary unchanged and with no effect on the go command itself.\nIn the second example, the argument math is passed through to the test\nbinary, instead of being interpreted as the package list.\n" }

export let help_testfunc = &base::Command { usage_line: "testfunc", short: "testing functions", long: "\nThe 'go test' command expects to find test, benchmark, and example functions\nin the \"*_test.go\" files corresponding to the package under test.\n\nA test function is one named TestXxx (where Xxx does not start with a\nlower case letter) and should have the signature,\n\n\tfunc TestXxx(t *testing.T) { ... }\n\nA benchmark function is one named BenchmarkXxx and should have the signature,\n\n\tfunc BenchmarkXxx(b *testing.B) { ... }\n\nA fuzz test is one named FuzzXxx and should have the signature,\n\n\tfunc FuzzXxx(f *testing.F) { ... }\n\nAn example function is similar to a test function but, instead of using\n*testing.T to report success or failure, prints output to os.Stdout.\nIf the last comment in the function starts with \"Output:\" then the output\nis compared exactly against the comment (see examples below). If the last\ncomment begins with \"Unordered output:\" then the output is compared to the\ncomment, however the order of the lines is ignored. An example with no such\ncomment is compiled but not executed. An example with no text after\n\"Output:\" is compiled, executed, and expected to produce no output.\n\nGodoc displays the body of ExampleXxx to demonstrate the use\nof the function, constant, or variable Xxx. An example of a method M with\nreceiver type T or *T is named ExampleT_M. There may be multiple examples\nfor a given function, constant, or variable, distinguished by a trailing _xxx,\nwhere xxx is a suffix not beginning with an upper case letter.\n\nHere is an example of an example:\n\n\tfunc ExamplePrintln() {\n\t\tPrintln(\"The output of\\nthis example.\")\n\t\t// Output: The output of\n\t\t// this example.\n\t}\n\nHere is another example where the ordering of the output is ignored:\n\n\tfunc ExamplePerm() {\n\t\tfor _, value := range Perm(4) {\n\t\t\tfmt.Println(value)\n\t\t}\n\n\t\t// Unordered output: 4\n\t\t// 2\n\t\t// 1\n\t\t// 3\n\t\t// 0\n\t}\n\nThe entire test file is presented as the example when it contains a single\nexample function, at least one other function, type, variable, or constant\ndeclaration, and no tests, benchmarks, or fuzz tests.\n\nSee the documentation of the testing package for more information.\n" }

let mutable test_artifacts: boolean = false

let mutable test_bench: string = ""

let mutable test_c: boolean = false

let mutable test_cover_pkgs: [&load::Package] = nil

let mutable test_cover_profile: string = ""

let mutable test_fail_fast: boolean = false

let mutable test_fuzz: string = ""

let mutable test_json: boolean = false

let mutable test_list: string = ""

let mutable test_o: string = ""

let mutable test_output_dir = OutputdirFlag {}

let mutable test_shuffle = ShuffleFlag {}

let mutable test_timeout: time::Duration = 0

let mutable test_v = TestVFlag {}

let mutable test_vet = VetFlag { flags: default_vet_flags }

struct TestVFlag {
    on: boolean,
    json: boolean,
}

export function (&TestVFlag).is_bool_flag() -> boolean {
    return true
}

export function (mutable f: &TestVFlag).set(arg: string) -> Error {
    {
        let (v, err) = strconv::parse_bool(arg)
        if err == nil {
            f.on = v
            f.json = false
            return nil
        }
    }
    if arg == "test2json" {
        f.on = true
        f.json = true
        return nil
    }
    return fmt::errorf("invalid flag -test.v=%s", arg)
}

export function (f: &TestVFlag).string() -> string {
    if f.json {
        return "test2json"
    }
    if f.on {
        return "true"
    }
    return "false"
}

let mutable test_args: [string] = nil

let mutable pkg_args: [string] = nil

let mutable pkgs: [&load::Package] = nil

let mutable test_help: boolean = false

let mutable test_kill_timeout = 100 * 365 * 24 * time::HOUR

let mutable test_wait_delay: time::Duration = 0

let mutable test_cache_expire = time::Time {}

let mutable test_should_fail_fast = atomic::Bool {}

let mutable test_block_profile: string = ""

let mutable test_cpu_profile: string = ""

let mutable test_mem_profile: string = ""

let mutable test_mutex_profile: string = ""

let mutable test_trace: string = ""

let mutable test_o_dir = false

// test_profile returns the name of an arbitrary single-package profiling flag
// that is set, if any.
function test_profile() -> string {
    when {
        test_block_profile != "" => {
            return "-blockprofile"
        }
        test_cpu_profile != "" => {
            return "-cpuprofile"
        }
        test_mem_profile != "" => {
            return "-memprofile"
        }
        test_mutex_profile != "" => {
            return "-mutexprofile"
        }
        test_trace != "" => {
            return "-trace"
        }
        _ => {
            return ""
        }
    }
}

// test_need_binary reports whether the test needs to keep the binary around.
function test_need_binary() -> boolean {
    when {
        test_block_profile != "" => {
            return true
        }
        test_cpu_profile != "" => {
            return true
        }
        test_mem_profile != "" => {
            return true
        }
        test_mutex_profile != "" => {
            return true
        }
        test_o != "" => {
            return true
        }
        _ => {
            return false
        }
    }
}

// test_show_pass reports whether the output for a passing test should be shown.
function test_show_pass() -> boolean {
    return test_v.on or test_list != "" or test_help
}

let default_vet_flags = [
    "-atomic", "-bools", "-buildtag", "-directive", "-errorsas", "-ifaceassert", "-nilfunc",
    "-printf", "-slog", "-stdversion", "-stringintconv", "-tests"
]

function run_test(mutable ctx: context::Context, mutable cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    (pkg_args, test_args) = test_flags(args)
    module_loader.init_workfile()
    if cfg::debug_trace != "" {
        let mutable close: () -> Error = nil
        let mutable err: Error = nil
        (ctx, close, err) = trace::start(ctx, cfg::debug_trace)
        if err != nil {
            base::fatalf("failed to start trace: %v", err)
        }
        defer function() {
            {
                let err = close()
                if err != nil {
                    base::fatalf("failed to stop trace: %v", err)
                }
            }
        }()
    }
    let mutable span: &trace::Span = nil
    (ctx, span) = trace::start_span(ctx, fmt::sprint("Running ", cmd.name(), " command"))
    defer span.done()
    work::find_exec_cmd()
    work::build_init(module_loader)
    work::vet_flags = test_vet.flags
    work::vet_explicit = test_vet.explicit
    work::vet_tool = base::tool("vet")
    let pkg_opts = load::PackageOpts { mod_resolve_tests: true }
    pkgs = load::packages_and_errors(module_loader, ctx, pkg_opts, pkg_args)
    if pkgs.length() == 0 {
        base::fatalf("no packages to test")
    }
    if test_fuzz != "" {
        if not platform::fuzz_supported(cfg::goos, cfg::goarch) {
            base::fatalf("-fuzz flag is not supported on %s/%s", cfg::goos, cfg::goarch)
        }
        if pkgs.length() != 1 {
            base::fatalf("cannot use -fuzz flag with multiple packages")
        }
        if test_cover_profile != "" {
            base::fatalf("cannot use -coverprofile flag with -fuzz flag")
        }
        {
            let profile_flag = test_profile()
            if profile_flag != "" {
                base::fatalf("cannot use %s flag with -fuzz flag", profile_flag)
            }
        }
        let mutable main_mods = module_loader.main_modules
        {
            let m = pkgs[0].package_public.module
            if m != nil and m.path != "" {
                if not main_mods.contains(m.path) {
                    base::fatalf("cannot use -fuzz flag on package outside the main module")
                }
            } else if pkgs[0].package_public.standard and module_loader.enabled() {
                if strings::has_prefix(pkgs[0].package_public.import_path, "cmd/") {
                    if not main_mods.contains("cmd") or not main_mods.in_goroot_src(module_val::Version { path: "cmd" }) {
                        base::fatalf("cannot use -fuzz flag on package outside the main module")
                    }
                } else {
                    if not main_mods.contains("std") or not main_mods.in_goroot_src(module_val::Version { path: "std" }) {
                        base::fatalf("cannot use -fuzz flag on package outside the main module")
                    }
                }
            }
        }
    }
    if test_profile() != "" and pkgs.length() != 1 {
        base::fatalf("cannot use %s flag with multiple packages", test_profile())
    }
    if test_o != "" {
        if strings::has_suffix(test_o, "/") or strings::has_suffix(test_o, os::PATH_SEPARATOR as string) {
            test_o_dir = true
        } else {
            {
                let (fi, err) = os::stat(test_o)
                if err == nil and fi.is_dir() {
                    test_o_dir = true
                }
            }
        }
    }
    if pkgs.length() > 1 and (test_c or test_o != "") and not base::is_null(test_o) {
        if test_o != "" and not test_o_dir {
            base::fatalf("with multiple packages, -o must refer to a directory or %s", os::DEV_NULL)
        }
        let mutable pkgs_for_binary = ({string: [&load::Package]})::new()
        for p in pkgs {
            let test_binary = test_binary_name(p)
            pkgs_for_binary[test_binary] = pkgs_for_binary[test_binary].appending(p)
        }
        for (test_binary, pkgs) in pkgs_for_binary {
            if pkgs.length() > 1 {
                let mutable buf = strings::Builder {}
                for pkg in pkgs {
                    buf.write_string(pkg.package_public.import_path)
                    buf.write_string("\n")
                }
                base::errorf("cannot write test binary %s for multiple packages:\n%s", test_binary, buf.string())
            }
        }
        base::exit_if_errors()
    }
    init_cover_profile()
    defer close_cover_profile()
    if test_timeout > 0 and test_fuzz == "" and test_bench == "" {
        {
            let wd = test_timeout / 10
            if wd < 5 * time::SECOND {
                test_wait_delay = 5 * time::SECOND
            } else {
                test_wait_delay = wd
            }
        }
        if test_wait_delay < 1 * time::MINUTE {
            test_kill_timeout = test_timeout + 1 * time::MINUTE
        } else {
            test_kill_timeout = test_timeout + test_wait_delay
        }
    }
    {
        let (dir, _, _) = cache::default_dir()
        if dir != "off" {
            {
                let (data, _) = lockedfile::read(filepath::join(dir, "testexpire.txt"))
                if data.length() > 0 and data[data.length() - 1] == '\n' {
                    {
                        let (t, err) = strconv::parse_int(data[..<data.length() - 1] as string, 10, 64)
                        if err == nil {
                            test_cache_expire = time::unix(0, t)
                        }
                    }
                }
            }
        }
    }
    let mutable b = work::new_builder("", module_loader.vendor_dir_or_empty)
    defer function() {
        {
            let err = b.close()
            if err != nil {
                base::fatal(err)
            }
        }
    }()
    let mutable builds: [&work::Action] = nil
    let mutable runs: [&work::Action] = nil
    let mutable prints: [&work::Action] = nil
    let mutable write_cover_meta_act: &work::Action = nil
    if cfg::build_cover_pkg != nil {
        let mutable match = ([(&modload::Loader, &load::Package) -> boolean])::with_length(cfg::build_cover_pkg.length())
        for i in 0..<cfg::build_cover_pkg.length() {
            match[i] = load::match_package(cfg::build_cover_pkg[i], base::cwd())
        }
        let plist = load::test_package_list(module_loader, ctx, pkg_opts, pkgs)
        test_cover_pkgs = load::select_cover_packages(module_loader, plist, match, "test")
        if test_cover_pkgs.length() > 0 {
            write_cover_meta_act = &work::Action { mode: "write coverage meta-data file", actor: work::write_cover_meta_files_file as work::ActorFunc, objdir: b.new_objdir() }
            for p in test_cover_pkgs {
                p.internal.cover.gen_meta = true
            }
        }
    }
    if test_fuzz != "" {
        let skip_instrumentation = {
            "context": true,
            "internal/fuzz": true,
            "internal/godebug": true,
            "internal/runtime/maps": true,
            "internal/sync": true,
            "reflect": true,
            "runtime": true,
            "sync": true,
            "sync/atomic": true,
            "syscall": true,
            "testing": true,
            "time": true,
        }
        for p in load::test_package_list(module_loader, ctx, pkg_opts, pkgs) {
            if not skip_instrumentation[p.package_public.import_path] {
                p.internal.fuzz_instrument = true
            }
        }
    }
    let mutable all_imports = ({&load::Package: boolean})::new()
    for p in pkgs {
        if p.package_public.error != nil and p.package_public.error.is_import_cycle {
            continue
        }
        for p1 in p.internal.imports {
            all_imports[p1] = true
        }
    }
    if cfg::build_cover {
        for p in pkgs {
            if cfg::build_cover_mode == "atomic" and p.package_public.import_path != "sync/atomic" {
                load::ensure_import(module_loader, p, "sync/atomic")
            }
            if p.package_public.test_go_files.length() + p.package_public.x_test_go_files.length() == 0 and cfg::build_cover_pkg == nil {
                p.internal.cover.gen_meta = true
            }
            if cfg::build_cover {
                if p.internal.cover.gen_meta {
                    p.internal.cover.mode = cfg::build_cover_mode
                }
            }
        }
    }
    for p in pkgs {
        let report_err = function(perr: &load::Package, err: Error) {
            let str = err.error()
            if p.package_public.import_path != "" {
                load::default_printer().errorf(perr, "# %s\n%s", p.package_public.import_path, str)
            } else {
                load::default_printer().errorf(perr, "%s", str)
            }
        }
        let report_setup_failed = function(mutable perr: &load::Package, err: Error) {
            let mutable stdout: io::Writer = os::stdout
            if test_json {
                let mutable json = test2json::new_converter(stdout, p.package_public.import_path, test2json::TIMESTAMP)
                defer function() {
                    json.exited(err)
                    json.close()
                }()
                if gotestjsonbuildtext.value() == "1" {
                    gotestjsonbuildtext.inc_non_default()
                } else {
                    json.set_failed_build(perr.desc())
                }
                stdout = json
            }
            fmt::fprintf(stdout, "FAIL\t%s [setup failed]\n", p.package_public.import_path)
            base::set_exit_status(1)
        }
        let mutable first_err_pkg: &load::Package = nil
        load::package_errors([p], function(p: &load::Package) {
            report_err(p, p.package_public.error)
            if first_err_pkg == nil {
                first_err_pkg = p
            }
        })
        if first_err_pkg != nil {
            report_setup_failed(first_err_pkg, first_err_pkg.package_public.error)
            continue
        }
        let (build_test, run_test, print_test, perr, err) = builder_test(module_loader, b, ctx, pkg_opts, p, all_imports[p], write_cover_meta_act)
        if err != nil {
            report_err(perr, err)
            report_setup_failed(perr, err)
            continue
        }
        builds = builds.appending(build_test)
        runs = runs.appending(run_test)
        prints = prints.appending(print_test)
    }
    let mutable prev_barrier: &work::Action = nil
    let mutable ch = Channel<struct {}>::new()
    ch.close()
    for a in runs {
        {
            let (mutable r, ok) = try_as<&RunTestActor>(a.actor)
            if ok {
                let mutable barrier = &work::Action { mode: "test barrier", deps: slices::clip(a.deps) }
                if prev_barrier != nil {
                    barrier.deps = barrier.deps.appending(prev_barrier)
                }
                a.deps = [barrier]
                prev_barrier = barrier
                r.prev = ch
                ch = Channel<struct {}>::new()
                r.next = ch
            }
        }
    }
    let root = &work::Action { mode: "go test", actor: print_exit_status as work::ActorFunc, deps: prints }
    for (i, a) in prints {
        if i > 0 {
            a.deps = a.deps.appending(prints[i - 1])
        }
    }
    if not test_c and test_bench != "" {
        for (i, run) in runs {
            if i == 0 {
                run.deps = run.deps.extend(builds)
            } else {
                run.deps = run.deps.appending(prints[i - 1])
            }
        }
    }
    b.do(ctx, root)
}

let windows_bad_words = ["install", "patch", "setup", "update"]

function builder_test(ld: &modload::Loader, mutable b: &work::Builder, ctx: context::Context, pkg_opts: load::PackageOpts, mutable p: &load::Package, imported: boolean, mutable write_cover_meta_act: &work::Action) -> (&work::Action, &work::Action, &work::Action, &load::Package, Error) {
    let mutable build_action: &work::Action = nil
    let mutable run_action: &work::Action = nil
    let mutable print_action: &work::Action = nil
    let mutable perr: &load::Package = nil
    if p.package_public.test_go_files.length() + p.package_public.x_test_go_files.length() == 0 {
        let build = b.compile_action(work::MODE_BUILD, work::MODE_BUILD, p)
        let mutable run = &work::Action {
            mode: "test run",
            actor: &RunTestActor {},
            deps: [build],
            objdir: b.new_objdir(),
            package: p,
            ignore_fail: true,
        }
        if write_cover_meta_act != nil and build.actor != nil {
            run.deps = run.deps.appending(write_cover_meta_act)
            write_cover_meta_act.deps = write_cover_meta_act.deps.appending(build)
        }
        add_test_vet(ld, b, p, run, nil)
        let print = &work::Action {
            mode: "test print",
            actor: builder_print_test as work::ActorFunc,
            deps: [run],
            package: p,
            ignore_fail: true,
        }
        return (build, run, print, nil, nil)
    }
    let mutable cover: &load::TestCover = nil
    if cfg::build_cover {
        cover = &load::TestCover {
            mode: cfg::build_cover_mode,
            local: cfg::build_cover_pkg == nil,
            pkgs: test_cover_pkgs,
            paths: cfg::build_cover_pkg,
        }
    }
    let mutable pmain: &load::Package = nil
    let mutable ptest: &load::Package = nil
    let mutable pxtest: &load::Package = nil
    (pmain, ptest, pxtest, perr) = load::test_packages_for(ld, ctx, pkg_opts, p, cover)
    if perr != nil {
        return (nil, nil, nil, perr, perr.package_public.error)
    }
    if imported and ptest != p {
        let mutable build_test = b.compile_action(work::MODE_BUILD, work::MODE_BUILD, ptest)
        let build_p = b.compile_action(work::MODE_BUILD, work::MODE_BUILD, p)
        build_test.deps = build_test.deps.appending(build_p)
    }
    let test_binary = test_binary_name(p)
    let test_dir = b.compile_action(work::MODE_BUILD, work::MODE_BUILD, pmain).objdir
    {
        let err = b.background_shell().mkdir(test_dir)
        if err != nil {
            return (nil, nil, nil, nil, err)
        }
    }
    pmain.package_public.dir = test_dir
    pmain.internal.omit_debug = not test_c and not test_need_binary()
    if pmain.package_public.import_path == "runtime.test" {
        pmain.internal.omit_debug = false
    }
    if not cfg::build_n {
        {
            let err = os::write_file(test_dir + "_testmain.go", *pmain.internal.testmain_go, 0o666)
            if err != nil {
                return (nil, nil, nil, nil, err)
            }
        }
    }
    let mutable a = b.link_action(ld, work::MODE_BUILD, work::MODE_BUILD, pmain)
    a.target = test_dir + test_binary + cfg::exe_suffix
    if cfg::goos == "windows" {
        for bad in windows_bad_words {
            if strings::contains(test_binary, bad) {
                a.target = test_dir + "test.test" + cfg::exe_suffix
                break
            }
        }
    }
    build_action = a
    let mutable install_action: &work::Action = nil
    let mutable clean_action: &work::Action = nil
    if test_c or test_need_binary() {
        let mutable target = filepath::join(base::cwd(), test_binary + cfg::exe_suffix)
        let mutable is_null = false
        if test_o != "" {
            target = test_o
            if test_o_dir {
                if filepath::is_abs(target) {
                    target = filepath::join(target, test_binary + cfg::exe_suffix)
                } else {
                    target = filepath::join(base::cwd(), target, test_binary + cfg::exe_suffix)
                }
            } else {
                if base::is_null(target) {
                    is_null = true
                } else if not filepath::is_abs(target) {
                    target = filepath::join(base::cwd(), target)
                }
            }
        }
        if is_null {
            run_action = build_action
        } else {
            pmain.package_public.target = target
            install_action = &work::Action {
                mode: "test build",
                actor: work::build_install_func as work::ActorFunc,
                deps: [build_action],
                package: pmain,
                target: target,
            }
            run_action = install_action
        }
    }
    let mutable vet_run_action: &work::Action = nil
    if test_c {
        print_action = &work::Action { mode: "test print (nop)", package: p, deps: [run_action] }
        vet_run_action = print_action
    } else {
        let rta = &RunTestActor { write_cover_meta_act: write_cover_meta_act }
        run_action = &work::Action {
            mode: "test run",
            actor: rta,
            deps: [build_action],
            package: p,
            ignore_fail: true,
            try_cache: rta.c.try_cache,
        }
        if write_cover_meta_act != nil {
            run_action.deps = run_action.deps.appending(write_cover_meta_act)
            if not p.is_test_only() {
                let compile_action = b.compile_action(work::MODE_BUILD, work::MODE_BUILD, p)
                write_cover_meta_act.deps = write_cover_meta_act.deps.appending(compile_action)
            }
        }
        run_action.objdir = test_dir
        vet_run_action = run_action
        clean_action = &work::Action {
            mode: "test clean",
            actor: builder_clean_test as work::ActorFunc,
            deps: [run_action],
            package: p,
            ignore_fail: true,
            objdir: test_dir,
        }
        print_action = &work::Action {
            mode: "test print",
            actor: builder_print_test as work::ActorFunc,
            deps: [clean_action],
            package: p,
            ignore_fail: true,
        }
    }
    if ptest.package_public.go_files.length() + ptest.package_public.cgo_files.length() > 0 {
        add_test_vet(ld, b, ptest, vet_run_action, install_action)
    }
    if pxtest != nil {
        add_test_vet(ld, b, pxtest, vet_run_action, install_action)
    }
    if install_action != nil {
        if run_action != install_action {
            install_action.deps = install_action.deps.appending(run_action)
        }
        if clean_action != nil {
            clean_action.deps = clean_action.deps.appending(install_action)
        }
    }
    return (build_action, run_action, print_action, nil, nil)
}

function add_test_vet(ld: &modload::Loader, mutable b: &work::Builder, p: &load::Package, mutable run_action: &work::Action, mutable install_action: &work::Action) {
    if test_vet.off {
        return
    }
    let vet = b.vet_action(ld, work::MODE_BUILD, work::MODE_BUILD, false, p)
    run_action.deps = run_action.deps.appending(vet)
    if install_action != nil {
        install_action.deps = install_action.deps.appending(vet)
    }
}

let no_tests_to_run = "\ntesting: warning: no tests to run\n" as [byte]

let no_fuzz_tests_to_fuzz = "\ntesting: warning: no fuzz tests to fuzz\n" as [byte]

let too_many_fuzz_tests_to_fuzz = "\ntesting: warning: -fuzz matches more than one fuzz test, won't fuzz\n" as [byte]

// RunTestActor is the actor for running a test.
struct RunTestActor {
    c: RunCache,
    write_cover_meta_act: &work::Action,
    prev: Channel<struct {}>,
    next: Channel<struct {}>,
}

// RunCache is the cache for running a single test.
struct RunCache {
    disable_cache: boolean,
    buf: &bytes::Buffer,
    id1: cache::ActionID,
    id2: cache::ActionID,
    cov_meta: cache::ActionID,
}

function cover_prof_temp_file(a: &work::Action) -> string {
    if a.objdir == "" {
        panic("internal error: objdir not set in coverProfTempFile")
    }
    return a.objdir + "_cover_.out"
}

// stdout_mu and lockedStdout provide a locked standard output
// that guarantees never to interlace writes from multiple
// tasks, so that we can have multiple JSON streams writing
// to a lockedStdout simultaneously and know that events will
// still be intelligible.
let mutable stdout_mu = sync::Mutex {}

struct LockedStdout {}

export function (LockedStdout).write(b: [byte]) -> (integer, Error) {
    stdout_mu.lock()
    defer stdout_mu.unlock()
    return os::stdout.write(b)
}

export function (mutable r: &RunTestActor).act(mutable b: &work::Builder, mutable ctx: context::Context, mutable a: &work::Action) -> Error {
    let mutable sh = b.shell(a)
    let barrier_action = a.deps[0]
    let mutable build_action = barrier_action.deps[0]
    wait race {
        r.prev.receive() => {
            if test_should_fail_fast.load() {
                r.next.close()
                return nil
            }
        }
        base::interrupted.receive() => {
            base::set_exit_status(1)
            return nil
        }
    }
    let stream_output = pkg_args.length() == 0 or test_bench != "" or test_fuzz != ""
    let stream_and_cache_output = (test_show_pass() and (pkgs.length() == 1 or cfg::build_p == 1)) or test_json
    let mutable stdout: io::Writer = os::stdout
    let mutable err: Error = nil
    let mutable json: &test2json::Converter = nil
    if test_json {
        json = test2json::new_converter(LockedStdout {}, a.package.package_public.import_path, test2json::TIMESTAMP)
        defer function() {
            json.exited(err)
            json.close()
        }()
        stdout = json
    }
    let mutable buf = bytes::Buffer {}
    if stream_output {
    } else if stream_and_cache_output {
        stdout = io::multi_writer(stdout, &buf)
    } else {
        stdout = &buf
    }
    r.next.close()
    if a.failed != nil {
        if json != nil and a.failed.package != nil {
            if gotestjsonbuildtext.value() == "1" {
                gotestjsonbuildtext.inc_non_default()
            } else {
                json.set_failed_build(a.failed.package.desc())
            }
        }
        a.failed = nil
        fmt::fprintf(stdout, "FAIL\t%s [build failed]\n", a.package.package_public.import_path)
        err = errors::new("build failed")
        base::set_exit_status(1)
        if stdout == &buf {
            a.test_output = &buf
        }
        return nil
    }
    {
        let p = a.package
        if p.package_public.test_go_files.length() + p.package_public.x_test_go_files.length() == 0 {
            let mutable report_no_test_files = true
            if cfg::build_cover and p.internal.cover.gen_meta {
                {
                    let err = sh.mkdir(a.objdir)
                    if err != nil {
                        return err
                    }
                }
                let (mf, err) = work::build_action_cover_meta_file(a)
                if err != nil {
                    return err
                } else if mf != "" {
                    report_no_test_files = false
                    {
                        let err = work::write_coverage_percent(b, a, mf, stdout)
                        if err != nil {
                            return err
                        }
                    }
                    if cover_merge.f != nil {
                        let cp = cover_prof_temp_file(a)
                        {
                            let err = work::write_coverage_profile(b, a, mf, cp, stdout)
                            if err != nil {
                                return err
                            }
                        }
                        merge_cover_profile(cp)
                    }
                }
            }
            if report_no_test_files {
                fmt::fprintf(stdout, "?   \t%s\t[no test files]\n", p.package_public.import_path)
            }
            if stdout == &buf {
                a.test_output = &buf
            }
            return nil
        }
    }
    if r.c.buf == nil {
        r.c.try_cache_with_id(b, a, build_action.build_content_id())
    }
    if r.c.buf != nil {
        if stdout != &buf {
            stdout.write(r.c.buf.bytes())
            r.c.buf.reset()
        }
        a.test_output = r.c.buf
        return nil
    }
    let exec_cmd = work::find_exec_cmd()
    let mutable testlog_arg = []
    if not r.c.disable_cache and exec_cmd.length() == 0 {
        testlog_arg = ["-test.testlogfile=" + a.objdir + "testlog.txt"]
    }
    let panic_arg = "-test.paniconexit0"
    let mutable fuzz_arg = []
    if test_fuzz != "" {
        let fuzz_cache_dir = filepath::join(cache::default().fuzz_dir(), a.package.package_public.import_path)
        fuzz_arg = ["-test.fuzzcachedir=" + fuzz_cache_dir]
    }
    let mutable coverdir_arg = []
    let mutable add_to_env = ""
    if cfg::build_cover {
        let gcd = filepath::join(a.objdir, "gocoverdir")
        {
            let err = sh.mkdir(gcd)
            if err != nil {
                base::fatalf("failed to create temporary dir: %v", err)
            }
        }
        coverdir_arg = coverdir_arg.appending("-test.gocoverdir=" + gcd)
        if r.write_cover_meta_act != nil {
            let src = r.write_cover_meta_act.objdir + coverage::META_FILES_FILE_NAME
            let dst = filepath::join(gcd, coverage::META_FILES_FILE_NAME)
            {
                let err = sh.copy_file(dst, src, 0o666, false)
                if err != nil {
                    return err
                }
            }
        }
        add_to_env = "GOCOVERDIR=" + gcd
    }
    let mutable args = str::string_list(exec_cmd, build_action.built_target(), testlog_arg, panic_arg, fuzz_arg, coverdir_arg, test_args)
    if test_cover_profile != "" {
        for (i, arg) in args {
            if strings::has_prefix(arg, "-test.coverprofile=") {
                args[i] = "-test.coverprofile=" + cover_prof_temp_file(a)
            }
        }
    }
    if cfg::build_n or cfg::build_x {
        sh.show_cmd("", "%s", strings::join(args, " "))
        if cfg::build_n {
            return nil
        }
    }
    let mutable cancel: context::CancelFunc = nil
    (ctx, cancel) = context::with_timeout(ctx, test_kill_timeout)
    defer cancel()
    let mutable cmd: &exec::Cmd = nil
    let mutable t0 = time::Time {}
    let mutable cancel_killed = false
    let mutable cancel_signaled = false
    loop {
        cmd = exec::command_context(ctx, args[0], args[1..]...)
        cmd.dir = a.package.package_public.dir
        let mutable env = slices::clip(cfg::orig_env)
        env = base::append_path(env)
        env = base::append_pwd(env, cmd.dir)
        cmd.env = env
        if add_to_env != "" {
            cmd.env = cmd.env.appending(add_to_env)
        }
        cmd.stdout = stdout
        cmd.stderr = stdout
        cmd.cancel = function() -> Error {
            if base::signal_trace == nil {
                let err = cmd.process.kill()
                if err == nil {
                    cancel_killed = true
                }
                return err
            }
            let err = cmd.process.signal(base::signal_trace)
            if err == nil {
                cancel_signaled = true
            }
            return err
        }
        cmd.wait_delay = test_wait_delay
        base::start_sig_handlers()
        t0 = time::now()
        err = cmd.run()
        if not base::is_etxtbsy(err) {
            break
        }
    }
    let out = buf.bytes()
    a.test_output = &buf
    let t = fmt::sprintf("%.3fs", time::since(t0).seconds())
    merge_cover_profile(cover_prof_temp_file(a))
    if err == nil {
        let mutable norun = ""
        if not test_show_pass() and not test_json {
            buf.reset()
        }
        if bytes::has_prefix(out, no_tests_to_run[1..]) or bytes::contains(out, no_tests_to_run) {
            norun = " [no tests to run]"
        }
        if bytes::has_prefix(out, no_fuzz_tests_to_fuzz[1..]) or bytes::contains(out, no_fuzz_tests_to_fuzz) {
            norun = " [no fuzz tests to fuzz]"
        }
        if bytes::has_prefix(out, too_many_fuzz_tests_to_fuzz[1..]) or bytes::contains(out, too_many_fuzz_tests_to_fuzz) {
            norun = "[-fuzz matches more than one fuzz test, won't fuzz]"
        }
        if out.length() > 0 and not bytes::has_suffix(out, "\n" as [byte]) {
            cmd.stdout.write("\n" as [byte])
        }
        fmt::fprintf(cmd.stdout, "ok  \t%s\t%s%s%s\n", a.package.package_public.import_path, t, coverage_percentage(out), norun)
        r.c.save_output(a)
    } else {
        if test_fail_fast {
            test_should_fail_fast.store(true)
        }
        base::set_exit_status(1)
        if cancel_signaled {
            fmt::fprintf(cmd.stdout, "*** Test killed with %v: ran too long (%v).\n", base::signal_trace, test_kill_timeout)
        } else if cancel_killed {
            fmt::fprintf(cmd.stdout, "*** Test killed: ran too long (%v).\n", test_kill_timeout)
        } else if errors::is(err, exec::err_wait_delay) {
            fmt::fprintf(cmd.stdout, "*** Test I/O incomplete %v after exiting.\n", cmd.wait_delay)
        }
        {
            let (mutable ee, ok) = errors::as_type<&exec::ExitError>(err)
            if not ok or not ee.process_state.exited() or out.length() == 0 {
                fmt::fprintf(cmd.stdout, "%s\n", err)
            } else if not bytes::has_suffix(out, "\n" as [byte]) {
                cmd.stdout.write("\n" as [byte])
            }
        }
        let mutable prefix = ""
        if test_json or test_v.json {
            prefix = "\x16"
        }
        fmt::fprintf(cmd.stdout, "%sFAIL\t%s\t%s\n", prefix, a.package.package_public.import_path, t)
    }
    if cmd.stdout != &buf {
        buf.reset()
    }
    return nil
}

// RunCache.try_cache is called just before the link attempt,
// to see if the test result is cached and therefore the link is unneeded.
// It reports whether the result can be satisfied from cache.
function (mutable c: &RunCache).try_cache(b: &work::Builder, a: &work::Action, mutable link_action: &work::Action) -> boolean {
    return c.try_cache_with_id(b, a, link_action.build_action_id())
}

function (mutable c: &RunCache).try_cache_with_id(b: &work::Builder, a: &work::Action, id: string) -> boolean {
    if pkg_args.length() == 0 {
        if cache::debug_test {
            fmt::fprintf(os::stderr, "testcache: caching disabled in local directory mode\n")
        }
        c.disable_cache = true
        return false
    }
    if a.package.package_public.root == "" {
        if cache::debug_test {
            fmt::fprintf(os::stderr, "testcache: caching disabled for package outside of module root, GOPATH, or GOROOT: %s\n", a.package.package_public.import_path)
        }
        c.disable_cache = true
        return false
    }
    if test_cover_pkgs.length() != 0 {
        let mutable search_deps = a.deps
        for dep in a.deps {
            if dep.mode == "test barrier" {
                search_deps = dep.deps
                break
            }
        }
        for dep in search_deps {
            if dep.mode == "write coverage meta-data file" {
                let mutable h = cache::new_hash("covermeta")
                for meta_dep in dep.deps {
                    {
                        let aid = meta_dep.build_action_id()
                        if aid != "" {
                            fmt::fprintf(h, "dep %s\n", aid)
                        }
                    }
                }
                c.cov_meta = h.sum()
                break
            }
        }
    }
    let mutable cache_args: [string] = nil
    for arg in test_args {
        let i = strings::index(arg, "=")
        if i < 0 or not strings::has_prefix(arg, "-test.") {
            if cache::debug_test {
                fmt::fprintf(os::stderr, "testcache: caching disabled for test argument: %s\n", arg)
            }
            c.disable_cache = true
            return false
        }
        when arg[..<i] is {
            "-test.benchtime" | "-test.cpu" | "-test.list" | "-test.parallel" | "-test.run" | "-test.short" | "-test.skip" | "-test.timeout" | "-test.failfast" | "-test.v" | "-test.fullpath" => {
                cache_args = cache_args.appending(arg)
            }
            "-test.coverprofile" | "-test.outputdir" => {
            }
            _ => {
                if cache::debug_test {
                    fmt::fprintf(os::stderr, "testcache: caching disabled for test argument: %s\n", arg)
                }
                c.disable_cache = true
                return false
            }
        }
    }
    let mutable h = cache::new_hash("testResult")
    fmt::fprintf(h, "test binary %s args %q execcmd %q", id, cache_args, work::exec_cmd)
    let test_id = h.sum()
    if c.id1 == cache::ActionID::zero() {
        c.id1 = test_id
    } else {
        c.id2 = test_id
    }
    if cache::debug_test {
        fmt::fprintf(os::stderr, "testcache: %s: test ID %x => %x\n", a.package.package_public.import_path, id, test_id)
    }
    let (mutable data, mutable entry, mutable err) = cache::get_bytes(cache::default(), test_id)
    if not bytes::has_prefix(data, testlog_magic) or data[data.length() - 1] != '\n' {
        if cache::debug_test {
            if err != nil {
                fmt::fprintf(os::stderr, "testcache: %s: input list not found: %v\n", a.package.package_public.import_path, err)
            } else {
                fmt::fprintf(os::stderr, "testcache: %s: input list malformed\n", a.package.package_public.import_path)
            }
        }
        return false
    }
    let mutable test_inputs_id: cache::ActionID = cache::ActionID::zero()
    (test_inputs_id, err) = compute_test_inputs_id(a, data)
    if err != nil {
        return false
    }
    if cache::debug_test {
        fmt::fprintf(os::stderr, "testcache: %s: test ID %x => input ID %x => %x\n", a.package.package_public.import_path, test_id, test_inputs_id, test_and_input_key(test_id, test_inputs_id))
    }
    (data, entry, err) = cache::get_bytes(cache::default(), test_and_input_key(test_id, test_inputs_id))
    if test_cover_profile != "" {
        let (cp_data, _, err) = cache::get_file(cache::default(), cover_profile_and_input_key(test_id, test_inputs_id, c.cov_meta))
        if err != nil {
            if cache::debug_test {
                fmt::fprintf(os::stderr, "testcache: %s: cached cover profile missing: %v\n", a.package.package_public.import_path, err)
            }
            return false
        }
        merge_cover_profile(cp_data)
    } else if c.cov_meta != cache::ActionID::zero() {
        let (_, _, err) = cache::get_file(cache::default(), cover_profile_and_input_key(test_id, test_inputs_id, c.cov_meta))
        if err != nil {
            if cache::debug_test {
                fmt::fprintf(os::stderr, "testcache: %s: coverage metadata changed, re-running test: %v\n", a.package.package_public.import_path, err)
            }
            return false
        }
    }
    if data.length() == 0 or data[data.length() - 1] != '\n' {
        if cache::debug_test {
            if err != nil {
                fmt::fprintf(os::stderr, "testcache: %s: test output not found: %v\n", a.package.package_public.import_path, err)
            } else {
                fmt::fprintf(os::stderr, "testcache: %s: test output malformed\n", a.package.package_public.import_path)
            }
        }
        return false
    }
    if entry.time.before(test_cache_expire) {
        if cache::debug_test {
            fmt::fprintf(os::stderr, "testcache: %s: test output expired due to go clean -testcache\n", a.package.package_public.import_path)
        }
        return false
    }
    let i = bytes::last_index_byte(data[..<data.length() - 1], '\n') + 1
    if not bytes::has_prefix(data[i..], "ok  \t" as [byte]) {
        if cache::debug_test {
            fmt::fprintf(os::stderr, "testcache: %s: test output malformed\n", a.package.package_public.import_path)
        }
        return false
    }
    let mutable j = bytes::index_byte(data[i + "ok  \t".length()..], '\t')
    if j < 0 {
        if cache::debug_test {
            fmt::fprintf(os::stderr, "testcache: %s: test output malformed\n", a.package.package_public.import_path)
        }
        return false
    }
    j += i + "ok  \t".length() + 1
    c.buf = &bytes::Buffer {}
    c.buf.write(data[..<j])
    c.buf.write_string("(cached)")
    while j < data.length() and (('0' <= data[j] and data[j] <= '9') or data[j] == '.' or data[j] == 's') {
        j += 1
    }
    c.buf.write(data[j..])
    return true
}

let err_bad_test_inputs = errors::new("error parsing test inputs")

let testlog_magic = "# test log\n" as [byte]

// compute_test_inputs_id computes the "test inputs ID"
// (see comment in tryCacheWithID above) for the
// test log.
function compute_test_inputs_id(a: &work::Action, mutable testlog: [byte]) -> (cache::ActionID, Error) {
    testlog = bytes::trim_prefix(testlog, testlog_magic)
    let mutable h = cache::new_hash("testInputs")
    fmt::fprintf(h, "env GODEBUG %x\n", hash_getenv("GODEBUG"))
    let mutable pwd = a.package.package_public.dir
    for line in bytes::split(testlog, "\n" as [byte]) {
        if line.length() == 0 {
            continue
        }
        let s = line as string
        let (op, mutable name, found) = strings::cut(s, " ")
        if not found {
            if cache::debug_test {
                fmt::fprintf(os::stderr, "testcache: %s: input list malformed (%q)\n", a.package.package_public.import_path, line)
            }
            return (cache::ActionID::zero(), err_bad_test_inputs)
        }
        when op is {
            "getenv" => {
                fmt::fprintf(h, "env %s %x\n", name, hash_getenv(name))
            }
            "chdir" => {
                pwd = name
                fmt::fprintf(h, "chdir %s %x\n", name, hash_stat(name))
            }
            "stat" => {
                if not filepath::is_abs(name) {
                    name = filepath::join(pwd, name)
                }
                if a.package.package_public.root == "" or search::in_dir(name, a.package.package_public.root) == "" {
                    break
                }
                fmt::fprintf(h, "stat %s %x\n", name, hash_stat(name))
            }
            "open" => {
                if not filepath::is_abs(name) {
                    name = filepath::join(pwd, name)
                }
                if a.package.package_public.root == "" or search::in_dir(name, a.package.package_public.root) == "" {
                    break
                }
                let (fh, err) = hash_open(name)
                if err != nil {
                    if cache::debug_test {
                        fmt::fprintf(os::stderr, "testcache: %s: input file %s: %s\n", a.package.package_public.import_path, name, err)
                    }
                    return (cache::ActionID::zero(), err)
                }
                fmt::fprintf(h, "open %s %x\n", name, fh)
            }
            _ => {
                if cache::debug_test {
                    fmt::fprintf(os::stderr, "testcache: %s: input list malformed (%q)\n", a.package.package_public.import_path, line)
                }
                return (cache::ActionID::zero(), err_bad_test_inputs)
            }
        }
    }
    let sum = h.sum()
    return (sum, nil)
}

function hash_getenv(name: string) -> cache::ActionID {
    let mutable h = cache::new_hash("getenv")
    let (v, ok) = os::lookup_env(name)
    if not ok {
        h.write([0])
    } else {
        h.write([1])
        h.write(v as [byte])
    }
    return h.sum()
}

const MOD_TIME_CUTOFF = 2 * time::SECOND

let err_file_too_new = errors::new("file used as input is too new")

function hash_open(name: string) -> (cache::ActionID, Error) {
    let mutable h = cache::new_hash("open")
    let (info, err) = os::stat(name)
    if err != nil {
        fmt::fprintf(h, "err %v\n", err)
        return (h.sum(), nil)
    }
    hash_write_stat(h, info)
    if info.is_dir() {
        let (files, err) = os::read_dir(name)
        if err != nil {
            fmt::fprintf(h, "err %v\n", err)
        }
        for f in files {
            fmt::fprintf(h, "file %s ", f.name())
            let (finfo, err) = f.info()
            if err != nil {
                fmt::fprintf(h, "err %v\n", err)
            } else {
                hash_write_stat(h, finfo)
            }
        }
    } else if info.mode().is_regular() {
        if time::since(info.mod_time()) < MOD_TIME_CUTOFF {
            return (cache::ActionID::zero(), err_file_too_new)
        }
    }
    return (h.sum(), nil)
}

function hash_stat(name: string) -> cache::ActionID {
    let mutable h = cache::new_hash("stat")
    {
        let (info, err) = os::stat(name)
        if err != nil {
            fmt::fprintf(h, "err %v\n", err)
        } else {
            hash_write_stat(h, info)
        }
    }
    {
        let (info, err) = os::lstat(name)
        if err != nil {
            fmt::fprintf(h, "err %v\n", err)
        } else {
            hash_write_stat(h, info)
        }
    }
    return h.sum()
}

function hash_write_stat(h: io::Writer, info: fs::FileInfo) {
    fmt::fprintf(h, "stat %d %x %v %v\n", info.size(), info.mode() as uint64, info.mod_time(), info.is_dir())
}

// test_and_input_key returns the actual cache key for the pair (testID, testInputsID).
function test_and_input_key(test_id: cache::ActionID, test_inputs_id: cache::ActionID) -> cache::ActionID {
    return cache::subkey(test_id, fmt::sprintf("inputs:%x", test_inputs_id))
}

// cover_profile_and_input_key returns the "coverprofile" cache key.
// If covMetaID is non-zero, it is included in the hash to ensure coverage profiles are invalidated
// when the coverage metadata changes (e.g., when source files in covered packages are modified).
function cover_profile_and_input_key(test_id: cache::ActionID, test_inputs_id: cache::ActionID, cov_meta_id: cache::ActionID) -> cache::ActionID {
    let mutable key = test_and_input_key(test_id, test_inputs_id)
    if cov_meta_id != cache::ActionID::zero() {
        key = cache::subkey(key, fmt::sprintf("coverdeps:%x", cov_meta_id))
    }
    return cache::subkey(key, "coverprofile")
}

function (c: &RunCache).save_output(mutable a: &work::Action) {
    if c.id1 == cache::ActionID::zero() and c.id2 == cache::ActionID::zero() {
        return
    }
    let (testlog, mutable err) = os::read_file(a.objdir + "testlog.txt")
    if err != nil or not bytes::has_prefix(testlog, testlog_magic) or testlog[testlog.length() - 1] != '\n' {
        if cache::debug_test {
            if err != nil {
                fmt::fprintf(os::stderr, "testcache: %s: reading testlog: %v\n", a.package.package_public.import_path, err)
            } else {
                fmt::fprintf(os::stderr, "testcache: %s: reading testlog: malformed\n", a.package.package_public.import_path)
            }
        }
        return
    }
    let mutable test_inputs_id: cache::ActionID = cache::ActionID::zero()
    (test_inputs_id, err) = compute_test_inputs_id(a, testlog)
    if err != nil {
        return
    }
    let mutable cover_profile: [byte] = nil
    if test_cover_profile != "" {
        (cover_profile, err) = os::read_file(cover_prof_temp_file(a))
        if err != nil {
            if cache::debug_test {
                fmt::fprintf(os::stderr, "testcache: %s: reading cover profile: %v\n", a.package.package_public.import_path, err)
            }
            return
        }
    }
    if c.id1 != cache::ActionID::zero() {
        if cache::debug_test {
            fmt::fprintf(os::stderr, "testcache: %s: save test ID %x => input ID %x => %x\n", a.package.package_public.import_path, c.id1, test_inputs_id, test_and_input_key(c.id1, test_inputs_id))
        }
        cache::put_no_verify(cache::default(), c.id1, bytes::new_reader(testlog))
        cache::put_no_verify(cache::default(), test_and_input_key(c.id1, test_inputs_id), bytes::new_reader(a.test_output.bytes()))
        if cover_profile != nil {
            cache::put_no_verify(cache::default(), cover_profile_and_input_key(c.id1, test_inputs_id, c.cov_meta), bytes::new_reader(cover_profile))
        } else if c.cov_meta != cache::ActionID::zero() {
            cache::put_no_verify(cache::default(), cover_profile_and_input_key(c.id1, test_inputs_id, c.cov_meta), bytes::new_reader(nil))
        }
    }
    if c.id2 != cache::ActionID::zero() {
        if cache::debug_test {
            fmt::fprintf(os::stderr, "testcache: %s: save test ID %x => input ID %x => %x\n", a.package.package_public.import_path, c.id2, test_inputs_id, test_and_input_key(c.id2, test_inputs_id))
        }
        cache::put_no_verify(cache::default(), c.id2, bytes::new_reader(testlog))
        cache::put_no_verify(cache::default(), test_and_input_key(c.id2, test_inputs_id), bytes::new_reader(a.test_output.bytes()))
        if cover_profile != nil {
            cache::put_no_verify(cache::default(), cover_profile_and_input_key(c.id2, test_inputs_id, c.cov_meta), bytes::new_reader(cover_profile))
        } else if c.cov_meta != cache::ActionID::zero() {
            cache::put_no_verify(cache::default(), cover_profile_and_input_key(c.id2, test_inputs_id, c.cov_meta), bytes::new_reader(nil))
        }
    }
}

// coverage_percentage returns the coverage results (if enabled) for the
// test. It uncovers the data by scanning the output from the test run.
function coverage_percentage(out: [byte]) -> string {
    if not cfg::build_cover {
        return ""
    }
    let mutable re = regexp::must_compile("coverage: (.*)\\n")
    let matches = re.find_submatch(out)
    if matches == nil {
        return ""
    }
    return fmt::sprintf("\tcoverage: %s", matches[1])
}

// builder_clean_test is the action for cleaning up after a test.
function builder_clean_test(mutable b: &work::Builder, ctx: context::Context, a: &work::Action) -> Error {
    if cfg::build_work {
        return nil
    }
    b.shell(a).remove_all(a.objdir)
    return nil
}

// builder_print_test is the action for printing a test result.
function builder_print_test(b: &work::Builder, ctx: context::Context, a: &work::Action) -> Error {
    let mutable run = a.deps[0]
    if run.mode == "test clean" {
        run = run.deps[0]
    }
    if run.mode != "test run" {
        base::fatalf("internal error: cannot find test run to print")
    }
    if run.test_output != nil {
        os::stdout.write(run.test_output.bytes())
        run.test_output = nil
    }
    return nil
}

// print_exit_status is the action for printing the final exit status.
// If we are running multiple test targets, print a final "FAIL"
// in case a failure in an early package has already scrolled
// off of the user's terminal.
// (See https://golang.org/issue/30507#issuecomment-470593235.)
// In JSON mode, we need to maintain valid JSON output and
// we assume that the test output is being parsed by a tool
// anyway, so the failure will not be missed and would be
// awkward to try to wedge into the JSON stream.
// In fuzz mode, we only allow a single package for now
// (see CL 350156 and https://golang.org/issue/46312),
// so there is no possibility of scrolling off and no need
// to print the final status.
function print_exit_status(b: &work::Builder, ctx: context::Context, a: &work::Action) -> Error {
    if not test_json and test_fuzz == "" and pkg_args.length() != 0 {
        if base::get_exit_status() != 0 {
            fmt::println("FAIL")
            return nil
        }
    }
    return nil
}

// test_binary_name can be used to create name for test binary executable.
// Use last element of import path, not package name.
// They differ when package name is "main".
// But if the import path is "command-line-arguments",
// like it is during 'go run', use the package name.
function test_binary_name(mutable p: &load::Package) -> string {
    let mutable elem: string = ""
    if p.package_public.import_path == "command-line-arguments" {
        elem = p.package_public.name
    } else {
        elem = p.default_exec_name()
    }
    return elem + ".test"
}
