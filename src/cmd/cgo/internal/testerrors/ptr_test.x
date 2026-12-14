// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Tests that cgo detects invalid pointer passing at runtime.

// Translated from go1.27.5 src/cmd/cgo/internal/testerrors/ptr_test.go
module errorstest

import bytes
import flag
import fmt
import internal.testenv
import os
import os.exec
import path.filepath
import regexp
import slices
import strings
import sync.atomic
import testing

let tmp = flag::string("tmp", "", "use `dir` for temporary files and do not clean up")

// PtrTest is the tests without the boilerplate.
struct PtrTest {
    name: string,
    c: string,
    c1: string,
    imports: [string],
    support: string,
    body: string,
    extra: [Extra],
    fail: boolean,
    expensive: boolean,
    err_text_regexp: string,
}

struct Extra {
    name: string,
    contents: string,
}

let ptr_tests: [PtrTest] = [PtrTest {
    name: "ptr1",
    c: "typedef struct s1 { int *p; } s1; void f1(s1 *ps) {}",
    body: "C.f1(&C.s1{new(C.int)})",
    fail: true,
}, PtrTest {
    name: "ptr2",
    c: "typedef struct s2 { int *p; } s2; void f2(s2 *ps) {}",
    body: "p := &C.s2{new(C.int)}; C.f2(p)",
    fail: true,
}, PtrTest {
    name: "ok1",
    c: "struct s3 { int i; int *p; }; void f3(int *p) {}",
    body: "p := &C.struct_s3{i: 0, p: new(C.int)}; C.f3(&p.i)",
    fail: false,
}, PtrTest {
    name: "ptrfield",
    c: "struct s4 { int i; int *p; }; void f4(int **p) {}",
    body: "p := &C.struct_s4{i: 0, p: new(C.int)}; C.f4(&p.p)",
    fail: true,
}, PtrTest {
    name: "ptrfieldok",
    c: "struct s5 { int *p1; int *p2; }; void f5(int **p) {}",
    body: "p := &C.struct_s5{p1: nil, p2: new(C.int)}; C.f5(&p.p1)",
    fail: false,
}, PtrTest {
    name: "sliceok1",
    c: "void f6(void **p) {}",
    imports: ["unsafe"],
    body: "s := []unsafe.Pointer{nil}; C.f6(&s[0])",
    fail: false,
}, PtrTest {
    name: "sliceptr1",
    c: "void f7(void **p) {}",
    imports: ["unsafe"],
    body: "i := 0; s := []unsafe.Pointer{unsafe.Pointer(&i)}; C.f7(&s[0])",
    fail: true,
}, PtrTest {
    name: "sliceptr2",
    c: "void f8(void **p) {}",
    imports: ["unsafe"],
    body: "i := 0; s := []unsafe.Pointer{nil, unsafe.Pointer(&i)}; C.f8(&s[0])",
    fail: true,
}, PtrTest {
    name: "sliceok2",
    c: "void f9(void **p) {}",
    imports: ["unsafe"],
    support: "type S9 struct { p *int; s []unsafe.Pointer }",
    body: "i := 0; p := &S9{p:&i, s:[]unsafe.Pointer{nil}}; C.f9(&p.s[0])",
    fail: false,
}, PtrTest {
    name: "sliceok3",
    c: "void f10(void* p) {}",
    imports: ["unsafe"],
    support: "type S10 struct { p *int; a [4]byte }",
    body: "i := 0; p := &S10{p:&i}; s := p.a[:]; C.f10(unsafe.Pointer(&s[0]))",
    fail: false,
}, PtrTest {
    name: "sliceok4",
    c: "typedef void* PV11; void f11(PV11 p) {}",
    imports: ["unsafe"],
    support: "type S11 struct { p *int; a [4]byte }",
    body: "i := 0; p := &S11{p:&i}; C.f11(C.PV11(unsafe.Pointer(&p.a[0])))",
    fail: false,
}, PtrTest {
    name: "varok",
    c: "void f12(char** parg) {}",
    support: "var hello12 = [...]C.char{'h', 'e', 'l', 'l', 'o'}",
    body: "parg := [1]*C.char{&hello12[0]}; C.f12(&parg[0])",
    fail: false,
}, PtrTest {
    name: "var1",
    c: "void f13(char*** parg) {}",
    support: "var hello13 = [...]*C.char{new(C.char)}",
    body: "parg := [1]**C.char{&hello13[0]}; C.f13(&parg[0])",
    fail: true,
}, PtrTest {
    name: "barrier",
    c: "#include <stdlib.h>\n\t\t    char **f14a() { return malloc(sizeof(char*)); }\n\t\t    void f14b(char **p) {}",
    body: "p := C.f14a(); *p = new(C.char); C.f14b(p)",
    fail: true,
    expensive: true,
}, PtrTest {
    name: "barrierpinnedok",
    c: "#include <stdlib.h>\n\t\t    char **f14a2() { return malloc(sizeof(char*)); }\n\t\t    void f14b2(char **p) {}",
    imports: ["runtime"],
    body: "var pinr runtime.Pinner; p := C.f14a2(); x := new(C.char); pinr.Pin(x); *p = x; C.f14b2(p); pinr.Unpin()",
    fail: false,
    expensive: true,
}, PtrTest {
    name: "barrierstruct",
    c: "#include <stdlib.h>\n\t\t    struct s15 { char *a[10]; };\n\t\t    struct s15 *f15() { return malloc(sizeof(struct s15)); }\n\t\t    void f15b(struct s15 *p) {}",
    body: "p := C.f15(); p.a = [10]*C.char{new(C.char)}; C.f15b(p)",
    fail: true,
    expensive: true,
}, PtrTest {
    name: "barrierslice",
    c: "#include <stdlib.h>\n\t\t    struct s16 { char *a[10]; };\n\t\t    struct s16 *f16() { return malloc(sizeof(struct s16)); }\n\t\t    void f16b(struct s16 *p) {}",
    body: "p := C.f16(); copy(p.a[:], []*C.char{new(C.char)}); C.f16b(p)",
    fail: true,
    expensive: true,
}, PtrTest {
    name: "barriergcprogarray",
    c: "#include <stdlib.h>\n\t\t    struct s17 { char *a[32769]; };\n\t\t    struct s17 *f17() { return malloc(sizeof(struct s17)); }\n\t\t    void f17b(struct s17 *p) {}",
    body: "p := C.f17(); p.a = [32769]*C.char{new(C.char)}; C.f17b(p)",
    fail: true,
    expensive: true,
}, PtrTest {
    name: "barriergcprogarrayheap",
    c: "#include <stdlib.h>\n\t\t    struct s18 { char *a[32769]; };\n\t\t    struct s18 *f18() { return malloc(sizeof(struct s18)); }\n\t\t    void f18b(struct s18 *p) {}\n\t\t    void f18c(void *p) {}",
    imports: ["unsafe"],
    body: "p := C.f18(); n := &[32769]*C.char{new(C.char)}; p.a = *n; C.f18b(p); n[0] = nil; C.f18c(unsafe.Pointer(n))",
    fail: true,
    expensive: true,
}, PtrTest {
    name: "barriergcprogstruct",
    c: "#include <stdlib.h>\n\t\t    struct s19a { char *a[32769]; };\n\t\t    struct s19b { struct s19a f; };\n\t\t    struct s19b *f19() { return malloc(sizeof(struct s19b)); }\n\t\t    void f19b(struct s19b *p) {}",
    body: "p := C.f19(); p.f = C.struct_s19a{[32769]*C.char{new(C.char)}}; C.f19b(p)",
    fail: true,
    expensive: true,
}, PtrTest {
    name: "barriergcprogstructheap",
    c: "#include <stdlib.h>\n\t\t    struct s20a { char *a[32769]; };\n\t\t    struct s20b { struct s20a f; };\n\t\t    struct s20b *f20() { return malloc(sizeof(struct s20b)); }\n\t\t    void f20b(struct s20b *p) {}\n\t\t    void f20c(void *p) {}",
    imports: ["unsafe"],
    body: "p := C.f20(); n := &C.struct_s20a{[32769]*C.char{new(C.char)}}; p.f = *n; C.f20b(p); n.a[0] = nil; C.f20c(unsafe.Pointer(n))",
    fail: true,
    expensive: true,
}, PtrTest {
    name: "export1",
    c: "#ifdef _WIN32\n\t\t    __declspec(dllexport)\n\t\t\t#endif\n\t\t    extern unsigned char *GoFn21();",
    support: "//export GoFn21\n\t\t          func GoFn21() *byte { return new(byte) }",
    body: "C.GoFn21()",
    fail: true,
}, PtrTest {
    name: "exportok",
    c: "#include <stdlib.h>\n\t\t    #ifdef _WIN32\n\t\t    __declspec(dllexport)\n\t\t\t#endif\n\t\t    extern unsigned char *GoFn22();",
    support: "//export GoFn22\n\t\t          func GoFn22() *byte { return (*byte)(C.malloc(1)) }",
    body: "C.GoFn22()",
}, PtrTest {
    name: "passstring",
    c: "#include <stddef.h>\n\t\t    typedef struct { const char *p; ptrdiff_t n; } gostring23;\n\t\t    gostring23 f23(gostring23 s) { return s; }",
    imports: ["unsafe"],
    body: "s := \"a\"; r := C.f23(*(*C.gostring23)(unsafe.Pointer(&s))); if *(*string)(unsafe.Pointer(&r)) != s { panic(r) }",
}, PtrTest {
    name: "passstringslice",
    c: "void f24(void *p) {}",
    imports: ["strings", "unsafe"],
    support: "type S24 struct { a [1]string }",
    body: "s := S24{a:[1]string{strings.Repeat(\"a\", 2)}}; C.f24(unsafe.Pointer(&s.a[0]))",
    fail: true,
}, PtrTest {
    name: "retstring",
    c: "extern void f25();",
    imports: ["strings"],
    support: "//export GoStr25\n\t\t          func GoStr25() string { return strings.Repeat(\"a\", 2) }",
    body: "C.f25()",
    c1: "#include <stddef.h>\n\t\t     typedef struct { const char *p; ptrdiff_t n; } gostring25;\n\t\t     extern gostring25 GoStr25();\n\t\t     void f25() { GoStr25(); }",
    fail: true,
}, PtrTest {
    name: "ptrdata1",
    c: "#include <stdlib.h>\n\t\t    void f26(void* p) {}",
    imports: ["unsafe"],
    support: "type S26 struct { p *int; a [8*8]byte; u uintptr }",
    body: "i := 0; p := &S26{u:uintptr(unsafe.Pointer(&i))}; q := (*S26)(C.malloc(C.size_t(unsafe.Sizeof(*p)))); *q = *p; C.f26(unsafe.Pointer(q))",
    fail: false,
}, PtrTest {
    name: "ptrdata2",
    c: "#include <stdlib.h>\n\t\t    void f27(void* p) {}",
    imports: ["unsafe"],
    support: "type S27 struct { p *int; a [32769*8]byte; q *int; u uintptr }",
    body: "i := 0; p := S27{u:uintptr(unsafe.Pointer(&i))}; q := (*S27)(C.malloc(C.size_t(unsafe.Sizeof(p)))); *q = p; C.f27(unsafe.Pointer(q))",
    fail: false,
}, PtrTest {
    name: "defer1",
    c: "typedef struct s28 { int *p; } s28; void f28(s28 *ps) {}",
    body: "p := &C.s28{}; defer C.f28(p); p.p = new(C.int)",
    fail: true,
}, PtrTest {
    name: "union1",
    c: "typedef union { char **p; unsigned long i; } u29; void f29(u29 *pu) {}",
    imports: ["unsafe"],
    body: "var b C.char; p := &b; C.f29((*C.u29)(unsafe.Pointer(&p)))",
    fail: true,
}, PtrTest {
    name: "union2",
    c: "typedef union { unsigned long i; } u39; void f39(u39 *pu) {}",
    imports: ["unsafe"],
    body: "var b C.char; p := &b; C.f39((*C.u39)(unsafe.Pointer(&p)))",
    fail: false,
}, PtrTest {
    name: "preemptduringcall",
    c: "void f30() {}",
    imports: ["runtime", "sync"],
    body: "var wg sync.WaitGroup; wg.Add(100); for i := 0; i < 100; i++ { go func(i int) { for j := 0; j < 100; j++ { C.f30(); runtime.GOMAXPROCS(i) }; wg.Done() }(i) }; wg.Wait()",
    fail: false,
}, PtrTest {
    name: "deadline",
    c: "#define US31 10",
    imports: ["os", "time"],
    body: "r, _, _ := os.Pipe(); r.SetDeadline(time.Now().Add(C.US31 * time.Microsecond))",
    fail: false,
}, PtrTest {
    name: "chanrecv",
    c: "void f32(char** p) {}",
    imports: ["time"],
    body: "c := make(chan []*C.char, 2); c <- make([]*C.char, 1); go func() { time.Sleep(10 * time.Second); panic(\"received twice from chan\") }(); C.f32(&(<-c)[0]);",
    fail: false,
}, PtrTest {
    name: "structfield",
    c: "void f33(void* p) {}",
    imports: ["unsafe"],
    support: "type S33 struct { p *int; a [8]byte; u uintptr }",
    body: "s := &S33{p: new(int)}; C.f33(unsafe.Pointer(&s.a))",
    fail: false,
}, PtrTest {
    name: "structfield2",
    c: "void f34(void* p, int r, void* s) {}",
    imports: ["unsafe"],
    support: "type S34 struct { a [8]byte; p *int; b int64; }",
    body: "s := &S34{p: new(int)}; C.f34(unsafe.Pointer(&s.a), 32, unsafe.Pointer(&s.b))",
    fail: false,
}, PtrTest {
    name: "defer2",
    c: "void f35(char **pc) {}",
    support: "type S35a struct { s []*C.char }; type S35b struct { ps *S35a }",
    body: "p := &S35b{&S35a{[]*C.char{nil}}}; defer C.f35(&p.ps.s[0]); p.ps = nil",
    fail: false,
}, PtrTest {
    name: "buffer",
    c: "void f36(void *p) {}",
    imports: ["bytes", "unsafe"],
    body: "var b bytes.Buffer; b.WriteString(\"a\"); C.f36(unsafe.Pointer(&b.Bytes()[0]))",
    fail: false,
}, PtrTest {
    name: "finalizer",
    c: "// Nothing to declare.",
    imports: ["os"],
    support: "func open37() { os.Open(os.Args[0]) }; var G37 [][]byte",
    body: "for i := 0; i < 10000; i++ { G37 = append(G37, make([]byte, 4096)); if i % 100 == 0 { G37 = nil; open37() } }",
    fail: false,
}, PtrTest {
    name: "structof",
    c: "// Nothing to declare.",
    imports: ["reflect"],
    support: "type MyInt38 int; func (i MyInt38) Get() int { return int(i) }; type Getter38 interface { Get() int }",
    body: "t := reflect.StructOf([]reflect.StructField{{Name: \"MyInt38\", Type: reflect.TypeOf(MyInt38(0)), Anonymous: true}}); v := reflect.New(t).Elem(); v.Interface().(Getter38).Get()",
    fail: false,
}, PtrTest {
    name: "structfieldcast",
    c: "struct S40i { int i; int* p; }; void f40(struct S40i* p) {}",
    support: "type S40 struct { p *int; a C.struct_S40i }",
    body: "s := &S40{p: new(int)}; C.f40((*C.struct_S40i)(&s.a))",
    fail: false,
}, PtrTest {
    name: "stringdata",
    c: "void f41(void* p) {}",
    imports: ["unsafe"],
    body: "s := struct { a [4]byte; p *int }{p: new(int)}; str := unsafe.String(&s.a[0], 4); C.f41(unsafe.Pointer(unsafe.StringData(str)))",
    fail: false,
}, PtrTest {
    name: "slicedata",
    c: "void f42(void* p) {}",
    imports: ["unsafe"],
    body: "s := []*byte{nil, new(byte)}; C.f42(unsafe.Pointer(unsafe.SliceData(s)))",
    fail: true,
}, PtrTest {
    name: "slicedata2",
    c: "void f43(void* p) {}",
    imports: ["unsafe"],
    body: "s := struct { a [4]byte; p *int }{p: new(int)}; C.f43(unsafe.Pointer(unsafe.SliceData(s.a[:])))",
    fail: false,
}, PtrTest {
    name: "arraypointer",
    c: "void f44(void* p) {}",
    imports: ["unsafe"],
    body: "a := new([10]byte); C.f44(unsafe.Pointer(&a[0]))",
    fail: false,
}, PtrTest {
    name: "arraypointer2",
    c: "void f45(void** p) {}",
    imports: ["unsafe"],
    body: "i := 0; a := &[2]unsafe.Pointer{nil, unsafe.Pointer(&i)}; C.f45(&a[0])",
    fail: true,
}, PtrTest {
    name: "argmap",
    c: "void f46(void* p) {}",
    imports: ["unsafe"],
    body: "m := map[int]int{0: 1,}; C.f46(unsafe.Pointer(&m))",
    fail: true,
    err_text_regexp: ".*argument of cgo function has Go pointer to unpinned Go map",
}, PtrTest {
    name: "retmap",
    c: "extern void f47();",
    support: "//export GoMap47\n\t\t          func GoMap47() map[int]int { return map[int]int{0: 1,} }",
    body: "C.f47()",
    c1: "extern void* GoMap47();\n\t\t     void f47() { GoMap47(); }",
    fail: true,
    err_text_regexp: ".*result of Go function GoMap47 called from cgo is unpinned Go map or points to unpinned Go map.*",
}]

export function test_pointer_checks(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    let mutable gopath: string = ""
    let mutable dir: string = ""
    if *tmp != "" {
        gopath = *tmp
        dir = ""
    } else {
        let (d, err) = os::mkdir_temp("", filepath::base(t.common.name()))
        if err != nil {
            t.common.fatal(err)
        }
        dir = d
        gopath = d
    }
    let exe = build_ptr_tests(t, gopath, false)
    let exe2 = build_ptr_tests(t, gopath, true)
    let mutable pending: int32 = 0
    for pt in ptr_tests {
        t.run(pt.name, function(t: &testing::T) {
            atomic::add_int32(&pending, +1)
            defer function() {
                if atomic::add_int32(&pending, -1) == 0 {
                    os::remove_all(dir)
                }
            }()
            test_one(t, pt, exe, exe2)
        })
    }
}

function build_ptr_tests(mutable t: &testing::T, gopath: string, cgocheck2: boolean) -> string {
    let src = filepath::join(gopath, "src", "ptrtest")
    {
        let err = os::mkdir_all(src, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(src, "go.mod"), "module ptrtest\ngo 1.20" as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cgo1 = bytes::Buffer {}
    let mutable cgo2 = bytes::Buffer {}
    fmt::fprintf(&cgo1, "package main\n\n/*\n")
    fmt::fprintf(&cgo2, "package main\n\n/*\n")
    for pt in ptr_tests {
        let mutable cgo = &cgo1
        if strings::contains(pt.support, "//export") {
            cgo = &cgo2
        }
        fmt::fprintf(cgo, "%s\n", pt.c)
        fmt::fprintf(&cgo1, "%s\n", pt.c1)
    }
    fmt::fprintf(&cgo1, "*/\nimport \"C\"\n\n")
    fmt::fprintf(&cgo2, "*/\nimport \"C\"\n\n")
    let mutable did1 = ({string: boolean})::new()
    let did2 = ({string: boolean})::new()
    did1["os"] = true
    fmt::fprintf(&cgo1, "import \"os\"\n")
    for pt in ptr_tests {
        let mutable did = did1
        let mutable cgo = &cgo1
        if strings::contains(pt.support, "//export") {
            did = did2
            cgo = &cgo2
        }
        for imp in pt.imports {
            if not did[imp] {
                did[imp] = true
                fmt::fprintf(cgo, "import %q\n", imp)
            }
        }
    }
    for pt in ptr_tests {
        let mutable cgo = &cgo1
        if strings::contains(pt.support, "//export") {
            cgo = &cgo2
        }
        fmt::fprintf(cgo, "%s\nfunc %s() {\n%s\n}\n", pt.support, pt.name, pt.body)
    }
    fmt::fprintf(&cgo1, "var funcs = map[string]func() {\n")
    for pt in ptr_tests {
        fmt::fprintf(&cgo1, "\t%q: %s,\n", pt.name, pt.name)
    }
    fmt::fprintf(&cgo1, "}\n\n")
    fmt::fprintf(&cgo1, "%s\n", PTR_TEST_MAIN)
    {
        let err = os::write_file(filepath::join(src, "cgo1.go"), cgo1.bytes(), 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(src, "cgo2.go"), cgo2.bytes(), 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable exe_name = "ptrtest.exe"
    if cgocheck2 {
        exe_name = "ptrtest2.exe"
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-o", exe_name)
    cmd.dir = src
    cmd.env = os::environ().appending("GOPATH=" + gopath)
    let mutable goexperiment = strings::split(os::getenv("GOEXPERIMENT"), ",")
    if goexperiment.length() == 1 and goexperiment[0] == "" {
        goexperiment = nil
    }
    let i = slices::index(goexperiment, "cgocheck2")
    let mutable changed = false
    if cgocheck2 and i < 0 {
        goexperiment = goexperiment.appending("cgocheck2")
        changed = true
    } else if not cgocheck2 and i >= 0 {
        goexperiment = slices::delete(goexperiment, i, i + 1)
        changed = true
    }
    if changed {
        cmd.env = cmd.env.appending("GOEXPERIMENT=" + strings::join(goexperiment, ","))
    }
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("go build: %v\n%s", err, out)
    }
    return filepath::join(src, exe_name)
}

const PTR_TEST_MAIN = "\nfunc main() {\n\tfor _, arg := range os.Args[1:] {\n\t\tf := funcs[arg]\n\t\tif f == nil {\n\t\t\tpanic(\"missing func \"+arg)\n\t\t}\n\t\tf()\n\t}\n}\n"

let csem = Channel<boolean>::new(16)

function test_one(mutable t: &testing::T, pt: PtrTest, exe: string, exe2: string) {
    t.parallel()
    let runcmd = function(mutable cgocheck: string) -> ([byte], Error) {
        csem.send(true)
        defer function() {
            csem.receive()
        }()
        let mutable x = exe
        if cgocheck == "2" {
            x = exe2
            cgocheck = "1"
        }
        let mutable cmd = exec::command(x, pt.name)
        cmd.env = os::environ().appending("GODEBUG=cgocheck=" + cgocheck)
        return cmd.combined_output()
    }
    if pt.expensive {
        let (buf, err) = runcmd("1")
        if err != nil {
            t.common.logf("%s", buf)
            if pt.fail {
                t.common.fatalf("test marked expensive, but failed when not expensive: %v", err)
            } else {
                t.common.errorf("failed unexpectedly with GODEBUG=cgocheck=1: %v", err)
            }
        }
    }
    let mutable cgocheck = ""
    if pt.expensive {
        cgocheck = "2"
    }
    let (buf, err) = runcmd(cgocheck)
    let mutable pattern: string = pt.err_text_regexp
    if pt.err_text_regexp == "" {
        pattern = ".*unpinned Go.*"
    }
    if pt.fail {
        if err == nil {
            t.common.logf("%s", buf)
            t.common.fatalf("did not fail as expected")
        } else {
            {
                let (ok, _) = regexp::match(pattern, buf)
                if not ok {
                    t.common.logf("%s", buf)
                    t.common.fatalf("did not print expected error (failed with %v)", err)
                }
            }
        }
    } else {
        if err != nil {
            t.common.logf("%s", buf)
            t.common.fatalf("failed unexpectedly: %v", err)
        }
        if not pt.expensive {
            let (buf, err) = runcmd("2")
            if err != nil {
                t.common.logf("%s", buf)
                t.common.fatalf("failed unexpectedly with expensive checks: %v", err)
            }
        }
    }
    if pt.fail {
        let (buf, err) = runcmd("0")
        if err != nil {
            t.common.logf("%s", buf)
            t.common.fatalf("failed unexpectedly with GODEBUG=cgocheck=0: %v", err)
        }
    }
}
