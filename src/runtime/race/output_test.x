// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build race

// Translated from go1.27.5 src/runtime/race/output_test.go
module race_test

import fmt
import internal.testenv
import os
import os.exec
import path.filepath
import regexp
import runtime
import strings
import testing
import unsafe as _

//go:linkname test_output runtime/race.TestOutput
export function test_output(mutable t: &testing::T) {
    let pkgdir = t.temp_dir()
    let (out, err) = exec::command(testenv::go_tool_path(t), "install", "-race", "-pkgdir=" + pkgdir, "testing").combined_output()
    if err != nil {
        t.fatalf("go install -race: %v\n%s", err, out)
    }
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            if test.goos != "" and test.goos != runtime::GOOS {
                t.skipf("runs only on %v", test.goos)
            }
            let dir = t.temp_dir()
            let mutable source = "main.go"
            if test.run == "test" {
                source = "main_test.go"
            }
            let src = filepath::join(dir, source)
            let (mutable f, mutable err) = os::create(src)
            if err != nil {
                t.fatalf("failed to create file: %v", err)
            }
            (_, err) = f.write_string(test.source)
            if err != nil {
                f.close()
                t.fatalf("failed to write: %v", err)
            }
            {
                let err = f.close()
                if err != nil {
                    t.fatalf("failed to close file: %v", err)
                }
            }
            let mutable cmd = exec::command(testenv::go_tool_path(t), test.run, "-race", "-pkgdir=" + pkgdir, src)
            for env in os::environ() {
                if strings::has_prefix(env, "GODEBUG=") or strings::has_prefix(env, "GOMAXPROCS=") or strings::has_prefix(env, "GORACE=") {
                    continue
                }
                cmd.env = cmd.env.appending(env)
            }
            cmd.env = cmd.env.appending_all(["GOMAXPROCS=1", "GORACE=" + test.gorace])
            let (got, _) = cmd.combined_output()
            let mutable matched = false
            for re in test.re {
                if regexp::must_compile(re).match_string(got as string) {
                    matched = true
                    break
                }
            }
            if not matched {
                let mutable exp = fmt::sprintf("expect:\n%v\n", test.re[0])
                if test.re.length() > 1 {
                    exp = fmt::sprintf("expected one of %d patterns:\n", test.re.length())
                    for (k, re) in test.re {
                        exp += fmt::sprintf("pattern %d:\n%v\n", k, re)
                    }
                }
                t.fatalf("failed test case: %sgot:\n%s", exp, got)
            }
        })
    }
}

let tests: [struct { name: string, run: string, goos: string, gorace: string, source: string, re: [string] }] = [struct { name: string, run: string, goos: string, gorace: string, source: string, re: [string] } {
    name: "simple",
    run: "run",
    goos: "",
    gorace: "atexit_sleep_ms=0",
    source: "\npackage main\nimport \"time\"\nvar xptr *int\nvar donechan chan bool\nfunc main() {\n\tdone := make(chan bool)\n\tx := 0\n\tstartRacer(&x, done)\n\tstore(&x, 43)\n\t<-done\n}\nfunc store(x *int, v int) {\n\t*x = v\n}\nfunc startRacer(x *int, done chan bool) {\n\txptr = x\n\tdonechan = done\n\tgo racer()\n}\nfunc racer() {\n\ttime.Sleep(10*time.Millisecond)\n\tstore(xptr, 42)\n\tdonechan <- true\n}\n",
    re: ["==================\nWARNING: DATA RACE\nWrite at 0x[0-9,a-f]+ by goroutine [0-9]:\n  main\\.store\\(\\)\n      .+/main\\.go:14 \\+0x[0-9,a-f]+\n  main\\.racer\\(\\)\n      .+/main\\.go:23 \\+0x[0-9,a-f]+\n\nPrevious write at 0x[0-9,a-f]+ by main goroutine:\n  main\\.store\\(\\)\n      .+/main\\.go:14 \\+0x[0-9,a-f]+\n  main\\.main\\(\\)\n      .+/main\\.go:10 \\+0x[0-9,a-f]+\n\nGoroutine [0-9] \\(running\\) created at:\n  main\\.startRacer\\(\\)\n      .+/main\\.go:19 \\+0x[0-9,a-f]+\n  main\\.main\\(\\)\n      .+/main\\.go:9 \\+0x[0-9,a-f]+\n==================\nFound 1 data race\\(s\\)\nexit status 66\n", "==================\nWARNING: DATA RACE\nWrite at 0x[0-9,a-f]+ by goroutine [0-9]:\n  main\\.store\\(\\)\n      .+/main\\.go:14 \\+0x[0-9,a-f]+\n  main\\.main\\(\\)\n      .+/main\\.go:10 \\+0x[0-9,a-f]+\n\nPrevious write at 0x[0-9,a-f]+ by main goroutine:\n  main\\.store\\(\\)\n      .+/main\\.go:14 \\+0x[0-9,a-f]+\n  main\\.racer\\(\\)\n      .+/main\\.go:23 \\+0x[0-9,a-f]+\n\nGoroutine [0-9] \\(running\\) created at:\n  main\\.startRacer\\(\\)\n      .+/main\\.go:19 \\+0x[0-9,a-f]+\n  main\\.main\\(\\)\n      .+/main\\.go:9 \\+0x[0-9,a-f]+\n==================\nFound 1 data race\\(s\\)\nexit status 66\n"],
}, struct { name: string, run: string, goos: string, gorace: string, source: string, re: [string] } {
    name: "exitcode",
    run: "run",
    goos: "",
    gorace: "atexit_sleep_ms=0 exitcode=13",
    source: "\npackage main\nfunc main() {\n\tdone := make(chan bool)\n\tx := 0; _ = x\n\tgo func() {\n\t\tx = 42\n\t\tdone <- true\n\t}()\n\tx = 43\n\t<-done\n}\n",
    re: ["exit status 13"],
}, struct { name: string, run: string, goos: string, gorace: string, source: string, re: [string] } {
    name: "strip_path_prefix",
    run: "run",
    goos: "",
    gorace: "atexit_sleep_ms=0 strip_path_prefix=/main.",
    source: "\npackage main\nfunc main() {\n\tdone := make(chan bool)\n\tx := 0; _ = x\n\tgo func() {\n\t\tx = 42\n\t\tdone <- true\n\t}()\n\tx = 43\n\t<-done\n}\n",
    re: ["\n      go:7 \\+0x[0-9,a-f]+\n"],
}, struct { name: string, run: string, goos: string, gorace: string, source: string, re: [string] } {
    name: "halt_on_error",
    run: "run",
    goos: "",
    gorace: "atexit_sleep_ms=0 halt_on_error=1",
    source: "\npackage main\nfunc main() {\n\tdone := make(chan bool)\n\tx := 0; _ = x\n\tgo func() {\n\t\tx = 42\n\t\tdone <- true\n\t}()\n\tx = 43\n\t<-done\n}\n",
    re: ["\n==================\nexit status 66\n"],
}, struct { name: string, run: string, goos: string, gorace: string, source: string, re: [string] } {
    name: "test_fails_on_race",
    run: "test",
    goos: "",
    gorace: "atexit_sleep_ms=0",
    source: "\npackage main_test\nimport \"testing\"\nfunc TestFail(t *testing.T) {\n\tdone := make(chan bool)\n\tx := 0\n\t_ = x\n\tgo func() {\n\t\tx = 42\n\t\tdone <- true\n\t}()\n\tx = 43\n\t<-done\n\tt.Log(t.Failed())\n}\n",
    re: ["\n==================\n--- FAIL: TestFail \\([0-9.]+s\\)\n.*testing.go:.*: race detected during execution of test\n.*main_test.go:14: true\nFAIL"],
}, struct { name: string, run: string, goos: string, gorace: string, source: string, re: [string] } {
    name: "slicebytetostring_pc",
    run: "run",
    goos: "",
    gorace: "atexit_sleep_ms=0",
    source: "\npackage main\nfunc main() {\n\tdone := make(chan string)\n\tdata := make([]byte, 10)\n\tgo func() {\n\t\tdone <- string(data)\n\t}()\n\tdata[0] = 1\n\t<-done\n}\n",
    re: ["\n  runtime\\.slicebytetostring\\(\\)\n      .*/runtime/string\\.go:.*\n  main\\.main\\.func1\\(\\)\n      .*/main.go:7"],
}, struct { name: string, run: string, goos: string, gorace: string, source: string, re: [string] } {
    name: "midstack_inlining_traceback",
    run: "run",
    goos: "linux",
    gorace: "atexit_sleep_ms=0",
    source: "\npackage main\n\nvar x int\nvar c chan int\nfunc main() {\n\tc = make(chan int)\n\tgo f()\n\tx = 1\n\t<-c\n}\n\nfunc f() {\n\tg(c)\n}\n\nfunc g(c chan int) {\n\th(c)\n}\n\nfunc h(c chan int) {\n\tc <- x\n}\n",
    re: ["==================\nWARNING: DATA RACE\nRead at 0x[0-9,a-f]+ by goroutine [0-9]:\n  main\\.h\\(\\)\n      .+/main\\.go:22 \\+0x[0-9,a-f]+\n  main\\.g\\(\\)\n      .+/main\\.go:18 \\+0x[0-9,a-f]+\n  main\\.f\\(\\)\n      .+/main\\.go:14 \\+0x[0-9,a-f]+\n\nPrevious write at 0x[0-9,a-f]+ by main goroutine:\n  main\\.main\\(\\)\n      .+/main\\.go:9 \\+0x[0-9,a-f]+\n\nGoroutine [0-9] \\(running\\) created at:\n  main\\.main\\(\\)\n      .+/main\\.go:8 \\+0x[0-9,a-f]+\n==================\nFound 1 data race\\(s\\)\nexit status 66\n", "==================\nWARNING: DATA RACE\nWrite at 0x[0-9,a-f]+ by main goroutine:\n  main\\.main\\(\\)\n      .+/main\\.go:9 \\+0x[0-9,a-f]+\n\nPrevious read at 0x[0-9,a-f]+ by goroutine [0-9]:\n  main\\.h\\(\\)\n      .+/main\\.go:22 \\+0x[0-9,a-f]+\n  main\\.g\\(\\)\n      .+/main\\.go:18 \\+0x[0-9,a-f]+\n  main\\.f\\(\\)\n      .+/main\\.go:14 \\+0x[0-9,a-f]+\n\nGoroutine [0-9] \\(running\\) created at:\n  main\\.main\\(\\)\n      .+/main\\.go:8 \\+0x[0-9,a-f]+\n==================\nFound 1 data race\\(s\\)\nexit status 66\n"],
}, struct { name: string, run: string, goos: string, gorace: string, source: string, re: [string] } {
    name: "external_cgo_thread",
    run: "run",
    goos: "linux",
    gorace: "atexit_sleep_ms=0",
    source: "\npackage main\n\n/*\n#include <pthread.h>\ntypedef struct cb {\n        int foo;\n} cb;\nextern void goCallback();\nstatic inline void *threadFunc(void *p) {\n\tgoCallback();\n\treturn 0;\n}\nstatic inline void startThread(cb* c) {\n\tpthread_t th;\n\tpthread_create(&th, 0, threadFunc, 0);\n}\n*/\nimport \"C\"\n\nvar done chan bool\nvar racy int\n\n//export goCallback\nfunc goCallback() {\n\tracy++\n\tdone <- true\n}\n\nfunc main() {\n\tdone = make(chan bool)\n\tvar c C.cb\n\tC.startThread(&c)\n\tracy++\n\t<- done\n}\n",
    re: ["==================\nWARNING: DATA RACE\nRead at 0x[0-9,a-f]+ by main goroutine:\n  main\\.main\\(\\)\n      .*/main\\.go:34 \\+0x[0-9,a-f]+\n\nPrevious write at 0x[0-9,a-f]+ by goroutine [0-9]:\n  main\\.goCallback\\(\\)\n      .*/main\\.go:27 \\+0x[0-9,a-f]+\n  _cgoexp_[0-9a-z]+_goCallback\\(\\)\n      .*_cgo_gotypes\\.go:[0-9]+ \\+0x[0-9,a-f]+\n  _cgoexp_[0-9a-z]+_goCallback\\(\\)\n      <autogenerated>:1 \\+0x[0-9,a-f]+\n\nGoroutine [0-9] \\(running\\) created at:\n  runtime\\.newextram\\(\\)\n      .*/runtime/proc.go:[0-9]+ \\+0x[0-9,a-f]+\n==================", "==================\nWARNING: DATA RACE\nWrite at 0x[0-9,a-f]+ by goroutine [0-9]:\n  main\\.goCallback\\(\\)\n      .*/main\\.go:27 \\+0x[0-9,a-f]+\n  _cgoexp_[0-9a-z]+_goCallback\\(\\)\n      .*_cgo_gotypes\\.go:[0-9]+ \\+0x[0-9,a-f]+\n  _cgoexp_[0-9a-z]+_goCallback\\(\\)\n      <autogenerated>:1 \\+0x[0-9,a-f]+\n\nPrevious read at 0x[0-9,a-f]+ by main goroutine:\n  main\\.main\\(\\)\n      .*/main\\.go:34 \\+0x[0-9,a-f]+\n\nGoroutine [0-9] \\(running\\) created at:\n  runtime\\.newextram\\(\\)\n      .*/runtime/proc.go:[0-9]+ \\+0x[0-9,a-f]+\n==================", "==================\nWARNING: DATA RACE\nRead at 0x[0-9,a-f]+ by .*:\n  main\\..*\n      .*/main\\.go:[0-9]+ \\+0x[0-9,a-f]+(?s).*\n\nPrevious write at 0x[0-9,a-f]+ by .*:\n  main\\..*\n      .*/main\\.go:[0-9]+ \\+0x[0-9,a-f]+(?s).*\n\nGoroutine [0-9] \\(running\\) created at:\n  runtime\\.newextram\\(\\)\n      .*/runtime/proc.go:[0-9]+ \\+0x[0-9,a-f]+\n=================="],
}, struct { name: string, run: string, goos: string, gorace: string, source: string, re: [string] } {
    name: "second_test_passes",
    run: "test",
    goos: "",
    gorace: "atexit_sleep_ms=0",
    source: "\npackage main_test\nimport \"testing\"\nfunc TestFail(t *testing.T) {\n\tdone := make(chan bool)\n\tx := 0\n\t_ = x\n\tgo func() {\n\t\tx = 42\n\t\tdone <- true\n\t}()\n\tx = 43\n\t<-done\n}\n\nfunc TestPass(t *testing.T) {\n}\n",
    re: ["\n==================\n--- FAIL: TestFail \\([0-9.]+s\\)\n.*testing.go:.*: race detected during execution of test\nFAIL"],
}, struct { name: string, run: string, goos: string, gorace: string, source: string, re: [string] } {
    name: "mutex",
    run: "run",
    goos: "",
    gorace: "atexit_sleep_ms=0",
    source: "\npackage main\nimport (\n\t\"sync\"\n\t\"fmt\"\n)\nfunc main() {\n\tc := make(chan bool, 1)\n\tthreads := 1\n\titerations := 20000\n\tdata := 0\n\tvar wg sync.WaitGroup\n\tfor i := 0; i < threads; i++ {\n\t\twg.Add(1)\n\t\tgo func() {\n\t\t\tdefer wg.Done()\n\t\t\tfor i := 0; i < iterations; i++ {\n\t\t\t\tc <- true\n\t\t\t\tdata += 1\n\t\t\t\t<- c\n\t\t\t}\n\t\t}()\n\t}\n\tfor i := 0; i < iterations; i++ {\n\t\tc <- true\n\t\tdata += 1\n\t\t<- c\n\t}\n\twg.Wait()\n\tif (data == iterations*(threads+1)) { fmt.Println(\"pass\") }\n}",
    re: ["pass"],
}, struct { name: string, run: string, goos: string, gorace: string, source: string, re: [string] } {
    name: "chanmm",
    run: "run",
    goos: "",
    gorace: "atexit_sleep_ms=0",
    source: "\npackage main\nimport (\n\t\"sync\"\n\t\"time\"\n)\nfunc main() {\n\tc := make(chan bool, 1)\n\tvar data uint64\n\tvar wg sync.WaitGroup\n\twg.Add(2)\n\tc <- true\n\tgo func() {\n\t\tdefer wg.Done()\n\t\tc <- true\n\t}()\n\tgo func() {\n\t\tdefer wg.Done()\n\t\ttime.Sleep(time.Second)\n\t\t<-c\n\t\tdata = 2\n\t}()\n\tdata = 1\n\t<-c\n\twg.Wait()\n\t_ = data\n}\n",
    re: ["==================\nWARNING: DATA RACE\nWrite at 0x[0-9,a-f]+ by goroutine [0-9]:\n  main\\.main\\.func2\\(\\)\n      .*/main\\.go:21 \\+0x[0-9,a-f]+\n\nPrevious write at 0x[0-9,a-f]+ by main goroutine:\n  main\\.main\\(\\)\n      .*/main\\.go:23 \\+0x[0-9,a-f]+\n\nGoroutine [0-9] \\(running\\) created at:\n  main\\.main\\(\\)\n      .*/main.go:[0-9]+ \\+0x[0-9,a-f]+\n==================", "==================\nWARNING: DATA RACE\nWrite at 0x[0-9,a-f]+ by main goroutine:\n  main\\.main\\(\\)\n      .*/main\\.go:23 \\+0x[0-9,a-f]+\n\nPrevious write at 0x[0-9,a-f]+ by goroutine [0-9]:\n  main\\.main\\.func2\\(\\)\n      .*/main\\.go:21 \\+0x[0-9,a-f]+\n\nGoroutine [0-9] \\(running\\) created at:\n  main\\.main\\(\\)\n      .*/main.go:[0-9]+ \\+0x[0-9,a-f]+\n=================="],
}, struct { name: string, run: string, goos: string, gorace: string, source: string, re: [string] } {
    name: "wrappersym",
    run: "run",
    goos: "",
    gorace: "atexit_sleep_ms=0",
    source: "\npackage main\nimport \"sync\"\nvar wg sync.WaitGroup\nvar x int\nfunc main() {\n\tf := (*T).f\n\twg.Add(2)\n\tgo f(new(T))\n\tf(new(T))\n\twg.Wait()\n}\ntype T struct{}\nfunc (t T) f() {\n\tx = 42\n\twg.Done()\n}\n",
    re: ["==================\nWARNING: DATA RACE\nWrite at 0x[0-9,a-f]+ by goroutine [0-9]:\n  main\\.T\\.f\\(\\)\n      .*/main.go:15 \\+0x[0-9,a-f]+\n  main\\.\\(\\*T\\)\\.f\\(\\)\n      <autogenerated>:1 \\+0x[0-9,a-f]+\n  main\\.main\\.gowrap1\\(\\)\n      .*/main.go:9 \\+0x[0-9,a-f]+\n\nPrevious write at 0x[0-9,a-f]+ by main goroutine:\n  main\\.T\\.f\\(\\)\n      .*/main.go:15 \\+0x[0-9,a-f]+\n  main\\.\\(\\*T\\)\\.f\\(\\)\n      <autogenerated>:1 \\+0x[0-9,a-f]+\n  main\\.main\\(\\)\n      .*/main.go:10 \\+0x[0-9,a-f]+\n\n", "==================\nWARNING: DATA RACE\nWrite at 0x[0-9,a-f]+ by main goroutine:\n  main\\.T\\.f\\(\\)\n      .*/main.go:15 \\+0x[0-9,a-f]+\n  main\\.\\(\\*T\\)\\.f\\(\\)\n      <autogenerated>:1 \\+0x[0-9,a-f]+\n  main\\.main\\(\\)\n      .*/main.go:10 \\+0x[0-9,a-f]+\n\nPrevious write at 0x[0-9,a-f]+ by goroutine [0-9]:\n  main\\.T\\.f\\(\\)\n      .*/main.go:15 \\+0x[0-9,a-f]+\n  main\\.\\(\\*T\\)\\.f\\(\\)\n      <autogenerated>:1 \\+0x[0-9,a-f]+\n  main\\.main\\.gowrap1\\(\\)\n      .*/main.go:9 \\+0x[0-9,a-f]+\n\n"],
}, struct { name: string, run: string, goos: string, gorace: string, source: string, re: [string] } {
    name: "non_inline_array_compare",
    run: "run",
    goos: "",
    gorace: "atexit_sleep_ms=0",
    source: "\npackage main\n\nimport (\n\t\"math/rand/v2\"\n)\n\nvar x = [1024]byte{}\n\nvar ch = make(chan bool)\n\nfunc main() {\n\tstarted := make(chan struct{})\n\tgo func() {\n\t\tclose(started)\n\t\tvar y = [len(x)]byte{}\n\t\teq := x == y\n\t\tch <- eq\n\t}()\n\t<-started\n\tx[rand.IntN(len(x))]++\n\tprintln(<-ch)\n}\n",
    re: ["==================\nWARNING: DATA RACE\n"],
}, struct { name: string, run: string, goos: string, gorace: string, source: string, re: [string] } {
    name: "non_inline_struct_compare",
    run: "run",
    goos: "",
    gorace: "atexit_sleep_ms=0",
    source: "\npackage main\n\nimport \"math/rand/v2\"\n\ntype S struct {\n\ta [1024]byte\n}\n\nvar x = S{a: [1024]byte{}}\n\nvar ch = make(chan bool)\n\nfunc main() {\n\tstarted := make(chan struct{})\n\tgo func() {\n\t\tclose(started)\n\t\tvar y = S{a: [len(x.a)]byte{}}\n\t\teq := x == y\n\t\tch <- eq\n\t}()\n\t<-started\n\tx.a[rand.IntN(len(x.a))]++\n\tprintln(<-ch)\n}\n",
    re: ["==================\nWARNING: DATA RACE\n"],
}]
