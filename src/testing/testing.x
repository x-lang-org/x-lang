// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package testing provides support for automated testing of Go packages.
// It is intended to be used in concert with the "go test" command, which automates
// execution of any function of the form
//
//	func TestXxx(*testing.T)
//
// where Xxx does not start with a lowercase letter. The function name
// serves to identify the test routine.
//
// Within these functions, use [T.Error], [T.Fail] or related methods to signal failure.
//
// To write a new test suite, create a file that
// contains the TestXxx functions as described here,
// and give that file a name ending in "_test.go".
// The file will be excluded from regular
// package builds but will be included when the "go test" command is run.
//
// The test file can be in the same package as the one being tested,
// or in a corresponding package with the suffix "_test".
//
// If the test file is in the same package, it may refer to unexported
// identifiers within the package, as in this example:
//
//	package abs
//
//	import "testing"
//
//	func TestAbs(t *testing.T) {
//	    got := abs(-1)
//	    if got != 1 {
//	        t.Errorf("abs(-1) = %d; want 1", got)
//	    }
//	}
//
// If the file is in a separate "_test" package, the package being tested
// must be imported explicitly and only its exported identifiers may be used.
// This is known as "black box" testing.
//
//	package abs_test
//
//	import (
//		"testing"
//
//		"path_to_pkg/abs"
//	)
//
//	func TestAbs(t *testing.T) {
//	    got := abs.Abs(-1)
//	    if got != 1 {
//	        t.Errorf("Abs(-1) = %d; want 1", got)
//	    }
//	}
//
// For more detail, run [go help test] and [go help testflag].
//
// # Benchmarks
//
// Functions of the form
//
//	func BenchmarkXxx(*testing.B)
//
// are considered benchmarks, and are executed by the "go test" command when
// its -bench flag is provided. Benchmarks are run sequentially.
//
// For a description of the testing flags, see [go help testflag].
//
// A sample benchmark function looks like this:
//
//	func BenchmarkRandInt(b *testing.B) {
//	    for b.Loop() {
//	        rand.Int()
//	    }
//	}
//
// The output
//
//	BenchmarkRandInt-8   	68453040	        17.8 ns/op
//
// means that the body of the loop ran 68453040 times at a speed of 17.8 ns per loop.
//
// Only the body of the loop is timed, so benchmarks may do expensive
// setup before calling b.Loop, which will not be counted toward the
// benchmark measurement:
//
//	func BenchmarkBigLen(b *testing.B) {
//	    big := NewBig()
//	    for b.Loop() {
//	        big.Len()
//	    }
//	}
//
// If a benchmark needs to test performance in a parallel setting, it may use
// the RunParallel helper function; such benchmarks are intended to be used with
// the go test -cpu flag:
//
//	func BenchmarkTemplateParallel(b *testing.B) {
//	    templ := template.Must(template.New("test").Parse("Hello, {{.}}!"))
//	    b.RunParallel(func(pb *testing.PB) {
//	        var buf bytes.Buffer
//	        for pb.Next() {
//	            buf.Reset()
//	            templ.Execute(&buf, "World")
//	        }
//	    })
//	}
//
// A detailed specification of the benchmark results format is given
// in https://go.dev/design/14313-benchmark-format.
//
// There are standard tools for working with benchmark results at
// [golang.org/x/perf/cmd].
// In particular, [golang.org/x/perf/cmd/benchstat] performs
// statistically robust A/B comparisons.
//
// # b.N-style benchmarks
//
// Prior to the introduction of [B.Loop], benchmarks were written in a
// different style using B.N. For example:
//
//	func BenchmarkRandInt(b *testing.B) {
//	    for range b.N {
//	        rand.Int()
//	    }
//	}
//
// In this style of benchmark, the benchmark function must run
// the target code b.N times. The benchmark function is called
// multiple times with b.N adjusted until the benchmark function
// lasts long enough to be timed reliably. This also means any setup
// done before the loop may be run several times.
//
// If a benchmark needs some expensive setup before running, the timer
// should be explicitly reset:
//
//	func BenchmarkBigLen(b *testing.B) {
//	    big := NewBig()
//	    b.ResetTimer()
//	    for range b.N {
//	        big.Len()
//	    }
//	}
//
// New benchmarks should prefer using [B.Loop], which is more robust
// and more efficient.
//
// # Examples
//
// The package also runs and verifies example code. Example functions may
// include a concluding line comment that begins with "Output:" and is compared with
// the standard output of the function when the tests are run. (The comparison
// ignores leading and trailing space.) These are examples of an example:
//
//	func ExampleHello() {
//	    fmt.Println("hello")
//	    // Output: hello
//	}
//
//	func ExampleSalutations() {
//	    fmt.Println("hello, and")
//	    fmt.Println("goodbye")
//	    // Output:
//	    // hello, and
//	    // goodbye
//	}
//
// The comment prefix "Unordered output:" is like "Output:", but matches any
// line order:
//
//	func ExamplePerm() {
//	    for _, value := range Perm(5) {
//	        fmt.Println(value)
//	    }
//	    // Unordered output: 4
//	    // 2
//	    // 1
//	    // 3
//	    // 0
//	}
//
// Example functions without output comments are compiled but not executed.
//
// The naming convention to declare examples for the package, a function F, a type T and
// method M on type T are:
//
//	func Example() { ... }
//	func ExampleF() { ... }
//	func ExampleT() { ... }
//	func ExampleT_M() { ... }
//
// Multiple example functions for a package/type/function/method may be provided by
// appending a distinct suffix to the name. The suffix must start with a
// lower-case letter.
//
//	func Example_suffix() { ... }
//	func ExampleF_suffix() { ... }
//	func ExampleT_suffix() { ... }
//	func ExampleT_M_suffix() { ... }
//
// The entire test file is presented as the example when it contains a single
// example function, at least one other function, type, variable, or constant
// declaration, and no test or benchmark functions.
//
// # Fuzzing
//
// 'go test' and the testing package support fuzzing, a testing technique where
// a function is called with randomly generated inputs to find bugs not
// anticipated by unit tests.
//
// Functions of the form
//
//	func FuzzXxx(*testing.F)
//
// are considered fuzz tests.
//
// For example:
//
//	func FuzzHex(f *testing.F) {
//	  for _, seed := range [][]byte{{}, {0}, {9}, {0xa}, {0xf}, {1, 2, 3, 4}} {
//	    f.Add(seed)
//	  }
//	  f.Fuzz(func(t *testing.T, in []byte) {
//	    enc := hex.EncodeToString(in)
//	    out, err := hex.DecodeString(enc)
//	    if err != nil {
//	      t.Fatalf("%v: decode: %v", in, err)
//	    }
//	    if !bytes.Equal(in, out) {
//	      t.Fatalf("%v: not equal after round trip: %v", in, out)
//	    }
//	  })
//	}
//
// A fuzz test maintains a seed corpus, or a set of inputs which are run by
// default, and can seed input generation. Seed inputs may be registered by
// calling [F.Add] or by storing files in the directory testdata/fuzz/<Name>
// (where <Name> is the name of the fuzz test) within the package containing
// the fuzz test. Seed inputs are optional, but the fuzzing engine may find
// bugs more efficiently when provided with a set of small seed inputs with good
// code coverage. These seed inputs can also serve as regression tests for bugs
// identified through fuzzing.
//
// The function passed to [F.Fuzz] within the fuzz test is considered the fuzz
// target. A fuzz target must accept a [*T] parameter, followed by one or more
// parameters for random inputs. The types of arguments passed to [F.Add] must
// be identical to the types of these parameters. The fuzz target may signal
// that it's found a problem the same way tests do: by calling [T.Fail] (or any
// method that calls it like [T.Error] or [T.Fatal]) or by panicking.
//
// When fuzzing is enabled (by setting the -fuzz flag to a regular expression
// that matches a specific fuzz test), the fuzz target is called with arguments
// generated by repeatedly making random changes to the seed inputs. On
// supported platforms, 'go test' compiles the test executable with fuzzing
// coverage instrumentation. The fuzzing engine uses that instrumentation to
// find and cache inputs that expand coverage, increasing the likelihood of
// finding bugs. If the fuzz target fails for a given input, the fuzzing engine
// writes the inputs that caused the failure to a file in the directory
// testdata/fuzz/<Name> within the package directory. This file later serves as
// a seed input. If the file can't be written at that location (for example,
// because the directory is read-only), the fuzzing engine writes the file to
// the fuzz cache directory within the build cache instead.
//
// When fuzzing is disabled, the fuzz target is called with the seed inputs
// registered with [F.Add] and seed inputs from testdata/fuzz/<Name>. In this
// mode, the fuzz test acts much like a regular test, with subtests started
// with [F.Fuzz] instead of [T.Run].
//
// See https://go.dev/doc/fuzz for documentation about fuzzing.
//
// # Skipping
//
// Tests or benchmarks may be skipped at run time with a call to
// [T.Skip] or [B.Skip]:
//
//	func TestTimeConsuming(t *testing.T) {
//	    if testing.Short() {
//	        t.Skip("skipping test in short mode.")
//	    }
//	    ...
//	}
//
// The [T.Skip] method can be used in a fuzz target if the input is invalid,
// but should not be considered a failing input. For example:
//
//	func FuzzJSONMarshaling(f *testing.F) {
//	    f.Fuzz(func(t *testing.T, b []byte) {
//	        var v interface{}
//	        if err := json.Unmarshal(b, &v); err != nil {
//	            t.Skip()
//	        }
//	        if _, err := json.Marshal(v); err != nil {
//	            t.Errorf("Marshal: %v", err)
//	        }
//	    })
//	}
//
// # Subtests and Sub-benchmarks
//
// The [T.Run] and [B.Run] methods allow defining subtests and sub-benchmarks,
// without having to define separate functions for each. This enables uses
// like table-driven benchmarks and creating hierarchical tests.
// It also provides a way to share common setup and tear-down code:
//
//	func TestFoo(t *testing.T) {
//	    // <setup code>
//	    t.Run("A=1", func(t *testing.T) { ... })
//	    t.Run("A=2", func(t *testing.T) { ... })
//	    t.Run("B=1", func(t *testing.T) { ... })
//	    // <tear-down code>
//	}
//
// Each subtest and sub-benchmark has a unique name: the combination of the name
// of the top-level test and the sequence of names passed to Run, separated by
// slashes, with an optional trailing sequence number for disambiguation.
//
// The argument to the -run, -bench, and -fuzz command-line flags is an unanchored regular
// expression that matches the test's name. For tests with multiple slash-separated
// elements, such as subtests, the argument is itself slash-separated, with
// expressions matching each name element in turn. Because it is unanchored, an
// empty expression matches any string.
// For example, using "matching" to mean "whose name contains":
//
//	go test -run ''        # Run all tests.
//	go test -run Foo       # Run top-level tests matching "Foo", such as "TestFooBar".
//	go test -run Foo/A=    # For top-level tests matching "Foo", run subtests matching "A=".
//	go test -run /A=1      # For all top-level tests, run subtests matching "A=1".
//	go test -fuzz FuzzFoo  # Fuzz the target matching "FuzzFoo"
//
// The -run argument can also be used to run a specific value in the seed
// corpus, for debugging. For example:
//
//	go test -run=FuzzFoo/9ddb952d9814
//
// The -fuzz and -run flags can both be set, in order to fuzz a target but
// skip the execution of all other tests.
//
// Subtests can also be used to control parallelism. A parent test will only
// complete once all of its subtests complete. In this example, all tests are
// run in parallel with each other, and only with each other, regardless of
// other top-level tests that may be defined:
//
//	func TestGroupedParallel(t *testing.T) {
//	    for _, tc := range tests {
//	        t.Run(tc.Name, func(t *testing.T) {
//	            t.Parallel()
//	            ...
//	        })
//	    }
//	}
//
// Run does not return until parallel subtests have completed, providing a way
// to clean up after a group of parallel tests:
//
//	func TestTeardownParallel(t *testing.T) {
//	    // This Run will not return until the parallel tests finish.
//	    t.Run("group", func(t *testing.T) {
//	        t.Run("Test1", parallelTest1)
//	        t.Run("Test2", parallelTest2)
//	        t.Run("Test3", parallelTest3)
//	    })
//	    // <tear-down code>
//	}
//
// # Main
//
// It is sometimes necessary for a test or benchmark program to do extra setup or teardown
// before or after it executes. It is also sometimes necessary to control
// which code runs on the main thread. To support these and other cases,
// if a test file contains a function:
//
//	func TestMain(m *testing.M)
//
// then the generated test will call TestMain(m) instead of running the tests or benchmarks
// directly. TestMain runs in the main goroutine and can do whatever setup
// and teardown is necessary around a call to m.Run. m.Run will return an exit
// code that may be passed to [os.Exit]. If TestMain returns, the test wrapper
// will pass the result of m.Run to [os.Exit] itself.
//
// When TestMain is called, flag.Parse has not been run. If TestMain depends on
// command-line flags, including those of the testing package, it should call
// [flag.Parse] explicitly. Command line flags are always parsed by the time test
// or benchmark functions run.
//
// A simple implementation of TestMain is:
//
//	func TestMain(m *testing.M) {
//		// call flag.Parse() here if TestMain uses flags
//		m.Run()
//	}
//
// TestMain is a low-level primitive and should not be necessary for casual
// testing needs, where ordinary test functions suffice.
//
// [go help test]: https://pkg.go.dev/cmd/go#hdr-Test_packages
// [go help testflag]: https://pkg.go.dev/cmd/go#hdr-Testing_flags

// X 0.0.3 — src/testing/testing.x
module testing

import bytes
import context
import errors
import flag
import fmt
import internal.race
import io
import math.rand
import os
import path.filepath
import reflect
import runtime
import runtime.debug
import runtime.trace
import slices
import strconv
import strings
import sync
import sync.atomic
import time
import unicode
import unsafe as _

//x:linkname init_ran testing.initRan
let mutable init_ran: boolean

//x:linkname parallel_start testing.parallelStart
let mutable parallel_start: atomic::Int64

//x:linkname parallel_stop testing.parallelStop
let mutable parallel_stop: atomic::Int64

// init registers testing flags. These flags are automatically registered by
// the "go test" command before running test functions, so Init is only needed
// when calling functions such as Benchmark without using "go test".
// Init is not safe to call concurrently. It has no effect if it was already called.
export function init() {
    if init_ran {
        return
    }
    init_ran = true
    short_inner = flag::bool_val("test.short", false, "run smaller test suite to save time")
    fail_fast = flag::bool_val("test.failfast", false, "do not start new tests after the first test failure")
    output_dir = flag::string_val("test.outputdir", "", "write profiles to `dir`")
    artifacts = flag::bool_val("test.artifacts", false, "store test artifacts in test.,outputdir")
    flag::var(&chatty, "test.v", "verbose: print additional output")
    count = flag::uint_val("test.count", 1, "run tests and benchmarks `n` times")
    cover_profile = flag::string_val("test.coverprofile", "", "write a coverage profile to `file`")
    gocoverdir = flag::string_val("test.gocoverdir", "", "write coverage intermediate files to this directory")
    match_list = flag::string_val("test.list", "", "list tests, examples, and benchmarks matching `regexp` then exit")
    match = flag::string_val("test.run", "", "run only tests and examples matching `regexp`")
    skip = flag::string_val("test.skip", "", "do not list or run tests matching `regexp`")
    mem_profile = flag::string_val("test.memprofile", "", "write an allocation profile to `file`")
    mem_profile_rate = flag::int_val("test.memprofilerate", 0, "set memory allocation profiling `rate` (see runtime.MemProfileRate)")
    cpu_profile = flag::string_val("test.cpuprofile", "", "write a cpu profile to `file`")
    block_profile = flag::string_val("test.blockprofile", "", "write a goroutine blocking profile to `file`")
    block_profile_rate = flag::int_val("test.blockprofilerate", 1, "set blocking profile `rate` (see runtime.SetBlockProfileRate)")
    mutex_profile = flag::string_val("test.mutexprofile", "", "write a mutex contention profile to the named file after execution")
    mutex_profile_fraction = flag::int_val("test.mutexprofilefraction", 1, "if >= 0, calls runtime.SetMutexProfileFraction()")
    panic_on_exit0 = flag::bool_val("test.paniconexit0", false, "panic on call to os.Exit(0)")
    trace_file = flag::string_val("test.trace", "", "write an execution trace to `file`")
    timeout = flag::duration("test.timeout", 0, "panic test binary after duration `d` (default 0, timeout disabled)")
    cpu_list_str = flag::string_val("test.cpu", "", "comma-separated `list` of cpu counts to run each test with")
    parallel = flag::int_val("test.parallel", runtime::gomaxprocs(0), "run at most `n` tests in parallel")
    testlog = flag::string_val("test.testlogfile", "", "write test action log to `file` (for use only by cmd/go)")
    shuffle = flag::string_val("test.shuffle", "off", "randomize the execution order of tests and benchmarks")
    full_path = flag::bool_val("test.fullpath", false, "show full file names in error messages")
    init_benchmark_flags()
    init_fuzz_flags()
}

//x:linkname short_inner testing.short
// Flags, registered during Init.
let mutable short_inner: &boolean

//x:linkname fail_fast testing.failFast
let mutable fail_fast: &boolean

//x:linkname output_dir testing.outputDir
let mutable output_dir: &string

let mutable artifacts: &boolean

let mutable chatty: ChattyFlag

let mutable count: &uint

//x:linkname cover_profile testing.coverProfile
let mutable cover_profile: &string

let mutable gocoverdir: &string

//x:linkname match_list testing.matchList
let mutable match_list: &string

let mutable match: &string

let mutable skip: &string

//x:linkname mem_profile testing.memProfile
let mutable mem_profile: &string

//x:linkname mem_profile_rate testing.memProfileRate
let mutable mem_profile_rate: &integer

//x:linkname cpu_profile testing.cpuProfile
let mutable cpu_profile: &string

//x:linkname block_profile testing.blockProfile
let mutable block_profile: &string

//x:linkname block_profile_rate testing.blockProfileRate
let mutable block_profile_rate: &integer

//x:linkname mutex_profile testing.mutexProfile
let mutable mutex_profile: &string

//x:linkname mutex_profile_fraction testing.mutexProfileFraction
let mutable mutex_profile_fraction: &integer

//x:linkname panic_on_exit0 testing.panicOnExit0
let mutable panic_on_exit0: &boolean

//x:linkname trace_file testing.traceFile
let mutable trace_file: &string

let mutable timeout: &time::Duration

//x:linkname cpu_list_str testing.cpuListStr
let mutable cpu_list_str: &string

let mutable parallel: &integer

let mutable shuffle: &string

let mutable testlog: &string

//x:linkname full_path testing.fullPath
let mutable full_path: &boolean

//x:linkname have_examples testing.haveExamples
let mutable have_examples: boolean

//x:linkname cpu_list testing.cpuList
let mutable cpu_list: [integer]

//x:linkname testlog_file testing.testlogFile
let mutable testlog_file: &os::File

//x:linkname artifact_dir testing.artifactDir
let mutable artifact_dir: string

//x:linkname num_failed testing.numFailed
let mutable num_failed: atomic::Uint32

let mutable running: sync::Map

struct ChattyFlag {
    on: boolean,
    json: boolean,
}

export function (&ChattyFlag).is_bool_flag() -> boolean {
    return true
}

export function (mutable f: &ChattyFlag).set(arg: string) -> Error {
    when arg is {
        "true" | "test2json" => {
            f.on = true
            f.json = arg == "test2json"
        }
        "false" => {
            f.on = false
            f.json = false
        }
        _ => {
            return fmt::errorf("invalid flag -test.v=%s", arg)
        }
    }
    return nil
}

export function (f: &ChattyFlag).string() -> string {
    if f.json {
        return "test2json"
    }
    if f.on {
        return "true"
    }
    return "false"
}

export function (f: &ChattyFlag).get() -> any {
    if f.json {
        return "test2json"
    }
    return f.on
}

const MARK_FRAMING: byte = 'V' & ~'@'

const MARK_ERR_BEGIN: byte = 'O' & ~'@'

const MARK_ERR_END: byte = 'N' & ~'@'

const MARK_ESCAPE: byte = '[' & ~'@'

function (f: &ChattyFlag).prefix() -> string {
    if f.json {
        return MARK_FRAMING as string
    }
    return ""
}

struct ChattyPrinter {
    w: io::Writer,
    last_name_mu: sync::Mutex,
    last_name: string,
    json: boolean,
}

//x:linkname new_chatty_printer testing.newChattyPrinter
function new_chatty_printer(w: io::Writer) -> &ChattyPrinter {
    return &ChattyPrinter { w: w, json: chatty.json }
}

// ChattyPrinter.prefix is like chatty.prefix but using p.json instead of chatty.json.
// Using p.json allows tests to check the json behavior without modifying
// the global variable. For convenience, we allow p == nil and treat
// that as not in json mode (because it's not chatty at all).
function (p: &ChattyPrinter).prefix() -> string {
    if p != nil and p.json {
        return MARK_FRAMING as string
    }
    return ""
}

// ChattyPrinter.updatef prints a message about the status of the named test to w.
// The formatted message must include the test name itself.
export function (mutable p: &ChattyPrinter).updatef(test_name: string, format: string, args: [any]...) {
    p.last_name_mu.lock()
    defer p.last_name_mu.unlock()
    p.last_name = test_name
    fmt::fprintf(p.w, p.prefix() + format, args...)
}

// ChattyPrinter.printf prints a message, generated by the named test, that does not
// necessarily mention that tests's name itself.
export function (mutable p: &ChattyPrinter).printf(test_name: string, format: string, args: [any]...) {
    p.last_name_mu.lock()
    defer p.last_name_mu.unlock()
    if p.last_name == "" {
        p.last_name = test_name
    } else if p.last_name != test_name {
        fmt::fprintf(p.w, "%s=== NAME  %s\n", p.prefix(), test_name)
        p.last_name = test_name
    }
    fmt::fprintf(p.w, format, args...)
}

interface StringWriter extends io::Writer, io::StringWriter {}

// EscapeWriter is a `io::Writer` that escapes test framing markers.
struct EscapeWriter {
    w: StringWriter,
}

export function (w: EscapeWriter).write_string(s: string) -> (integer, Error) {
    return w.write(s as [byte])
}

export function (w: EscapeWriter).write(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable m: integer = 0
    let mutable err: Error = nil
    while p.length() > 0 {
        let i = w.next_mark(p)
        if i < 0 {
            break
        }
        (m, err) = w.w.write(p[..<i])
        n += m
        if err != nil {
            break
        }
        (m, err) = w.w.write([MARK_ESCAPE, p[i]])
        if err != nil {
            break
        }
        if m != 2 {
            return (n, fmt::errorf("short write"))
        }
        n += 1
        p = p[i + 1..]
    }
    (m, err) = w.w.write(p)
    n += m
    return (n, err)
}

function (EscapeWriter).next_mark(p: [byte]) -> integer {
    for (i, b) in p {
        when b is {
            MARK_FRAMING | MARK_ERR_BEGIN | MARK_ERR_END | MARK_ESCAPE => {
                return i
            }
        }
    }
    return -1
}

// The maximum number of stack frames to go through when skipping helper functions for
// the purpose of decorating log messages.
const MAX_STACK_LEN = 50

// Common holds the elements common between T and B and
// captures common methods such as Errorf.
struct Common {
    mu: sync::RWMutex,
    output_field: [byte],
    w: io::Writer,
    o: &OutputWriter,
    ran: boolean,
    failed_field: boolean,
    skipped_field: boolean,
    done: boolean,
    helper_p_cs: {uintptr: struct {}},
    helper_names: {string: struct {}},
    cleanups: [() -> unit],
    cleanup_name: string,
    cleanup_pc: [uintptr],
    finished: boolean,
    in_fuzz_fn: boolean,
    is_synctest: boolean,
    chatty: &ChattyPrinter,
    bench: boolean,
    has_sub: atomic::Bool,
    cleanup_started: atomic::Bool,
    runner: string,
    is_parallel: boolean,
    parent: &Common,
    level: integer,
    creator: [uintptr],
    module_path: string,
    import_path: string,
    name_field: string,
    start: HighPrecisionTime_inner,
    duration: time::Duration,
    barrier: Channel<boolean>,
    signal: Channel<boolean>,
    sub: [&T],
    last_race_errors: atomic::Int64,
    race_error_logged: atomic::Bool,
    temp_dir_mu: sync::Mutex,
    temp_dir_field: string,
    temp_dir_err: Error,
    temp_dir_seq: int32,
    artifact_dir_once: sync::Once,
    artifact_dir_field: string,
    artifact_dir_err: Error,
    ctx: context::Context,
    cancel_ctx: context::CancelFunc,
}

//x:linkname short testing.Short
// short reports whether the -test.short flag is set.
export function short() -> boolean {
    if short_inner == nil {
        panic("testing: Short called before Init")
    }
    if not flag::parsed() {
        panic("testing: Short called before Parse")
    }
    return *short_inner
}

// test_binary is set by cmd/go to "1" if this is a binary built by "go test".
// The value is set to "1" by a -X option to cmd/link. We assume that
// because this is possible, the compiler will not optimize testBinary
// into a constant on the basis that it is an unexported package-scope
// variable that is never changed. If the compiler ever starts implementing
// such an optimization, we will need some technique to mark this variable
// as "changed by a cmd/link -X option".
let test_binary = "0"

//x:linkname testing testing.Testing
// testing reports whether the current code is being run in a test.
// This will report true in programs created by "go test",
// false in programs created by "go build".
export function testing() -> boolean {
    return test_binary == "1"
}

//x:linkname cover_mode testing.CoverMode
// cover_mode reports what the test coverage mode is set to. The
// values are "set", "count", or "atomic". The return value will be
// empty if test coverage is not enabled.
export function cover_mode() -> string {
    return cover.mode
}

//x:linkname verbose testing.Verbose
// verbose reports whether the -test.v flag is set.
export function verbose() -> boolean {
    if not flag::parsed() {
        panic("testing: Verbose called before Parse")
    }
    return chatty.on
}

function (c: &Common).check_fuzz_fn(name: string) {
    if c.in_fuzz_fn {
        panic(fmt::sprintf("testing: f.%s was called inside the fuzz target, use t.%s instead", name, name))
    }
}

// Common.frame_skip searches, starting after skip frames, for the first caller frame
// in a function not marked as a helper and returns that frame.
// The search stops if it finds a tRunner function that
// was the entry point into the test and the test is not a subtest.
// This function must be called with c.mu held.
function (mutable c: &Common).frame_skip(skip: integer) -> runtime::Frame {
    let mutable should_unlock = false
    defer function() {
        if should_unlock {
            c.mu.unlock()
        }
    }()
    let pc: [uintptr; MAX_STACK_LEN] = ([uintptr; 50])::zero()
    let n = runtime::callers(skip + 2, pc[..])
    if n == 0 {
        panic("testing: zero callers found")
    }
    let mutable frames = runtime::callers_frames(pc[..<n])
    let mutable first_frame = runtime::Frame {}
    let mutable prev_frame = runtime::Frame {}
    let mutable frame = runtime::Frame {}
    let mutable skip_range = false
    {
        let mutable more = true
        while more {
            (frame, more) = frames.next()
            if skip_range {
                skip_range = false
                prev_frame = frame
                continue
            }
            if frame.function == "runtime.gopanic" {
                prev_frame = frame
                continue
            }
            if frame.function == c.cleanup_name {
                frames = runtime::callers_frames(c.cleanup_pc)
                prev_frame = frame
                continue
            }
            if first_frame.pc == 0 {
                first_frame = frame
            }
            if frame.function == c.runner {
                if c.level > 1 {
                    frames = runtime::callers_frames(c.creator)
                    let parent = c.parent
                    if should_unlock {
                        c.mu.unlock()
                    }
                    c = parent
                    should_unlock = true
                    c.mu.lock()
                    prev_frame = frame
                    continue
                }
                return prev_frame
            }
            if c.helper_names == nil {
                c.helper_names = ({string: struct {}})::new()
                for pc in c.helper_p_cs.keys() {
                    c.helper_names[pc_to_name(pc)] = struct {}
                }
            }
            let mutable fn_name = frame.function
            // Ignore trailing -rangeN used for iterator functions.
            const RANGE_SUFFIX = "-range"
            {
                let suffix_idx = strings::last_index(fn_name, RANGE_SUFFIX)
                if suffix_idx > 0 {
                    let mutable ok = true
                    {
                        let mutable i = suffix_idx + RANGE_SUFFIX.length()
                        while i < fn_name.length() {
                            if fn_name[i] < '0' or fn_name[i] > '9' {
                                ok = false
                                break
                            }
                            i += 1
                        }
                    }
                    if ok {
                        fn_name = fn_name[..<suffix_idx]
                        skip_range = true
                    }
                }
            }
            {
                let is_wrapper = (strings::has_prefix(fn_name, "testing.(*T).") or strings::has_prefix(fn_name, "testing.(*B).") or strings::has_prefix(fn_name, "testing.(*F).")) and (strings::has_suffix(fn_name, ".error") or strings::has_suffix(fn_name, ".errorf") or strings::has_suffix(fn_name, ".fatal") or strings::has_suffix(fn_name, ".fatalf") or strings::has_suffix(fn_name, ".log") or strings::has_suffix(fn_name, ".logf") or strings::has_suffix(fn_name, ".skip") or strings::has_suffix(fn_name, ".skipf") or strings::has_suffix(fn_name, ".fail_now") or strings::has_suffix(fn_name, ".skip_now") or strings::has_suffix(fn_name, ".helper") or strings::has_suffix(fn_name, ".cleanup"))
                let (_, ok) = c.helper_names[fn_name]
                if not ok and not is_wrapper {
                    return frame
                }
            }
            prev_frame = frame
        }
    }
    return first_frame
}

// Common.flush_to_parent writes c.output to the parent after first writing the header
// with the given format and arguments.
function (mutable c: &Common).flush_to_parent(test_name: string, mutable format: string, mutable args: [any]...) {
    let mutable p = c.parent
    p.mu.lock()
    defer p.mu.unlock()
    c.mu.lock()
    defer c.mu.unlock()
    if c.output_field.length() > 0 {
        format += "%s"
        args = args[..<args.length()].clip().appending(c.output_field)
        c.output_field = c.output_field[..<0]
    }
    if c.chatty != nil and (p.w == c.chatty.w or c.chatty.json) {
        c.chatty.updatef(test_name, format, args...)
    } else {
        fmt::fprintf(p.w, c.chatty.prefix() + format, args...)
    }
}

struct Indenter {
    c: &Common,
}

const INDENT = "    "

export function (mutable w: Indenter).write(mutable b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    n = b.length()
    while b.length() > 0 {
        let mutable end = bytes::index_byte(b, '\n')
        if end == -1 {
            end = b.length()
        } else {
            end += 1
        }
        let mutable line = b[..<end]
        if line[0] == MARK_FRAMING {
            w.c.output_field = w.c.output_field.appending(MARK_FRAMING)
            line = line[1..]
        }
        w.c.output_field = w.c.output_field.extend(INDENT)
        w.c.output_field = w.c.output_field.extend(line)
        b = b[end..]
    }
    return (n, err)
}

//x:linkname fmt_duration testing.fmtDuration
// fmt_duration returns a string representing d in the form "87.00s".
function fmt_duration(d: time::Duration) -> string {
    return fmt::sprintf("%.2fs", d.seconds())
}

// TB is the interface common to `T`, `B`, and `F`.
export interface TB {
    function artifact_dir() -> string
    function attr(key: string, value: string)
    function cleanup(_: () -> unit)
    function error(args: [any]...)
    function errorf(format: string, args: [any]...)
    function fail()
    function fail_now()
    function failed() -> boolean
    function fatal(args: [any]...)
    function fatalf(format: string, args: [any]...)
    function helper()
    function log(args: [any]...)
    function logf(format: string, args: [any]...)
    function name() -> string
    function setenv(key: string, value: string)
    function chdir(dir: string)
    function skip(args: [any]...)
    function skip_now()
    function skipf(format: string, args: [any]...)
    function skipped() -> boolean
    function temp_dir() -> string
    function context() -> context::Context
    function output() -> io::Writer
    private function private()
}

// T is a type passed to Test functions to manage test state and support formatted test logs.
// A test ends when its Test function returns or calls any of the methods
// `T.fail_now`, `T.fatal`, `T.fatalf`, `T.skip_now`, `T.skip`, or `T.skipf`. Those methods, as well as
// the `T.parallel` method, must be called only from the task running the
// Test function.
// The other reporting methods, such as the variations of `T.log` and `T.error`,
// may be called simultaneously from multiple tasks.
export struct T {
    common: Common,
    deny_parallel: boolean,
    tstate: &TestState,
}

export function (self_recv: &T).artifact_dir() -> string {
    return self_recv.common.artifact_dir()
}

export function (self_recv: &T).attr(key: string, value: string) {
    self_recv.common.attr(key, value)
}

export function (self_recv: &T).cleanup(f: () -> unit) {
    self_recv.common.cleanup(f)
}

export function (self_recv: &T).context() -> context::Context {
    return self_recv.common.context()
}

export function (self_recv: &T).error(args: any...) {
    self_recv.common.error(args...)
}

export function (self_recv: &T).errorf(format: string, args: any...) {
    self_recv.common.errorf(format, args...)
}

export function (self_recv: &T).fail() {
    self_recv.common.fail()
}

export function (self_recv: &T).fail_now() {
    self_recv.common.fail_now()
}

export function (self_recv: &T).failed() -> boolean {
    return self_recv.common.failed()
}

export function (self_recv: &T).fatal(args: any...) {
    self_recv.common.fatal(args...)
}

export function (self_recv: &T).fatalf(format: string, args: any...) {
    self_recv.common.fatalf(format, args...)
}

export function (self_recv: &T).helper() {
    self_recv.common.helper_skip(3)
}

export function (self_recv: &T).log(args: any...) {
    self_recv.common.log(args...)
}

export function (self_recv: &T).logf(format: string, args: any...) {
    self_recv.common.logf(format, args...)
}

export function (self_recv: &T).name() -> string {
    return self_recv.common.name()
}

export function (self_recv: &T).output() -> io::Writer {
    return self_recv.common.output()
}

export function (self_recv: &T).skip(args: any...) {
    self_recv.common.skip(args...)
}

export function (self_recv: &T).skip_now() {
    self_recv.common.skip_now()
}

export function (self_recv: &T).skipf(format: string, args: any...) {
    self_recv.common.skipf(format, args...)
}

export function (self_recv: &T).skipped() -> boolean {
    return self_recv.common.skipped()
}

export function (self_recv: &T).temp_dir() -> string {
    return self_recv.common.temp_dir()
}

function (self_recv: &T).call_site(skip: integer) -> string {
    return self_recv.common.call_site(skip)
}

function (self_recv: &T).check_fuzz_fn(name: string) {
    self_recv.common.check_fuzz_fn(name)
}

function (self_recv: &T).check_races() -> int64 {
    return self_recv.common.check_races()
}

function (self_recv: &T).destination() -> &Common {
    return self_recv.common.destination()
}

function (self_recv: &T).flush_partial() {
    self_recv.common.flush_partial()
}

function (self_recv: &T).flush_to_parent(test_name: string, format: string, args: any...) {
    self_recv.common.flush_to_parent(test_name, format, args...)
}

function (self_recv: &T).frame_skip(skip: integer) -> runtime::Frame {
    return self_recv.common.frame_skip(skip)
}

function (self_recv: &T).log_inner(s: string, is_err: boolean) {
    self_recv.common.log_inner(s, is_err)
}

function (self_recv: &T).make_artifact_dir() -> (string, Error) {
    return self_recv.common.make_artifact_dir()
}

function (self_recv: &T).make_temp_dir() -> (string, Error) {
    return self_recv.common.make_temp_dir()
}

function (self_recv: &T).private() {
    self_recv.common.private()
}

function (self_recv: &T).relative_artifact_base() -> string {
    return self_recv.common.relative_artifact_base()
}

function (self_recv: &T).reset_races() {
    self_recv.common.reset_races()
}

function (self_recv: &T).run_cleanup(ph: PanicHandling) -> any {
    return self_recv.common.run_cleanup(ph)
}

function (self_recv: &T).set_output_writer() {
    self_recv.common.set_output_writer()
}

function (self_recv: &T).set_ran() {
    self_recv.common.set_ran()
}

function (c: &Common).private() {
}

// Common.name returns the name of the running (sub-) test or benchmark.
// The name will include the name of the test along with the names of
// any nested sub-tests. If two sibling sub-tests have the same name,
// Name will append a suffix to guarantee the returned name is unique.
export function (c: &Common).name() -> string {
    return c.name_field
}

function (mutable c: &Common).set_ran() {
    if c.parent != nil {
        c.parent.set_ran()
    }
    c.mu.lock()
    defer c.mu.unlock()
    c.ran = true
}

// Common.fail marks the function as having failed but continues execution.
export function (mutable c: &Common).fail() {
    if c.parent != nil {
        c.parent.fail()
    }
    c.mu.lock()
    defer c.mu.unlock()
    if c.done {
        panic("Fail in goroutine after " + c.name_field + " has completed")
    }
    c.failed_field = true
}

// Common.failed reports whether the function has failed.
export function (mutable c: &Common).failed() -> boolean {
    c.mu.r_lock()
    defer c.mu.r_unlock()
    if not c.done and race::errors() as int64 > c.last_race_errors.load() {
        c.mu.r_unlock()
        c.check_races()
        c.mu.r_lock()
    }
    return c.failed_field
}

// Common.fail_now marks the function as having failed and stops its execution
// by calling `runtime::goexit` (which then runs all deferred calls in the
// current task).
// Execution will continue at the next test or benchmark.
// FailNow must be called from the task running the
// test or benchmark function, not from other tasks
// created during the test. Calling FailNow does not stop
// those other tasks.
export function (mutable c: &Common).fail_now() {
    c.check_fuzz_fn("FailNow")
    c.fail()
    c.mu.lock()
    c.finished = true
    c.mu.unlock()
    runtime::goexit()
}

// Common.log_inner generates the output. It is always at the same stack depth. log inserts
// indentation and the final newline if necessary. It prefixes the string
// with the file and line of the call site.
function (mutable c: &Common).log_inner(mutable s: string, is_err: boolean) {
    s = strings::trim_suffix(s, "\n")
    s = strings::replace_all(s, "\n", "\n" + INDENT)
    s += "\n"
    let mutable n = c.destination()
    if n == nil {
        panic("Log in goroutine after " + c.name_field + " has completed: " + s)
    }
    s = n.call_site(3) + s
    n.flush_partial()
    n.o.write_inner(s as [byte], is_err)
}

// Common.destination selects the test to which output should be appended. It returns the
// test if it is incomplete. Otherwise, it finds its closest incomplete parent.
function (mutable c: &Common).destination() -> &Common {
    c.mu.lock()
    defer c.mu.unlock()
    if not c.done and not c.is_synctest {
        return c
    }
    {
        let mutable parent = c.parent
        while parent != nil {
            parent.mu.lock()
            defer parent.mu.unlock()
            if not parent.done {
                return parent
            }
            parent = parent.parent
        }
    }
    return nil
}

// Common.call_site retrieves and formats the file and line of the call site.
function (mutable c: &Common).call_site(skip: integer) -> string {
    c.mu.lock()
    defer c.mu.unlock()
    let frame = c.frame_skip(skip)
    let mutable file = frame.file
    let mutable line = frame.line
    if file != "" {
        if *full_path {
        } else {
            file = filepath::base(file)
        }
    } else {
        file = "???"
    }
    if line == 0 {
        line = 1
    }
    return fmt::sprintf("%s:%d: ", file, line)
}

// Common.flush_partial checks the buffer for partial logs and outputs them.
function (mutable c: &Common).flush_partial() {
    let partial = function() -> boolean {
        c.mu.lock()
        defer c.mu.unlock()
        return c.o != nil and c.o.partial.length() > 0
    }
    if partial() {
        c.o.write("\n" as [byte])
    }
}

// Common.output returns a Writer that writes to the same test output stream as TB.Log.
// The output is indented like TB.Log lines, but Output does not
// add source locations or newlines. The output is internally line
// buffered, and a call to TB.Log or the end of the test will implicitly
// flush the buffer, followed by a newline. After a test function and all its
// parents return, neither Output nor the Write method may be called.
export function (mutable c: &Common).output() -> io::Writer {
    c.check_fuzz_fn("Output")
    let n = c.destination()
    if n == nil {
        panic("Output called after " + c.name_field + " has completed")
    }
    return n.o
}

// Common.set_output_writer initializes an outputWriter and sets it as a common field.
function (mutable c: &Common).set_output_writer() {
    c.o = &OutputWriter { c: c }
}

// OutputWriter buffers, formats and writes log messages.
struct OutputWriter {
    c: &Common,
    partial: [byte],
}

// OutputWriter.write writes a log message to the test's output stream, properly formatted and
// indented. It may not be called after a test function and all its parents return.
export function (mutable o: &OutputWriter).write(p: [byte]) -> (integer, Error) {
    return o.write_inner(p, false)
}

function (mutable o: &OutputWriter).write_inner(p: [byte], is_err: boolean) -> (integer, Error) {
    if o == nil or o.c == nil {
        return (0, nil)
    }
    if o.c.destination() == nil {
        panic("Write called after " + o.c.name_field + " has completed")
    }
    o.c.mu.lock()
    defer o.c.mu.unlock()
    let lines = bytes::split_after(p, "\n" as [byte])
    let last = lines.length() - 1
    for (i, line) in lines[..<last] {
        if i == 0 and o.partial.length() > 0 {
            line = slices::concat(o.partial, line)
            o.partial = o.partial[..<0]
        }
        o.write_line(line, is_err and i == 0, is_err and i == last - 1)
    }
    o.partial = o.partial.extend(lines[last])
    return (p.length(), nil)
}

// OutputWriter.write_line generates the output for a given line.
function (mutable o: &OutputWriter).write_line(mutable b: [byte], err_begin: boolean, err_end: boolean) {
    if o.c.done or o.c.chatty == nil {
        o.c.output_field = o.c.output_field.extend(INDENT)
        o.c.output_field = o.c.output_field.extend(b)
        return
    }
    if o.c.chatty.json {
        b = escape_markers(b)
    }
    let mutable str_err_begin: string = ""
    let mutable str_err_end: string = ""
    if err_begin and o.c.chatty.json {
        str_err_begin = MARK_ERR_BEGIN as string
    }
    let mutable c: [byte] = nil
    if err_end and o.c.chatty.json {
        let i = b.length()
        if b.length() > 0 and b[i - 1] == '\n' {
            (b, c) = (b[..<i - 1], b[i - 1..])
        }
        str_err_end = MARK_ERR_END as string
    }
    if o.c.bench {
        fmt::printf("%s%s%s%s%s", str_err_begin, INDENT, b, str_err_end, c)
    } else {
        o.c.chatty.printf(o.c.name_field, "%s%s%s%s%s", str_err_begin, INDENT, b, str_err_end, c)
    }
}

//x:linkname escape_markers testing.escapeMarkers
function escape_markers(b: [byte]) -> [byte] {
    let mutable j = next_mark(b)
    if j < 0 {
        return b
    }
    let mutable c = ([byte])::with_capacity(b.length() + 10)
    let mutable i = 0
    while i < b.length() and j >= i {
        if j > i {
            c = c.extend(b[i..<j])
        }
        c = c.appending_all([MARK_ESCAPE, b[j]])
        i = j + 1
        j = i + next_mark(b[i..])
    }
    if i < b.length() {
        c = c.extend(b[i..])
    }
    return c
}

//x:linkname next_mark testing.nextMark
function next_mark(b: [byte]) -> integer {
    for (i, b) in b {
        when b is {
            MARK_FRAMING | MARK_ESCAPE | MARK_ERR_BEGIN | MARK_ERR_END => {
                return i
            }
        }
    }
    return -1
}

// Common.log formats its arguments using default formatting, analogous to `fmt::println`,
// and records the text in the error log. For tests, the text will be printed only if
// the test fails or the -test.v flag is set. For benchmarks, the text is always
// printed to avoid having performance depend on the value of the -test.v flag.
// It is an error to call Log after a test or benchmark returns.
export function (mutable c: &Common).log(args: [any]...) {
    c.check_fuzz_fn("Log")
    c.log_inner(fmt::sprintln(args...), false)
}

// Common.logf formats its arguments according to the format, analogous to `fmt::printf`, and
// records the text in the error log. A final newline is added if not provided. For
// tests, the text will be printed only if the test fails or the -test.v flag is
// set. For benchmarks, the text is always printed to avoid having performance
// depend on the value of the -test.v flag.
// It is an error to call Logf after a test or benchmark returns.
export function (mutable c: &Common).logf(format: string, args: [any]...) {
    c.check_fuzz_fn("Logf")
    c.log_inner(fmt::sprintf(format, args...), false)
}

// Common.error is equivalent to Log followed by Fail.
export function (mutable c: &Common).error(args: [any]...) {
    c.check_fuzz_fn("Error")
    c.log_inner(fmt::sprintln(args...), true)
    c.fail()
}

// Common.errorf is equivalent to Logf followed by Fail.
export function (mutable c: &Common).errorf(format: string, args: [any]...) {
    c.check_fuzz_fn("Errorf")
    c.log_inner(fmt::sprintf(format, args...), true)
    c.fail()
}

// Common.fatal is equivalent to Log followed by FailNow.
export function (mutable c: &Common).fatal(args: [any]...) {
    c.check_fuzz_fn("Fatal")
    c.log_inner(fmt::sprintln(args...), true)
    c.fail_now()
}

// Common.fatalf is equivalent to Logf followed by FailNow.
export function (mutable c: &Common).fatalf(format: string, args: [any]...) {
    c.check_fuzz_fn("Fatalf")
    c.log_inner(fmt::sprintf(format, args...), true)
    c.fail_now()
}

// Common.skip is equivalent to Log followed by SkipNow.
export function (mutable c: &Common).skip(args: [any]...) {
    c.check_fuzz_fn("Skip")
    c.log_inner(fmt::sprintln(args...), false)
    c.skip_now()
}

// Common.skipf is equivalent to Logf followed by SkipNow.
export function (mutable c: &Common).skipf(format: string, args: [any]...) {
    c.check_fuzz_fn("Skipf")
    c.log_inner(fmt::sprintf(format, args...), false)
    c.skip_now()
}

// Common.skip_now marks the test as having been skipped and stops its execution
// by calling `runtime::goexit`.
// If a test fails (see Error, Errorf, Fail) and is then skipped,
// it is still considered to have failed.
// Execution will continue at the next test or benchmark. See also FailNow.
// SkipNow must be called from the task running the test, not from
// other tasks created during the test. Calling SkipNow does not stop
// those other tasks.
export function (mutable c: &Common).skip_now() {
    c.check_fuzz_fn("SkipNow")
    c.mu.lock()
    c.skipped_field = true
    c.finished = true
    c.mu.unlock()
    runtime::goexit()
}

// Common.skipped reports whether the test was skipped.
export function (mutable c: &Common).skipped() -> boolean {
    c.mu.r_lock()
    defer c.mu.r_unlock()
    return c.skipped_field
}

// Common.helper marks the calling function as a test helper function.
// When printing file and line information, that function will be skipped.
// Helper may be called simultaneously from multiple tasks.
export function (mutable c: &Common).helper() {
    c.helper_skip(2)
}

function (mutable c: &Common).helper_skip(skip: integer) {
    if c.is_synctest {
        c = c.parent
    }
    c.mu.lock()
    defer c.mu.unlock()
    if c.helper_p_cs == nil {
        c.helper_p_cs = ({uintptr: struct {}})::new()
    }
    let pc: [uintptr; 1] = ([uintptr; 1])::zero()
    let n = runtime::callers(skip, pc[..])
    if n == 0 {
        panic("testing: zero callers found")
    }
    {
        let (_, found) = c.helper_p_cs[pc[0]]
        if not found {
            c.helper_p_cs[pc[0]] = struct {}
            c.helper_names = nil
        }
    }
}

// Common.cleanup registers a function to be called when the test (or subtest) and all its
// subtests complete. Cleanup functions will be called in last added,
// first called order.
export function (mutable c: &Common).cleanup(f: () -> unit) {
    c.check_fuzz_fn("Cleanup")
    let pc: [uintptr; MAX_STACK_LEN] = ([uintptr; 50])::zero()
    let n = runtime::callers(2, pc[..])
    let cleanup_pc = pc[..<n]
    let fn = function() {
        defer function() {
            c.mu.lock()
            defer c.mu.unlock()
            c.cleanup_name = ""
            c.cleanup_pc = nil
        }()
        let name = caller_name(0)
        c.mu.lock()
        c.cleanup_name = name
        c.cleanup_pc = cleanup_pc
        c.mu.unlock()
        f()
    }
    c.mu.lock()
    defer c.mu.unlock()
    c.cleanups = c.cleanups.appending(fn)
}

// Common.artifact_dir returns a directory in which the test should store output files.
// When the -artifacts flag is provided, this directory is located
// under the output directory. Otherwise, ArtifactDir returns a temporary directory
// that is removed after the test completes.
// Each test or subtest within each test package has a unique artifact directory.
// Repeated calls to ArtifactDir in the same test or subtest return the same directory.
// Subtest outputs are not located under the parent test's output directory.
export function (mutable c: &Common).artifact_dir() -> string {
    c.check_fuzz_fn("ArtifactDir")
    c.artifact_dir_once.do(function() {
        (c.artifact_dir_field, c.artifact_dir_err) = c.make_artifact_dir()
    })
    if c.artifact_dir_err != nil {
        c.fatalf("ArtifactDir: %v", c.artifact_dir_err)
    }
    return c.artifact_dir_field
}

//x:linkname hash_string testing.hashString
function hash_string(s: string) -> uint64 {
    let mutable h: uint64 = 0
    {
        let mutable i = 0
        while i < s.length() {
            h ^= s[i] as uint64
            h *= 1099511628211
            i += 1
        }
    }
    return h
}

// Common.make_artifact_dir creates the artifact directory for a test.
// The artifact directory is:
// <output dir>/_artifacts/<test package>/<test name>/<random>
// The test package is the package import path with the module name prefix removed.
// The test name is truncated if too long.
// Special characters are removed from the path.
function (mutable c: &Common).make_artifact_dir() -> (string, Error) {
    if not (*artifacts) {
        return c.make_temp_dir()
    }
    let artifact_base = filepath::join(artifact_dir, c.relative_artifact_base())
    {
        let err = os::mkdir_all(artifact_base, 0o777)
        if err != nil {
            return ("", err)
        }
    }
    let (dir, err) = os::mkdir_temp(artifact_base, "")
    if err != nil {
        return ("", err)
    }
    if c.chatty != nil {
        c.chatty.updatef(c.name_field, "=== ARTIFACTS %s %v\n", c.name_field, dir)
    }
    return (dir, nil)
}

function (c: &Common).relative_artifact_base() -> string {
    // If the test name is longer than maxNameSize, truncate it and replace the last
    // hashSize bytes with a hash of the full name.
    const MAX_NAME_SIZE = 64
    let mutable name = strings::replace_all(c.name_field, "/", "__")
    if name.length() > MAX_NAME_SIZE {
        let h = fmt::sprintf("%0x", hash_string(name))
        name = name[..<MAX_NAME_SIZE - h.length()] + h
    }
    let mutable pkg = strings::trim_prefix(c.import_path, c.module_path)
    pkg = strings::trim_prefix(pkg, "/")
    let mutable base = name
    if pkg != "" {
        base = pkg + "/" + name
    }
    base = remove_symbols_except(base, "!#$%&()+,-.=@^_{}~ /")
    let (_re_0_0, err) = filepath::localize(base)
    base = _re_0_0
    if err != nil {
        base = ""
    }
    return base
}

//x:linkname remove_symbols_except testing.removeSymbolsExcept
function remove_symbols_except(s: string, allowed: string) -> string {
    let mapper = function(r: character) -> character {
        if unicode::is_letter(r) or unicode::is_number(r) or strings::contains_rune(allowed, r) {
            return r
        }
        return -1
    }
    return strings::map(mapper, s)
}

// Common.temp_dir returns a temporary directory for the test to use.
// The directory is automatically removed when the test and
// all its subtests complete.
// Each subsequent call to TempDir returns a unique directory;
// if the directory creation fails, TempDir terminates the test by calling Fatal.
// If the environment variable GOTMPDIR is set, the temporary directory will
// be created somewhere beneath it.
export function (mutable c: &Common).temp_dir() -> string {
    c.check_fuzz_fn("TempDir")
    let (dir, err) = c.make_temp_dir()
    if err != nil {
        c.fatalf("TempDir: %v", err)
    }
    return dir
}

function (mutable c: &Common).make_temp_dir() -> (string, Error) {
    c.temp_dir_mu.lock()
    let mutable non_existent: boolean = false
    if c.temp_dir_field == "" {
        non_existent = true
    } else {
        let (_, err) = os::stat(c.temp_dir_field)
        non_existent = os::is_not_exist(err)
        if err != nil and not non_existent {
            return ("", err)
        }
    }
    if non_existent {
        c.helper()
        let mutable pattern = c.name()
        pattern = pattern[..<min(pattern.length(), 64)]
        // Drop unusual characters (such as path separators or
        // characters interacting with globs) from the directory name to
        // avoid surprising os.MkdirTemp behavior.
        const ALLOWED = "!#$%&()+,-.=@^_{}~ "
        pattern = remove_symbols_except(pattern, ALLOWED)
        (c.temp_dir_field, c.temp_dir_err) = os::mkdir_temp(os::getenv("GOTMPDIR"), pattern)
        if c.temp_dir_err == nil {
            c.cleanup(function() {
                {
                    let err = remove_all(c.temp_dir_field)
                    if err != nil {
                        c.errorf("TempDir RemoveAll cleanup: %v", err)
                    }
                }
            })
        }
    }
    if c.temp_dir_err == nil {
        c.temp_dir_seq += 1
    }
    let seq = c.temp_dir_seq
    c.temp_dir_mu.unlock()
    if c.temp_dir_err != nil {
        return ("", c.temp_dir_err)
    }
    let dir = fmt::sprintf("%s%c%03d", c.temp_dir_field, os::PATH_SEPARATOR, seq)
    {
        let err = os::mkdir(dir, 0o777)
        if err != nil {
            return ("", err)
        }
    }
    return (dir, nil)
}

//x:linkname remove_all testing.removeAll
// remove_all is like os.RemoveAll, but retries Windows "Access is denied."
// errors up to an arbitrary timeout.
// Those errors have been known to occur spuriously on at least the
// windows-amd64-2012 builder (https://go.dev/issue/50051), and can only occur
// legitimately if the test leaves behind a temp file that either is still open
// or the test otherwise lacks permission to delete. In the case of legitimate
// failures, a failing test may take a bit longer to fail, but once the test is
// fixed the extra latency will go away.
function remove_all(path: string) -> Error {
    const ARBITRARY_TIMEOUT = 2 * time::SECOND
    let mutable start = time::Time {}
    let mutable next_sleep = 1 * time::MILLISECOND
    loop {
        let err = os::remove_all(path)
        if not is_windows_retryable(err) {
            return err
        }
        if start.is_zero() {
            start = time::now()
        } else {
            {
                let d = time::since(start) + next_sleep
                if d >= ARBITRARY_TIMEOUT {
                    return err
                }
            }
        }
        time::sleep(next_sleep)
        next_sleep += rand::int63n(next_sleep as int64) as time::Duration
    }
}

// Common.setenv calls `os::setenv` and uses Cleanup to
// restore the environment variable to its original value
// after the test.
// Because Setenv affects the whole process, it cannot be used
// in parallel tests or tests with parallel ancestors.
export function (mutable c: &Common).setenv(key: string, value: string) {
    c.check_fuzz_fn("Setenv")
    let (prev_value, ok) = os::lookup_env(key)
    {
        let err = os::setenv(key, value)
        if err != nil {
            c.fatalf("cannot set environment variable: %v", err)
        }
    }
    if ok {
        c.cleanup(function() {
            os::setenv(key, prev_value)
        })
    } else {
        c.cleanup(function() {
            os::unsetenv(key)
        })
    }
}

// Common.chdir calls `os::chdir` and uses Cleanup to restore the current
// working directory to its original value after the test. On Unix, it
// also sets PWD environment variable for the duration of the test.
// Because Chdir affects the whole process, it cannot be used
// in parallel tests or tests with parallel ancestors.
export function (mutable c: &Common).chdir(mutable dir: string) {
    c.check_fuzz_fn("Chdir")
    let (mutable oldwd, mutable err) = os::open(".")
    if err != nil {
        c.fatal(err)
    }
    {
        let err = os::chdir(dir)
        if err != nil {
            c.fatal(err)
        }
    }
    when runtime::GOOS is {
        "windows" | "plan9" => {
        }
        _ => {
            if not filepath::is_abs(dir) {
                (dir, err) = os::getwd()
                if err != nil {
                    c.fatal(err)
                }
            }
            c.setenv("PWD", dir)
        }
    }
    c.cleanup(function() {
        let err = oldwd.chdir()
        oldwd.close()
        if err != nil {
            panic("testing.Chdir: " + err.error())
        }
    })
}

// Common.context returns a context that is canceled just before
// Cleanup-registered functions are called.
// Cleanup functions can wait for any resources
// that shut down on [context.Context.Done] before the test or benchmark completes.
export function (mutable c: &Common).context() -> context::Context {
    c.check_fuzz_fn("Context")
    return c.ctx
}

// Common.attr emits a test attribute associated with this test.
// The key must not contain whitespace.
// The value must not contain newlines or carriage returns.
// The meaning of different attribute keys is left up to
// continuous integration systems and test frameworks.
// Test attributes are emitted immediately in the test log,
// but they are intended to be treated as unordered.
export function (mutable c: &Common).attr(key: string, value: string) {
    if strings::contains_func(key, unicode::is_space) {
        c.errorf("disallowed whitespace in attribute key %q", key)
        return
    }
    if strings::contains_any(value, "\r\n") {
        c.errorf("disallowed newline in attribute value %q", value)
        return
    }
    if c.chatty == nil {
        return
    }
    c.chatty.updatef(c.name_field, "=== ATTR  %s %v %v\n", c.name_field, key, value)
}

// PanicHandling controls the panic handling used by runCleanup.
type PanicHandling = integer

const NORMAL_PANIC: PanicHandling = 0

const RECOVER_AND_RETURN_PANIC: PanicHandling = 1

// Common.run_cleanup is called at the end of the test.
// If ph is recoverAndReturnPanic, it will catch panics, and return the
// recovered value if any.
function (mutable c: &Common).run_cleanup(ph: PanicHandling) -> (mutable panic_val: any) {
    c.cleanup_started.store(true)
    defer c.cleanup_started.store(false)
    if ph == RECOVER_AND_RETURN_PANIC {
        defer function() {
            panic_val = recover()
        }()
    }
    defer function() {
        c.mu.lock()
        let recur = c.cleanups.length() > 0
        c.mu.unlock()
        if recur {
            c.run_cleanup(NORMAL_PANIC)
        }
    }()
    if c.cancel_ctx != nil {
        c.cancel_ctx()
    }
    loop {
        let mutable cleanup: () -> unit = nil
        c.mu.lock()
        if c.cleanups.length() > 0 {
            let last = c.cleanups.length() - 1
            cleanup = c.cleanups[last]
            c.cleanups = c.cleanups[..<last]
        }
        c.mu.unlock()
        if cleanup == nil {
            return nil
        }
        cleanup()
    }
}

// Common.reset_races updates c.parent's count of data race errors (or the global count,
// if c has no parent), and updates c.lastRaceErrors to match.
// Any races that occurred prior to this call to resetRaces will
// not be attributed to c.
function (mutable c: &Common).reset_races() {
    if c.parent == nil {
        c.last_race_errors.store(race::errors() as int64)
    } else {
        c.last_race_errors.store(c.parent.check_races())
    }
}

// Common.check_races checks whether the global count of data race errors has increased
// since c's count was last reset.
// If so, it marks c as having failed due to those races (logging an error for
// the first such race), and updates the race counts for the parents of c so
// that if they are currently suspended (such as in a call to T.Run) they will
// not log separate errors for the race(s).
// Note that multiple tests may be marked as failed due to the same race if they
// are executing in parallel.
function (mutable c: &Common).check_races() -> int64 {
    let mutable race_errors: int64 = 0
    race_errors = race::errors() as int64
    loop {
        let last = c.last_race_errors.load()
        if race_errors <= last {
            return race_errors
        }
        if c.last_race_errors.compare_and_swap(last, race_errors) {
            break
        }
    }
    if c.race_error_logged.compare_and_swap(false, true) {
        c.errorf("race detected during execution of test")
    }
    let mutable parent = c.parent
    while parent != nil {
        loop {
            let last = parent.last_race_errors.load()
            if race_errors <= last {
                return race_errors
            }
            if parent.last_race_errors.compare_and_swap(last, race_errors) {
                break
            }
        }
        parent = parent.parent
    }
    return race_errors
}

//x:linkname caller_name testing.callerName
// caller_name gives the function name (qualified with a package path)
// for the caller after skip frames (where 0 means the current function).
function caller_name(skip: integer) -> string {
    let pc: [uintptr; 1] = ([uintptr; 1])::zero()
    let n = runtime::callers(skip + 2, pc[..])
    if n == 0 {
        panic("testing: zero callers found")
    }
    return pc_to_name(pc[0])
}

//x:linkname pc_to_name testing.pcToName
function pc_to_name(pc: uintptr) -> string {
    let pcs: [uintptr] = [pc]
    let mutable frames = runtime::callers_frames(pcs)
    let (frame, _) = frames.next()
    return frame.function
}

const PARALLEL_CONFLICT_inner = "testing: test using t.Setenv, t.Chdir, or cryptotest.SetGlobalRandom can not use t.Parallel"

// T.parallel signals that this test is to be run in parallel with (and only with)
// other parallel tests, and pauses until all non-parallel tests have finished.
// When a test is run multiple times due to use of -test.count or -test.cpu,
// multiple instances of a single test never run in parallel with each other.
export function (mutable t: &T).parallel() {
    if t.common.is_parallel {
        panic("testing: t.Parallel called multiple times")
    }
    if t.common.is_synctest {
        panic("testing: t.Parallel called inside synctest bubble")
    }
    if t.deny_parallel {
        panic(PARALLEL_CONFLICT_inner)
    }
    if t.common.parent.barrier == nil {
        return
    }
    t.common.is_parallel = true
    t.common.duration += high_precision_time_since(t.common.start)
    t.common.parent.sub = t.common.parent.sub.appending(t)
    t.common.check_races()
    if t.common.chatty != nil {
        t.common.chatty.updatef(t.common.name_field, "=== PAUSE %s\n", t.common.name_field)
    }
    running.delete(t.common.name_field)
    t.common.signal.send(true)
    t.common.parent.barrier.receive()
    t.tstate.wait_parallel()
    parallel_start.add(1)
    if t.common.chatty != nil {
        t.common.chatty.updatef(t.common.name_field, "=== CONT  %s\n", t.common.name_field)
    }
    running.store(t.common.name_field, high_precision_time_now_inner())
    t.common.start = high_precision_time_now_inner()
    t.common.last_race_errors.store(race::errors() as int64)
}

// check_parallel is called by [testing/cryptotest.SetGlobalRandom].
//x:linkname check_parallel testing.checkParallel
function check_parallel(mutable t: &T) {
    t.check_parallel()
}

function (mutable t: &T).check_parallel() {
    {
        let mutable c = &t.common
        while c != nil {
            if c.is_parallel {
                panic(PARALLEL_CONFLICT_inner)
            }
            c = c.parent
        }
    }
    t.deny_parallel = true
}

// T.setenv calls os.Setenv(key, value) and uses Cleanup to
// restore the environment variable to its original value
// after the test.
// Because Setenv affects the whole process, it cannot be used
// in parallel tests or tests with parallel ancestors.
export function (mutable t: &T).setenv(key: string, value: string) {
    t.check_parallel()
    t.common.setenv(key, value)
}

// T.chdir calls `os::chdir` and uses Cleanup to restore the current
// working directory to its original value after the test. On Unix, it
// also sets PWD environment variable for the duration of the test.
// Because Chdir affects the whole process, it cannot be used
// in parallel tests or tests with parallel ancestors.
export function (mutable t: &T).chdir(dir: string) {
    t.check_parallel()
    t.common.chdir(dir)
}

// InternalTest is an internal type but exported because it is cross-package;
// it is part of the implementation of the "go test" command.
export struct InternalTest {
    export name: string,
    export f: (&T) -> unit,
}

//x:linkname err_nil_panic_or_goexit testing.errNilPanicOrGoexit
let err_nil_panic_or_goexit = errors::new("test executed panic(nil) or runtime.Goexit")

//x:linkname t_runner testing.tRunner
function t_runner(mutable t: &T, fn: (&T) -> unit) {
    t.common.runner = caller_name(0)
    defer function() {
        t.common.check_races()
        let mutable err = recover()
        let mutable signal = true
        t.common.mu.r_lock()
        let mutable finished = t.common.finished
        t.common.mu.r_unlock()
        if not finished and err == nil {
            err = err_nil_panic_or_goexit
            {
                let mutable p = t.common.parent
                while p != nil {
                    p.mu.r_lock()
                    finished = p.finished
                    p.mu.r_unlock()
                    if finished {
                        if not t.common.is_parallel {
                            t.common.errorf("%v: subtest may have called FailNow on a parent test", err)
                            err = nil
                        }
                        signal = false
                        break
                    }
                    p = p.parent
                }
            }
        }
        if err != nil and t.tstate.is_fuzzing {
            let mutable prefix = "panic: "
            if err == err_nil_panic_or_goexit {
                prefix = ""
            }
            t.common.errorf("%s%s\n%s\n", prefix, err, debug::stack() as string)
            t.common.mu.lock()
            t.common.finished = true
            t.common.mu.unlock()
            err = nil
        }
        let mutable did_panic = false
        defer function() {
            if did_panic {
                return
            }
            if err != nil {
                panic(err)
            }
            running.delete(t.common.name_field)
            if t.common.is_parallel {
                parallel_stop.add(1)
            }
            t.common.signal.send(signal)
        }()
        let do_panic = function(err: any) {
            t.common.fail()
            {
                let r = t.common.run_cleanup(RECOVER_AND_RETURN_PANIC)
                if r != nil {
                    t.common.logf("cleanup panicked with %v", r)
                }
            }
            {
                let mutable root = &t.common
                while not root.is_synctest and root.parent != nil {
                    root.mu.lock()
                    root.duration += high_precision_time_since(root.start)
                    let d = root.duration
                    root.mu.unlock()
                    root.flush_partial()
                    root.flush_to_parent(root.name_field, "--- FAIL: %s (%s)\n", root.name_field, fmt_duration(d))
                    {
                        let r = root.parent.run_cleanup(RECOVER_AND_RETURN_PANIC)
                        if r != nil {
                            fmt::fprintf(root.parent.w, "cleanup panicked with %v", r)
                        }
                    }
                    root = root.parent
                }
            }
            did_panic = true
            panic(err)
        }
        if err != nil {
            do_panic(err)
        }
        t.common.duration += high_precision_time_since(t.common.start)
        if t.common.sub.length() > 0 {
            t.tstate.release()
            running.delete(t.common.name_field)
            t.common.barrier.close()
            for sub in t.common.sub {
                sub.common.signal.receive()
            }
            let cleanup_start = high_precision_time_now_inner()
            running.store(t.common.name_field, cleanup_start)
            let err = t.common.run_cleanup(RECOVER_AND_RETURN_PANIC)
            t.common.duration += high_precision_time_since(cleanup_start)
            if err != nil {
                do_panic(err)
            }
            t.common.check_races()
            if not t.common.is_parallel {
                t.tstate.wait_parallel()
            }
        } else if t.common.is_parallel {
            t.tstate.release()
        }
        {
            let mutable root = &t.common
            while root.parent != nil {
                root.flush_partial()
                root = root.parent
            }
        }
        if t.common.failed() {
            num_failed.add(1)
        }
        t.report()
        t.common.done = true
        if t.common.parent != nil and not t.common.has_sub.load() {
            t.common.set_ran()
        }
    }()
    defer function() {
        if t.common.sub.length() == 0 {
            t.common.run_cleanup(NORMAL_PANIC)
        }
    }()
    t.common.start = high_precision_time_now_inner()
    t.common.reset_races()
    fn(t)
    t.common.mu.lock()
    t.common.finished = true
    t.common.mu.unlock()
}

// T.run runs f as a subtest of t called name. It runs f in a separate task
// and blocks until f returns or calls t.Parallel to become a parallel test.
// Run reports whether f succeeded (or at least did not fail before calling t.Parallel).
// Run may be called simultaneously from multiple tasks, but all such calls
// must return before the outer test function for t returns.
export function (mutable t: &T).run(name: string, f: (&T) -> unit) -> boolean {
    if t.common.is_synctest {
        panic("testing: t.Run called inside synctest bubble")
    }
    if t.common.cleanup_started.load() {
        panic("testing: t.Run called during t.Cleanup")
    }
    t.common.has_sub.store(true)
    let (test_name, ok, _) = t.tstate.match.full_name(&t.common, name)
    if not ok or should_fail_fast() {
        return true
    }
    let pc: [uintptr; MAX_STACK_LEN] = ([uintptr; 50])::zero()
    let n = runtime::callers(2, pc[..])
    let (ctx, cancel_ctx) = context::with_cancel(context::background())
    t = &T { common: Common {
        barrier: Channel<boolean>::new(),
        signal: Channel<boolean>::new(1),
        name_field: test_name,
        module_path: t.common.module_path,
        import_path: t.common.import_path,
        parent: &t.common,
        level: t.common.level + 1,
        creator: pc[..<n],
        chatty: t.common.chatty,
        ctx: ctx,
        cancel_ctx: cancel_ctx,
    }, tstate: t.tstate }
    t.common.w = Indenter { c: &t.common }
    t.common.set_output_writer()
    if t.common.chatty != nil {
        t.common.chatty.updatef(t.common.name_field, "=== RUN   %s\n", t.common.name_field)
    }
    running.store(t.common.name_field, high_precision_time_now_inner())
    concurrently { t_runner(t, f) }
    if not (t.common.signal.receive()) {
        runtime::goexit()
    }
    if t.common.chatty != nil and t.common.chatty.json {
        t.common.chatty.updatef(t.common.parent.name_field, "=== NAME  %s\n", t.common.parent.name_field)
    }
    return not t.common.failed_field
}

// testing_synctest_test runs f within a synctest bubble.
// It is called by synctest.Test, from within an already-created bubble.
//x:linkname testing_synctest_test testing/synctest.testingSynctestTest
function testing_synctest_test(mutable t: &T, f: (&T) -> unit) -> boolean {
    if t.common.cleanup_started.load() {
        panic("testing: synctest.Run called during t.Cleanup")
    }
    let pc: [uintptr; MAX_STACK_LEN] = ([uintptr; 50])::zero()
    let n = runtime::callers(2, pc[..])
    let (ctx, cancel_ctx) = context::with_cancel(context::background())
    let t2 = &T { common: Common {
        barrier: Channel<boolean>::new(),
        signal: Channel<boolean>::new(1),
        name_field: t.common.name_field,
        parent: &t.common,
        level: t.common.level + 1,
        creator: pc[..<n],
        chatty: t.common.chatty,
        ctx: ctx,
        cancel_ctx: cancel_ctx,
        is_synctest: true,
    }, tstate: t.tstate }
    concurrently { t_runner(t2, f) }
    if not (t2.common.signal.receive()) {
        runtime::goexit()
    }
    return not t2.common.failed_field
}

// T.deadline reports the time at which the test binary will have
// exceeded the timeout specified by the -timeout flag.
// The ok result is false if the -timeout flag indicates “no timeout” (0).
export function (t: &T).deadline() -> (time::Time, boolean) {
    let mutable deadline = time::Time {}
    if t.common.is_synctest {
        panic("testing: t.Deadline called inside synctest bubble")
    }
    deadline = t.tstate.deadline
    return (deadline, not deadline.is_zero())
}

// TestState holds all fields that are common to all tests. This includes
// synchronization primitives to run at most *parallel tests.
struct TestState {
    match: &Matcher,
    deadline: time::Time,
    is_fuzzing: boolean,
    mu: sync::Mutex,
    start_parallel: Channel<boolean>,
    running: integer,
    num_waiting: integer,
    max_parallel: integer,
}

//x:linkname new_test_state testing.newTestState
function new_test_state(max_parallel: integer, m: &Matcher) -> &TestState {
    return &TestState { match: m, start_parallel: Channel<boolean>::new(), max_parallel: max_parallel, running: 1 }
}

function (mutable s: &TestState).wait_parallel() {
    s.mu.lock()
    if s.running < s.max_parallel {
        s.running += 1
        s.mu.unlock()
        return
    }
    s.num_waiting += 1
    s.mu.unlock()
    s.start_parallel.receive()
}

function (mutable s: &TestState).release() {
    s.mu.lock()
    if s.num_waiting == 0 {
        s.running -= 1
        s.mu.unlock()
        return
    }
    s.num_waiting -= 1
    s.mu.unlock()
    s.start_parallel.send(true)
}

//x:linkname err_main testing.errMain
// No one should be using func Main anymore.
// See the doc comment on func Main and use MainStart instead.
let err_main = errors::new("testing: unexpected use of func Main")

type MatchStringOnly = (string, string) -> (boolean, Error)

export function (f: MatchStringOnly).match_string(pat: string, str: string) -> (boolean, Error) {
    return f(pat, str)
}

export function (f: MatchStringOnly).start_cpu_profile(w: io::Writer) -> Error {
    return err_main
}

export function (f: MatchStringOnly).stop_cpu_profile() {
}

export function (f: MatchStringOnly).write_profile_to(_: string, _: io::Writer, _: integer) -> Error {
    return err_main
}

export function (f: MatchStringOnly).module_path() -> string {
    return ""
}

export function (f: MatchStringOnly).import_path() -> string {
    return ""
}

export function (f: MatchStringOnly).start_test_log(_: io::Writer) {
}

export function (f: MatchStringOnly).stop_test_log() -> Error {
    return err_main
}

export function (f: MatchStringOnly).set_panic_on_exit0(_: boolean) {
}

export function (f: MatchStringOnly).coordinate_fuzzing(_: time::Duration, _: int64, _: time::Duration, _: int64, _: integer, _: [CorpusEntry], _: [reflect::Type], _: string, _: string) -> Error {
    return err_main
}

export function (f: MatchStringOnly).run_fuzz_worker(_: (CorpusEntry) -> Error) -> Error {
    return err_main
}

export function (f: MatchStringOnly).read_corpus(_: string, _: [reflect::Type]) -> ([CorpusEntry], Error) {
    return (nil, err_main)
}

export function (f: MatchStringOnly).check_corpus(_: [any], _: [reflect::Type]) -> Error {
    return nil
}

export function (f: MatchStringOnly).reset_coverage() {
}

export function (f: MatchStringOnly).snapshot_coverage() {
}

export function (f: MatchStringOnly).init_runtime_coverage() -> (string, (string, string) -> (string, Error), () -> float) {
    let mode: string = ""
    let tear_down: (string, string) -> (string, Error) = nil
    let snapcov: () -> float = nil
    return (mode, tear_down, snapcov)
}

// main is an internal function, part of the implementation of the "go test" command.
// It was exported because it is cross-package and predates "internal" packages.
// It is no longer used by "go test" but preserved, as much as possible, for other
// systems that simulate "go test" using Main, but Main sometimes cannot be updated as
// new functionality is added to the testing package.
// Systems simulating "go test" should be updated to use `main_start`.
export function main(match_string: (string, string) -> (boolean, Error), tests: [InternalTest], benchmarks: [InternalBenchmark], examples: [InternalExample]) {
    os::exit(main_start(match_string as MatchStringOnly, tests, benchmarks, nil, examples).run())
}

// M is a type passed to a TestMain function to run the actual tests.
export struct M {
    deps: TestDeps,
    tests: [InternalTest],
    benchmarks: [InternalBenchmark],
    fuzz_targets: [InternalFuzzTarget],
    examples: [InternalExample],
    timer: &time::Timer,
    after_once: sync::Once,
    num_run: integer,
    exit_code: integer,
}

// TestDeps is an internal interface of functionality that is
// passed into this package by a test's generated main package.
// The canonical implementation of this interface is
// testing/internal/testdeps's TestDeps.
interface TestDeps {
    function import_path() -> string
    function module_path() -> string
    function match_string(pat: string, str: string) -> (boolean, Error)
    function set_panic_on_exit0(_: boolean)
    function start_cpu_profile(_: io::Writer) -> Error
    function stop_cpu_profile()
    function start_test_log(_: io::Writer)
    function stop_test_log() -> Error
    function write_profile_to(_: string, _: io::Writer, _: integer) -> Error
    function coordinate_fuzzing(_: time::Duration, _: int64, _: time::Duration, _: int64, _: integer, _: [CorpusEntry], _: [reflect::Type], _: string, _: string) -> Error
    function run_fuzz_worker(_: (CorpusEntry) -> Error) -> Error
    function read_corpus(_: string, _: [reflect::Type]) -> ([CorpusEntry], Error)
    function check_corpus(_: [any], _: [reflect::Type]) -> Error
    function reset_coverage()
    function snapshot_coverage()
    function init_runtime_coverage() -> (string, (string, string) -> (string, Error), () -> float)
}

//x:linkname main_start testing.MainStart
// main_start is meant for use by tests generated by 'go test'.
// It is not meant to be called directly and is not subject to the Go 1 compatibility document.
// It may change signature from release to release.
export function main_start(deps: TestDeps, tests: [InternalTest], benchmarks: [InternalBenchmark], fuzz_targets: [InternalFuzzTarget], examples: [InternalExample]) -> &M {
    register_cover_inner(deps.init_runtime_coverage())
    init()
    return &M { deps: deps, tests: tests, benchmarks: benchmarks, fuzz_targets: fuzz_targets, examples: examples }
}

//x:linkname testing_testing testing.testingTesting
let mutable testing_testing: boolean

//x:linkname real_stderr testing.realStderr
let mutable real_stderr: &os::File

// M.run runs the tests. It returns an exit code to pass to os.Exit.
// The exit code is zero when all tests pass, and non-zero for any kind
// of failure. For machine readable test results, parse the output of
// 'go test -json'.
export function (mutable m: &M).run() -> (mutable code: integer) {
    defer function() {
        code = m.exit_code
    }()
    m.num_run += 1
    if not flag::parsed() {
        flag::parse()
    }
    if chatty.json {
        real_stderr = os::stderr
        os::stderr = os::stdout
    }
    if *parallel < 1 {
        fmt::fprintln(os::stderr, "testing: -parallel can only be given a positive integer")
        flag::usage()
        m.exit_code = 2
        return
    }
    if *match_fuzz != "" and *fuzz_cache_dir == "" {
        fmt::fprintln(os::stderr, "testing: -test.fuzzcachedir must be set if -test.fuzz is set")
        flag::usage()
        m.exit_code = 2
        return
    }
    if *match_list != "" {
        list_tests(m.deps.match_string, m.tests, m.benchmarks, m.fuzz_targets, m.examples)
        m.exit_code = 0
        return
    }
    if *shuffle != "off" {
        let mutable n: int64 = 0
        let mutable err: Error = nil
        if *shuffle == "on" {
            n = time::now().unix_nano()
        } else {
            (n, err) = strconv::parse_int(*shuffle, 10, 64)
            if err != nil {
                fmt::fprintln(os::stderr, "testing: -shuffle should be \"off\", \"on\", or a valid integer:", err)
                m.exit_code = 2
                return
            }
        }
        fmt::println("-test.shuffle", n)
        let mutable rng = rand::new(rand::new_source(n))
        rng.shuffle(m.tests.length(), function(i: integer, j: integer) {
            (m.tests[i], m.tests[j]) = (m.tests[j], m.tests[i])
        })
        rng.shuffle(m.benchmarks.length(), function(i: integer, j: integer) {
            (m.benchmarks[i], m.benchmarks[j]) = (m.benchmarks[j], m.benchmarks[i])
        })
    }
    parse_cpu_list()
    m.before()
    defer m.after()
    if not (*is_fuzz_worker) {
        let deadline = m.start_alarm()
        have_examples = m.examples.length() > 0
        let (test_ran, mutable test_ok) = run_tests_inner(m.deps.module_path(), m.deps.import_path(), m.deps.match_string, m.tests, deadline)
        let (fuzz_targets_ran, fuzz_targets_ok) = run_fuzz_tests(m.deps, m.fuzz_targets, deadline)
        let (example_ran, example_ok) = run_examples_inner(m.deps.match_string, m.examples)
        m.stop_alarm()
        if not test_ran and not example_ran and not fuzz_targets_ran and *match_benchmarks == "" and *match_fuzz == "" {
            fmt::fprintln(os::stderr, "testing: warning: no tests to run")
            if testing_testing and *match != "^$" {
                fmt::print(chatty.prefix(), "FAIL: package testing must run tests\n")
                test_ok = false
            }
        }
        let mutable any_failed = not test_ok or not example_ok or not fuzz_targets_ok or not run_benchmarks_inner(m.deps.import_path(), m.deps.match_string, m.benchmarks)
        if not any_failed and race::errors() > 0 {
            fmt::print(chatty.prefix(), "testing: race detected outside of test execution\n")
            any_failed = true
        }
        if any_failed {
            fmt::print(chatty.prefix(), "FAIL\n")
            m.exit_code = 1
            return
        }
    }
    let fuzzing_ok = run_fuzzing(m.deps, m.fuzz_targets)
    if not fuzzing_ok {
        fmt::print(chatty.prefix(), "FAIL\n")
        if *is_fuzz_worker {
            m.exit_code = FUZZ_WORKER_EXIT_CODE
        } else {
            m.exit_code = 1
        }
        return
    }
    m.exit_code = 0
    if not (*is_fuzz_worker) {
        fmt::print(chatty.prefix(), "PASS\n")
    }
    return
}

function (mutable t: &T).report() {
    if t.common.parent == nil {
        return
    }
    if t.common.is_synctest {
        return
    }
    let dstr = fmt_duration(t.common.duration)
    let format = "--- %s: %s (%s)\n"
    if t.common.failed() {
        t.common.flush_to_parent(t.common.name_field, format, "FAIL", t.common.name_field, dstr)
    } else if t.common.chatty != nil {
        if t.common.skipped() {
            t.common.flush_to_parent(t.common.name_field, format, "SKIP", t.common.name_field, dstr)
        } else {
            t.common.flush_to_parent(t.common.name_field, format, "PASS", t.common.name_field, dstr)
        }
    }
}

//x:linkname list_tests testing.listTests
function list_tests(match_string: (string, string) -> (boolean, Error), tests: [InternalTest], benchmarks: [InternalBenchmark], fuzz_targets: [InternalFuzzTarget], examples: [InternalExample]) {
    {
        let (_, err) = match_string(*match_list, "non-empty")
        if err != nil {
            fmt::fprintf(os::stderr, "testing: invalid regexp in -test.list (%q): %s\n", *match_list, err)
            os::exit(1)
        }
    }
    for test in tests {
        {
            let (ok, _) = match_string(*match_list, test.name)
            if ok {
                fmt::println(test.name)
            }
        }
    }
    for bench in benchmarks {
        {
            let (ok, _) = match_string(*match_list, bench.name)
            if ok {
                fmt::println(bench.name)
            }
        }
    }
    for fuzz_target in fuzz_targets {
        {
            let (ok, _) = match_string(*match_list, fuzz_target.name)
            if ok {
                fmt::println(fuzz_target.name)
            }
        }
    }
    for example in examples {
        {
            let (ok, _) = match_string(*match_list, example.name)
            if ok {
                fmt::println(example.name)
            }
        }
    }
}

//x:linkname run_tests testing.RunTests
// run_tests is an internal function but exported because it is cross-package;
// it is part of the implementation of the "go test" command.
export function run_tests(match_string: (string, string) -> (boolean, Error), tests: [InternalTest]) -> boolean {
    let mutable ok: boolean = false
    let mutable deadline = time::Time {}
    if *timeout > 0 {
        deadline = time::now().add(*timeout)
    }
    let (ran, _re_1_1) = run_tests_inner("", "", match_string, tests, deadline)
    ok = _re_1_1
    if not ran and not have_examples {
        fmt::fprintln(os::stderr, "testing: warning: no tests to run")
    }
    return ok
}

//x:linkname run_tests_inner testing.runTests
function run_tests_inner(module_path: string, import_path: string, match_string: (string, string) -> (boolean, Error), tests: [InternalTest], deadline: time::Time) -> (boolean, boolean) {
    let mutable ran: boolean = false
    let mutable ok: boolean = false
    ok = true
    for procs in cpu_list {
        runtime::gomaxprocs(procs)
        {
            let mutable i = 0 as uint
            while i < *count {
                if should_fail_fast() {
                    break
                }
                if i > 0 and not ran {
                    break
                }
                let (ctx, cancel_ctx) = context::with_cancel(context::background())
                let mutable tstate = new_test_state(*parallel, new_matcher(match_string, *match, "-test.run", *skip))
                tstate.deadline = deadline
                let mutable t = &T { common: Common {
                    signal: Channel<boolean>::new(1),
                    barrier: Channel<boolean>::new(),
                    w: os::stdout,
                    ctx: ctx,
                    cancel_ctx: cancel_ctx,
                    module_path: module_path,
                    import_path: import_path,
                }, tstate: tstate }
                if verbose() {
                    t.common.chatty = new_chatty_printer(t.common.w)
                }
                t_runner(t, function(mutable t: &T) {
                    for test in tests {
                        t.run(test.name, test.f)
                    }
                })
                wait race {
                    t.common.signal.receive() => {
                    }
                    _ => {
                        panic("internal error: tRunner exited without sending on t.signal")
                    }
                }
                ok = ok and not t.common.failed()
                ran = ran or t.common.ran
                i += 1
            }
        }
    }
    return (ran, ok)
}

// M.before runs before all testing.
function (m: &M).before() {
    if *mem_profile_rate > 0 {
        runtime::mem_profile_rate = *mem_profile_rate
    }
    if *cpu_profile != "" {
        let (mutable f, err) = os::create(to_output_dir(*cpu_profile))
        if err != nil {
            fmt::fprintf(os::stderr, "testing: %s\n", err)
            return
        }
        {
            let err = m.deps.start_cpu_profile(f)
            if err != nil {
                fmt::fprintf(os::stderr, "testing: can't start cpu profile: %s\n", err)
                f.close()
                return
            }
        }
    }
    if *trace_file != "" {
        let (mutable f, err) = os::create(to_output_dir(*trace_file))
        if err != nil {
            fmt::fprintf(os::stderr, "testing: %s\n", err)
            return
        }
        {
            let err = trace::start(f)
            if err != nil {
                fmt::fprintf(os::stderr, "testing: can't start tracing: %s\n", err)
                f.close()
                return
            }
        }
    }
    if *block_profile != "" and *block_profile_rate >= 0 {
        runtime::set_block_profile_rate(*block_profile_rate)
    }
    if *mutex_profile != "" and *mutex_profile_fraction >= 0 {
        runtime::set_mutex_profile_fraction(*mutex_profile_fraction)
    }
    if *cover_profile != "" and cover_mode() == "" {
        fmt::fprintf(os::stderr, "testing: cannot use -test.coverprofile because test binary was not built with coverage enabled\n")
        os::exit(2)
    }
    if *gocoverdir != "" and cover_mode() == "" {
        fmt::fprintf(os::stderr, "testing: cannot use -test.gocoverdir because test binary was not built with coverage enabled\n")
        os::exit(2)
    }
    if *artifacts {
        let mutable err: Error = nil
        (artifact_dir, err) = filepath::abs(to_output_dir("_artifacts"))
        if err != nil {
            fmt::fprintf(os::stderr, "testing: cannot make -test.outputdir absolute: %v\n", err)
            os::exit(2)
        }
        {
            let err = os::mkdir(artifact_dir, 0o777)
            if err != nil and not errors::is(err, os::err_exist) {
                fmt::fprintf(os::stderr, "testing: %v\n", err)
                os::exit(2)
            }
        }
    }
    if *testlog != "" {
        let mutable f: &os::File = nil
        let mutable err: Error = nil
        if m.num_run == 1 {
            (f, err) = os::create(*testlog)
        } else {
            (f, err) = os::open_file(*testlog, os::O_WRONLY, 0)
            if err == nil {
                f.seek(0, io::SEEK_END)
            }
        }
        if err != nil {
            fmt::fprintf(os::stderr, "testing: %s\n", err)
            os::exit(2)
        }
        m.deps.start_test_log(f)
        testlog_file = f
    }
    if *panic_on_exit0 {
        m.deps.set_panic_on_exit0(true)
    }
}

// M.after runs after all testing.
function (mutable m: &M).after() {
    m.after_once.do(function() {
        m.write_profiles()
    })
    if *panic_on_exit0 {
        m.deps.set_panic_on_exit0(false)
    }
}

function (m: &M).write_profiles() {
    if *testlog != "" {
        {
            let err = m.deps.stop_test_log()
            if err != nil {
                fmt::fprintf(os::stderr, "testing: can't write %s: %s\n", *testlog, err)
                os::exit(2)
            }
        }
        {
            let err = testlog_file.close()
            if err != nil {
                fmt::fprintf(os::stderr, "testing: can't write %s: %s\n", *testlog, err)
                os::exit(2)
            }
        }
    }
    if *cpu_profile != "" {
        m.deps.stop_cpu_profile()
    }
    if *trace_file != "" {
        trace::stop()
    }
    if *mem_profile != "" {
        let (mutable f, mutable err) = os::create(to_output_dir(*mem_profile))
        if err != nil {
            fmt::fprintf(os::stderr, "testing: %s\n", err)
            os::exit(2)
        }
        runtime::gc()
        {
            err = m.deps.write_profile_to("allocs", f, 0)
            if err != nil {
                fmt::fprintf(os::stderr, "testing: can't write %s: %s\n", *mem_profile, err)
                os::exit(2)
            }
        }
        f.close()
    }
    if *block_profile != "" and *block_profile_rate >= 0 {
        let (mutable f, mutable err) = os::create(to_output_dir(*block_profile))
        if err != nil {
            fmt::fprintf(os::stderr, "testing: %s\n", err)
            os::exit(2)
        }
        {
            err = m.deps.write_profile_to("block", f, 0)
            if err != nil {
                fmt::fprintf(os::stderr, "testing: can't write %s: %s\n", *block_profile, err)
                os::exit(2)
            }
        }
        f.close()
    }
    if *mutex_profile != "" and *mutex_profile_fraction >= 0 {
        let (mutable f, mutable err) = os::create(to_output_dir(*mutex_profile))
        if err != nil {
            fmt::fprintf(os::stderr, "testing: %s\n", err)
            os::exit(2)
        }
        {
            err = m.deps.write_profile_to("mutex", f, 0)
            if err != nil {
                fmt::fprintf(os::stderr, "testing: can't write %s: %s\n", *mutex_profile, err)
                os::exit(2)
            }
        }
        f.close()
    }
    if cover_mode() != "" {
        cover_report()
    }
}

//x:linkname to_output_dir testing.toOutputDir
// to_output_dir returns the file name relocated, if required, to outputDir.
// Simple implementation to avoid pulling in path/filepath.
function to_output_dir(path: string) -> string {
    if *output_dir == "" or path == "" {
        return path
    }
    if runtime::GOOS == "windows" and path.length() >= 2 {
        let letter = path[0]
        let colon = path[1]
        if (('a' <= letter and letter <= 'z') or ('A' <= letter and letter <= 'Z')) and colon == ':' {
            return path
        }
    }
    if os::is_path_separator(path[0]) {
        return path
    }
    return fmt::sprintf("%s%c%s", *output_dir, os::PATH_SEPARATOR, path)
}

// M.start_alarm starts an alarm if requested.
function (mutable m: &M).start_alarm() -> time::Time {
    if *timeout <= 0 {
        return time::Time {}
    }
    let deadline = time::now().add(*timeout)
    m.timer = time::after_func(*timeout, function() {
        m.after()
        debug::set_traceback("all")
        let mutable extra = ""
        {
            let list = running_list()
            if list.length() > 0 {
                let mutable b = strings::Builder {}
                b.write_string("\nrunning tests:")
                for name in list {
                    b.write_string("\n\t")
                    b.write_string(name)
                }
                extra = b.string()
            }
        }
        panic(fmt::sprintf("test timed out after %v%s", *timeout, extra))
    })
    return deadline
}

//x:linkname running_list testing.runningList
// running_list returns the list of running tests.
function running_list() -> [string] {
    let mutable list: [string] = nil
    running.range(function(k: any, v: any) -> boolean {
        list = list.appending(fmt::sprintf("%s (%v)", assert_as<string>(k), high_precision_time_since(assert_as<HighPrecisionTime_inner>(v)).round(time::SECOND)))
        return true
    })
    slices::sort(list)
    return list
}

// M.stop_alarm turns off the alarm.
function (mutable m: &M).stop_alarm() {
    if *timeout > 0 {
        m.timer.stop()
    }
}

//x:linkname parse_cpu_list testing.parseCpuList
function parse_cpu_list() {
    for val in strings::split_seq(*cpu_list_str, ",") {
        val = strings::trim_space(val)
        if val == "" {
            continue
        }
        let (cpu, err) = strconv::atoi(val)
        if err != nil or cpu <= 0 {
            fmt::fprintf(os::stderr, "testing: invalid value %q for -test.cpu\n", val)
            os::exit(1)
        }
        cpu_list = cpu_list.appending(cpu)
    }
    if cpu_list == nil {
        cpu_list = cpu_list.appending(runtime::gomaxprocs(-1))
    }
}

//x:linkname should_fail_fast testing.shouldFailFast
function should_fail_fast() -> boolean {
    return *fail_fast and num_failed.load() > 0
}
