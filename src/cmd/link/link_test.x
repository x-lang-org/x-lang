// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/link/link_test.x
module main

import bufio
import bytes
import debug.elf
import debug.macho
import debug.pe
import errors
import internal.abi
import internal.buildcfg
import internal.platform
import internal.testenv
import internal.xcoff
import os
import os.exec
import path.filepath
import regexp
import runtime
import strconv
import strings
import testing
import unsafe
import cmd.internal.macho as imacho
import cmd.internal.objfile
import cmd.internal.sys

// test_main allows this test binary to run as a -toolexec wrapper for
// the 'go' command. If LINK_TEST_TOOLEXEC is set, TestMain runs the
// binary as if it were cmd/link, and otherwise runs the requested
// tool as a subprocess.
// This allows the test to verify the behavior of the current contents of the
// cmd/link package even if the installed cmd/link binary is stale.
export function test_main(mutable m: &testing::M) {
    if os::getenv("LINK_TEST_TOOLEXEC") != "" {
        if strings::trim_suffix(filepath::base(os::args[1]), ".exe") == "link" {
            os::args = os::args[1..]
            main()
            os::exit(0)
        }
        let mutable cmd = exec::command(os::args[1], os::args[2..]...)
        cmd.stdin = os::stdin
        cmd.stdout = os::stdout
        cmd.stderr = os::stderr
        {
            let err = cmd.run()
            if err != nil {
                os::exit(1)
            }
        }
        os::exit(0)
    }
    if os::getenv("LINK_TEST_EXEC_LINKER") != "" {
        main()
        os::exit(0)
    }
    {
        let (test_exe, err) = os::executable()
        if err == nil {
            test_linker = test_exe
        }
    }
    os::exit(m.run())
}

// test_linker is the path of the test executable being run.
// This is used by `test_script`.
let mutable test_linker: string

// go_cmd returns a `&exec::Cmd` that runs the go tool using
// the current linker sources rather than the installed linker.
// The first element of the args parameter should be the go subcommand
// to run, such as "build" or "run". It must be a subcommand that
// takes the go command's build flags.
function go_cmd(t: &testing::T, mutable args: [string]...) -> &exec::Cmd {
    let go_args = [args[0], "-toolexec", testenv::executable(t)]
    args = go_args.extend(args[1..])
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), args...)
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("LINK_TEST_TOOLEXEC=1")
    return cmd
}

// link_cmd returns a `&exec::Cmd` that runs the linker built from
// the current sources. This is like "go tool link", but runs the
// current linker rather than the installed one.
function link_cmd(t: &testing::T, mutable args: [string]...) -> &exec::Cmd {
    args = ([string]) { "link" }.extend(args)
    let mutable cmd = testenv::command(t, testenv::executable(t), args...)
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("LINK_TEST_TOOLEXEC=1")
    return cmd
}

export let mutable author_paid_by_the_column_inch: struct { fog: integer `text:"London. Michaelmas term lately over, and the Lord Chancellor sitting in Lincoln’s Inn Hall. Implacable November weather. As much mud in the streets as if the waters had but newly retired from the face of the earth, and it would not be wonderful to meet a Megalosaurus, forty feet long or so, waddling like an elephantine lizard up Holborn Hill. Smoke lowering down from chimney-pots, making a soft black drizzle, with flakes of soot in it as big as full-grown snowflakes—gone into mourning, one might imagine, for the death of the sun. Dogs, undistinguishable in mire. Horses, scarcely better; splashed to their very blinkers. Foot passengers, jostling one another’s umbrellas in a general infection of ill temper, and losing their foot-hold at street-corners, where tens of thousands of other foot passengers have been slipping and sliding since the day broke (if this day ever broke), adding new deposits to the crust upon crust of mud, sticking at those points tenaciously to the pavement, and accumulating at compound interest.  	Fog everywhere. Fog up the river, where it flows among green aits and meadows; fog down the river, where it rolls defiled among the tiers of shipping and the waterside pollutions of a great (and dirty) city. Fog on the Essex marshes, fog on the Kentish heights. Fog creeping into the cabooses of collier-brigs; fog lying out on the yards and hovering in the rigging of great ships; fog drooping on the gunwales of barges and small boats. Fog in the eyes and throats of ancient Greenwich pensioners, wheezing by the firesides of their wards; fog in the stem and bowl of the afternoon pipe of the wrathful skipper, down in his close cabin; fog cruelly pinching the toes and fingers of his shivering little ‘prentice boy on deck. Chance people on the bridges peeping over the parapets into a nether sky of fog, with fog all round them, as if they were up in a balloon and hanging in the misty clouds.  	Gas looming through the fog in divers places in the streets, much as the sun may, from the spongey fields, be seen to loom by husbandman and ploughboy. Most of the shops lighted two hours before their time—as the gas seems to know, for it has a haggard and unwilling look.  	The raw afternoon is rawest, and the dense fog is densest, and the muddy streets are muddiest near that leaden-headed old obstruction, appropriate ornament for the threshold of a leaden-headed old corporation, Temple Bar. And hard by Temple Bar, in Lincoln’s Inn Hall, at the very heart of the fog, sits the Lord High Chancellor in his High Court of Chancery."`, wind: integer `text:"It was grand to see how the wind awoke, and bent the trees, and drove the rain before it like a cloud of smoke; and to hear the solemn thunder, and to see the lightning; and while thinking with awe of the tremendous powers by which our little lives are encompassed, to consider how beneficent they are, and how upon the smallest flower and leaf there was already a freshness poured from all this seeming rage, which seemed to make creation new again."`, jarndyce: integer `text:"Jarndyce and Jarndyce drones on. This scarecrow of a suit has, over the course of time, become so complicated, that no man alive knows what it means. The parties to it understand it least; but it has been observed that no two Chancery lawyers can talk about it for five minutes, without coming to a total disagreement as to all the premises. Innumerable children have been born into the cause; innumerable young people have married into it; innumerable old people have died out of it. Scores of persons have deliriously found themselves made parties in Jarndyce and Jarndyce, without knowing how or why; whole families have inherited legendary hatreds with the suit. The little plaintiff or defendant, who was promised a new rocking-horse when Jarndyce and Jarndyce should be settled, has grown up, possessed himself of a real horse, and trotted away into the other world. Fair wards of court have faded into mothers and grandmothers; a long procession of Chancellors has come in and gone out; the legion of bills in the suit have been transformed into mere bills of mortality; there are not three Jarndyces left upon the earth perhaps, since old Tom Jarndyce in despair blew his brains out at a coffee-house in Chancery Lane; but Jarndyce and Jarndyce still drags its dreary length before the Court, perennially hopeless."`, principle: integer `text:"The one great principle of the English law is, to make business for itself. There is no other principle distinctly, certainly, and consistently maintained through all its narrow turnings. Viewed by this light it becomes a coherent scheme, and not the monstrous maze the laity are apt to think it. Let them but once clearly perceive that its grand principle is to make business for itself at their expense, and surely they will cease to grumble."` }

export function test_large_sym_name(t: &testing::T) {
    _ = author_paid_by_the_column_inch
}

export function test_issue21703(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    testenv::must_internal_link(t, testenv::no_special_build_types)
    const SOURCE = "\npackage main\nconst X = \"\\n!\\n\"\nfunc main() {}\n"
    let tmpdir = t.temp_dir()
    let main = filepath::join(tmpdir, "main.go")
    let mutable err = os::write_file(main, SOURCE as [byte], 0o666)
    if err != nil {
        t.fatalf("failed to write main.go: %v\n", err)
    }
    let importcfgfile = filepath::join(tmpdir, "importcfg")
    testenv::write_importcfg(t, importcfgfile, nil, main)
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-importcfg=" + importcfgfile, "-p=main", "main.go")
    cmd.dir = tmpdir
    let (mutable out, _re_0_1) = cmd.combined_output()
    err = _re_0_1
    if err != nil {
        t.fatalf("failed to compile main.go: %v, output: %s\n", err, out)
    }
    cmd = link_cmd(t, "-importcfg=" + importcfgfile, "main.o")
    cmd.dir = tmpdir
    (out, err) = cmd.combined_output()
    if err != nil {
        if runtime::GOOS == "android" and runtime::GOARCH == "arm64" {
            testenv::skip_flaky(t, 58806)
        }
        t.fatalf("failed to link main.o: %v, output: %s\n", err, out)
    }
}

// test_issue28429 ensures that the linker does not attempt to link
// sections not named *.o. Such sections may be used by a build system
// to, for example, save facts produced by a modular static analysis
// such as golang.org/x/tools/go/analysis.
export function test_issue28429(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    testenv::must_internal_link(t, testenv::no_special_build_types)
    let tmpdir = t.temp_dir()
    let write = function(name: string, content: string) {
        let err = os::write_file(filepath::join(tmpdir, name), content as [byte], 0o666)
        if err != nil {
            t.fatal(err)
        }
    }
    let run_go = function(args: [string]...) {
        let mutable cmd = testenv::command(t, testenv::go_tool_path(t), args...)
        cmd.dir = tmpdir
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("'go %s' failed: %v, output: %s", strings::join(args, " "), err, out)
        }
    }
    write("main.go", "package main; func main() {}")
    let importcfgfile = filepath::join(tmpdir, "importcfg")
    testenv::write_importcfg(t, importcfgfile, nil, filepath::join(tmpdir, "main.go"))
    run_go("tool", "compile", "-importcfg=" + importcfgfile, "-p=main", "main.go")
    run_go("tool", "pack", "c", "main.a", "main.o")
    write(".facts", "this is not an object file")
    run_go("tool", "pack", "r", "main.a", ".facts")
    let mutable cmd = link_cmd(t, "-importcfg=" + importcfgfile, "main.a")
    cmd.dir = tmpdir
    let (out, err) = cmd.combined_output()
    if err != nil {
        if runtime::GOOS == "android" and runtime::GOARCH == "arm64" {
            testenv::skip_flaky(t, 58806)
        }
        t.fatalf("linker failed: %v, output %s", err, out)
    }
}

export function test_unresolved(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let write = function(name: string, content: string) {
        let err = os::write_file(filepath::join(tmpdir, name), content as [byte], 0o666)
        if err != nil {
            t.fatal(err)
        }
    }
    write("go.mod", "module testunresolved\n")
    write("main.go", "package main\n\nfunc main() {\n        x()\n}\n\nfunc x()\n")
    write("main.s", "\nTEXT ·x(SB),0,$0\n        MOVD zero<>(SB), AX\n        MOVD zero(SB), AX\n        MOVD ·zero(SB), AX\n        RET\n")
    let mutable cmd = go_cmd(t, "build")
    cmd.dir = tmpdir
    cmd.env = cmd.env.appending_all(["GOARCH=amd64", "GOOS=linux", "GOPATH=" + filepath::join(tmpdir, "_gopath")])
    let (mutable out, err) = cmd.combined_output()
    if err == nil {
        t.fatalf("expected build to fail, but it succeeded")
    }
    out = regexp::must_compile("(?m)^#.*\n").replace_all(out, nil)
    let got = out as string
    let want = "main.x: relocation target zero not defined\nmain.x: relocation target zero not defined\nmain.x: relocation target main.zero not defined\n"
    if want != got {
        t.fatalf("want:\n%sgot:\n%s", want, got)
    }
}

export function test_issue33979(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_internal_link(t, testenv::SpecialBuildTypes { cgo: true })
    t.parallel()
    let tmpdir = t.temp_dir()
    let write = function(name: string, content: string) {
        let err = os::write_file(filepath::join(tmpdir, name), content as [byte], 0o666)
        if err != nil {
            t.fatal(err)
        }
    }
    let run = function(name: string, args: [string]...) -> string {
        let mutable cmd = testenv::command(t, name, args...)
        cmd.dir = tmpdir
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("'go %s' failed: %v, output: %s", strings::join(args, " "), err, out)
        }
        return out as string
    }
    let run_go = function(args: [string]...) -> string {
        return run(testenv::go_tool_path(t), args...)
    }
    write("main.go", "package main\nfunc main() {\n        x()\n}\nfunc x()\n")
    write("x.s", "\nTEXT ·x(SB),0,$0\n        CALL foo(SB)\n        RET\n")
    write("x.c", "\nvoid undefined();\n\nvoid foo() {\n        undefined();\n}\n")
    let cc = strings::trim_space(run_go("env", "CC"))
    let cflags = strings::fields(run_go("env", "GOGCCFLAGS"))
    let importcfgfile = filepath::join(tmpdir, "importcfg")
    testenv::write_importcfg(t, importcfgfile, nil, "runtime")
    run_go("tool", "asm", "-p=main", "-gensymabis", "-o", "symabis", "x.s")
    run_go("tool", "compile", "-importcfg=" + importcfgfile, "-symabis", "symabis", "-p=main", "-o", "x1.o", "main.go")
    run_go("tool", "asm", "-p=main", "-o", "x2.o", "x.s")
    run(cc, cflags.appending_all(["-c", "-o", "x3.o", "x.c"])...)
    run_go("tool", "pack", "c", "x.a", "x1.o", "x2.o", "x3.o")
    let mutable cmd = link_cmd(t, "-importcfg=" + importcfgfile, "-linkmode=internal", "x.a")
    cmd.dir = tmpdir
    let (out, err) = cmd.combined_output()
    if err == nil {
        t.fatalf("expected link to fail, but it succeeded")
    }
    let mutable re = regexp::must_compile("(?m)^main\\(.*text\\): relocation target undefined not defined$")
    if not re.match(out) {
        t.fatalf("got:\n%q\nwant:\n%s", out, re)
    }
}

export function test_build_for_tv_os(mutable t: &testing::T) {
    testenv::must_have_cgo(t)
    testenv::must_have_go_build(t)
    if runtime::GOOS != "darwin" {
        t.skip("skipping on non-darwin platform")
    }
    if testing::short() and testenv::builder() == "" {
        t.skip("skipping in -short mode with $GO_BUILDER_NAME empty")
    }
    {
        let err = testenv::command(t, "xcrun", "--help").run()
        if err != nil {
            t.skipf("error running xcrun, required for iOS cross build: %v", err)
        }
    }
    t.parallel()
    let (sdk_path, err) = testenv::command(t, "xcrun", "--sdk", "appletvos", "--show-sdk-path").output()
    if err != nil {
        t.skip("failed to locate appletvos SDK, skipping")
    }
    let cc = [
        "clang", "-arch", "arm64", "-isysroot", strings::trim_space(sdk_path as string),
        "-mtvos-version-min=12.0", "-fembed-bitcode"
    ]
    let cgo_ldflags = ["-framework", "CoreFoundation"]
    let lib = filepath::join("testdata", "testBuildFortvOS", "lib.go")
    let tmp_dir = t.temp_dir()
    let ar = filepath::join(tmp_dir, "lib.a")
    let mutable cmd = go_cmd(t, "build", "-buildmode=c-archive", "-o", ar, lib)
    let env = [
        "CGO_ENABLED=1", "GOOS=ios", "GOARCH=arm64", "CC=" + strings::join(cc, " "), "CGO_CFLAGS=",
        "CGO_LDFLAGS=" + strings::join(cgo_ldflags, " ")
    ]
    cmd.env = cmd.env.extend(env)
    t.logf("%q %v", env, cmd)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("%v: %v:\n%s", cmd.args, err, out)
        }
    }
    let mutable link = testenv::command(t, cc[0], cc[1..]...)
    link.args = link.args.extend(cgo_ldflags)
    link.args = link.args.appending_all(["-o", filepath::join(tmp_dir, "a.out")])
    link.args = link.args.appending_all([ar, filepath::join("testdata", "testBuildFortvOS", "main.m")])
    t.log(link)
    {
        let (out, err) = link.combined_output()
        if err != nil {
            t.fatalf("%v: %v:\n%s", link.args, err, out)
        }
    }
}

let test_x_flag_src = "\npackage main\nvar X = \"hello\"\nvar Z = [99999]int{99998:12345} // make it large enough to be mmaped\nfunc main() { println(X) }\n"

export function test_x_flag(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "main.go")
    let err = os::write_file(src, test_x_flag_src as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    let mutable cmd = go_cmd(t, "build", "-ldflags=-X=main.X=meow", "-o", filepath::join(tmpdir, "main"), src)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.errorf("%v: %v:\n%s", cmd.args, err, out)
        }
    }
}

let trivial_src = "\npackage main\nfunc main() { }\n"

export function test_mach_o_build_version(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::GOOS != "darwin" {
        t.skip("skip on non-Mach-O platforms")
    }
    t.parallel()
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "main.go")
    let mutable err = os::write_file(src, trivial_src as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    let exe = filepath::join(tmpdir, "main")
    let mutable cmd = go_cmd(t, "build", "-ldflags=-linkmode=internal", "-o", exe, src)
    cmd.env = cmd.env.appending("CGO_ENABLED=0")
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("%v: %v:\n%s", cmd.args, err, out)
        }
    }
    let (mutable exef, _re_1_1) = os::open(exe)
    err = _re_1_1
    if err != nil {
        t.fatal(err)
    }
    defer exef.close()
    let (exem, _re_2_1) = macho::new_file(exef)
    err = _re_2_1
    if err != nil {
        t.fatal(err)
    }
    let mutable found = false
    let check_min = function(ver: uint32) {
        let major = (ver >> 16) & 0xff
        let minor = (ver >> 8) & 0xff
        let patch = (ver >> 0) & 0xff
        if major < 13 {
            t.errorf("LC_BUILD_VERSION version %d.%d.%d < 13.0.0", major, minor, patch)
        }
    }
    for cmd in exem.loads {
        let raw = cmd.raw()
        let type_ = exem.byte_order.uint32(raw)
        if type_ != imacho::LC_BUILD_VERSION {
            continue
        }
        let os_ver = exem.byte_order.uint32(raw[12..])
        check_min(os_ver)
        let sdk_ver = exem.byte_order.uint32(raw[16..])
        check_min(sdk_ver)
        found = true
        break
    }
    if not found {
        t.errorf("no LC_BUILD_VERSION load command found")
    }
}

export function test_mach_ouuid(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::GOOS != "darwin" {
        t.skip("this is only for darwin")
    }
    t.parallel()
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "main.go")
    let err = os::write_file(src, trivial_src as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    let extract_uuid = function(exe: string) -> string {
        let (mutable exem, err) = macho::open(exe)
        if err != nil {
            t.fatal(err)
        }
        defer exem.close()
        for cmd in exem.loads {
            let raw = cmd.raw()
            let type_ = exem.byte_order.uint32(raw)
            if type_ != imacho::LC_UUID {
                continue
            }
            return raw[8..<24] as string
        }
        return ""
    }
    let mutable tests: [struct { name: string, ldflags: string, expect: string }] = [struct { name: string, ldflags: string, expect: string } { name: "default", ldflags: "", expect: "gobuildid" }, struct { name: string, ldflags: string, expect: string } { name: "gobuildid", ldflags: "-B=gobuildid", expect: "gobuildid" }, struct { name: string, ldflags: string, expect: string } { name: "specific", ldflags: "-B=0x0123456789ABCDEF0123456789ABCDEF", expect: "\x01\x23\x45\x67\x89\xAB\xCD\xEF\x01\x23\x45\x67\x89\xAB\xCD\xEF" }, struct { name: string, ldflags: string, expect: string } { name: "none", ldflags: "-B=none", expect: "" }]
    if testenv::has_cgo() {
        for test in tests {
            let mutable t1 = test
            t1.name += "_external"
            t1.ldflags += " -linkmode=external"
            tests = tests.appending(t1)
        }
    }
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            let exe = filepath::join(tmpdir, test.name)
            let mutable cmd = go_cmd(t, "build", "-ldflags=" + test.ldflags, "-o", exe, src)
            {
                let (out, err) = cmd.combined_output()
                if err != nil {
                    t.fatalf("%v: %v:\n%s", cmd.args, err, out)
                }
            }
            let uuid = extract_uuid(exe)
            if test.expect == "gobuildid" {
                if uuid == "" {
                    t.fatal("expect nonempty UUID, got empty")
                }
                if uuid[6] >> 4 != 3 {
                    t.errorf("expect v3 UUID, got %X (version %d)", uuid, uuid[6] >> 4)
                }
            } else if uuid != test.expect {
                t.errorf("UUID mismatch: got %X, want %X", uuid, test.expect)
            }
        })
    }
}

export const ISSUE34788SRC = "\n\npackage blah\n\nfunc Blah(i int) int {\n\ta := [...]int{1, 2, 3, 4, 5, 6, 7, 8}\n\treturn a[i&7]\n}\n"

export function test_issue34788_android386_tls_sequence(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::GOARCH != "amd64" or (runtime::GOOS != "darwin" and runtime::GOOS != "linux") {
        t.skip("skipping on non-{linux,darwin}/amd64 platform")
    }
    t.parallel()
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "blah.go")
    let err = os::write_file(src, ISSUE34788SRC as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    let obj = filepath::join(tmpdir, "blah.o")
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-p=blah", "-o", obj, src)
    cmd.env = os::environ().appending_all(["GOARCH=386", "GOOS=android"])
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("failed to compile blah.go: %v, output: %s\n", err, out)
        }
    }
    cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "objdump", obj)
    let (out, oerr) = cmd.combined_output()
    if oerr != nil {
        t.fatalf("failed to objdump blah.o: %v, output: %s\n", oerr, out)
    }
    let mutable scanner = bufio::new_scanner(bytes::new_reader(out))
    while scanner.scan() {
        let line = scanner.text()
        if strings::contains(line, "R_TLS_LE") {
            t.errorf("objdump output contains unexpected R_TLS_LE reloc: %s", line)
        }
    }
}

const TEST_STRICT_DUP_GO_SRC = "\npackage main\nfunc f()\nfunc main() { f() }\n"

const TEST_STRICT_DUP_ASM_SRC1 = "\n#include \"textflag.h\"\nTEXT\t·f(SB), NOSPLIT|DUPOK, $0-0\n\tRET\n"

const TEST_STRICT_DUP_ASM_SRC2 = "\n#include \"textflag.h\"\nTEXT\t·f(SB), NOSPLIT|DUPOK, $0-0\n\tJMP\t0(PC)\n"

const TEST_STRICT_DUP_ASM_SRC3 = "\n#include \"textflag.h\"\nGLOBL ·rcon(SB), RODATA|DUPOK, $64\n"

const TEST_STRICT_DUP_ASM_SRC4 = "\n#include \"textflag.h\"\nGLOBL ·rcon(SB), RODATA|DUPOK, $32\n"

export function test_strict_dup(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let asmfiles: [struct { fname: string, payload: string }] = [struct { fname: string, payload: string } { fname: "a", payload: TEST_STRICT_DUP_ASM_SRC1 }, struct { fname: string, payload: string } { fname: "b", payload: TEST_STRICT_DUP_ASM_SRC2 }, struct { fname: string, payload: string } { fname: "c", payload: TEST_STRICT_DUP_ASM_SRC3 }, struct { fname: string, payload: string } { fname: "d", payload: TEST_STRICT_DUP_ASM_SRC4 }]
    t.parallel()
    let tmpdir = t.temp_dir()
    let mutable src = filepath::join(tmpdir, "x.go")
    let mutable err = os::write_file(src, TEST_STRICT_DUP_GO_SRC as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    for af in asmfiles {
        src = filepath::join(tmpdir, af.fname + ".s")
        err = os::write_file(src, af.payload as [byte], 0o666)
        if err != nil {
            t.fatal(err)
        }
    }
    src = filepath::join(tmpdir, "go.mod")
    err = os::write_file(src, "module teststrictdup\n" as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    let mutable cmd = go_cmd(t, "build", "-ldflags=-strictdups=1")
    cmd.dir = tmpdir
    let (mutable out, _re_3_1) = cmd.combined_output()
    err = _re_3_1
    if err != nil {
        t.errorf("linking with -strictdups=1 failed: %v\n%s", err, out as string)
    }
    if not bytes::contains(out, "mismatched payload" as [byte]) {
        t.errorf("unexpected output:\n%s", out)
    }
    cmd = go_cmd(t, "build", "-ldflags=-strictdups=2")
    cmd.dir = tmpdir
    (out, err) = cmd.combined_output()
    if err == nil {
        t.errorf("linking with -strictdups=2 did not fail")
    }
    if not (bytes::contains(out, "mismatched payload: new length" as [byte]) or bytes::contains(out, "mismatched payload: same length but different contents" as [byte])) or not bytes::contains(out, "mismatched payload: different sizes" as [byte]) {
        t.errorf("unexpected output:\n%s", out)
    }
}

const TEST_FUNC_ALIGN_SRC = "\npackage main\nimport (\n\t\"fmt\"\n)\nfunc alignPc()\nvar alignPcFnAddr uintptr\n\nfunc main() {\n\tif alignPcFnAddr % 512 != 0 {\n\t\tfmt.Printf(\"expected 512 bytes alignment, got %v\\n\", alignPcFnAddr)\n\t} else {\n\t\tfmt.Printf(\"PASS\")\n\t}\n}\n"

let test_func_align_asm_sources: {string: string} = { "arm64": "\n#include \"textflag.h\"\n\nTEXT\t·alignPc(SB),NOSPLIT, $0-0\n\tMOVD\t$2, R0\n\tPCALIGN\t$512\n\tMOVD\t$3, R1\n\tRET\n\nGLOBL\t·alignPcFnAddr(SB),RODATA,$8\nDATA\t·alignPcFnAddr(SB)/8,$·alignPc(SB)\n", "loong64": "\n#include \"textflag.h\"\n\nTEXT\t·alignPc(SB),NOSPLIT, $0-0\n\tMOVV\t$2, R4\n\tPCALIGN\t$512\n\tMOVV\t$3, R5\n\tRET\n\nGLOBL\t·alignPcFnAddr(SB),RODATA,$8\nDATA\t·alignPcFnAddr(SB)/8,$·alignPc(SB)\n" }

// test_func_align verifies that the address of a function can be aligned
// with a specific value on arm64 and loong64.
export function test_func_align(mutable t: &testing::T) {
    let test_func_align_asm_src = test_func_align_asm_sources[runtime::GOARCH]
    if test_func_align_asm_src.length() == 0 or runtime::GOOS != "linux" {
        t.skip("skipping on non-linux/{arm64,loong64} platform")
    }
    testenv::must_have_go_build(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let mutable src = filepath::join(tmpdir, "go.mod")
    let mutable err = os::write_file(src, "module cmd/link/TestFuncAlign/falign" as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    src = filepath::join(tmpdir, "falign.go")
    err = os::write_file(src, TEST_FUNC_ALIGN_SRC as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    src = filepath::join(tmpdir, "falign.s")
    err = os::write_file(src, test_func_align_asm_src as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    let mutable cmd = go_cmd(t, "build", "-o", "falign")
    cmd.dir = tmpdir
    let (mutable out, _re_4_1) = cmd.combined_output()
    err = _re_4_1
    if err != nil {
        t.errorf("build failed: %v", err)
    }
    cmd = testenv::command(t, tmpdir + "/falign")
    (out, err) = cmd.combined_output()
    if err != nil {
        t.errorf("failed to run with err %v, output: %s", err, out)
    }
    if out as string != "PASS" {
        t.errorf("unexpected output: %s\n", out)
    }
}

const TEST_FUNC_ALIGN_OPTION_SRC = "\npackage main\n//go:noinline\nfunc foo() {\n}\n//go:noinline\nfunc bar() {\n}\n//go:noinline\nfunc baz() {\n}\nfunc main() {\n\tfoo()\n\tbar()\n\tbaz()\n}\n"

// test_func_align_option verifies that the -funcalign option changes the function alignment
export function test_func_align_option(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "falign.go")
    let err = os::write_file(src, TEST_FUNC_ALIGN_OPTION_SRC as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    let align_test = function(align: uint64) {
        let exe_name = "falign.exe"
        let mutable cmd = go_cmd(t, "build", "-ldflags=-funcalign=" + strconv::format_uint(align, 10), "-o", exe_name, "falign.go")
        cmd.dir = tmpdir
        let (mutable out, mutable err) = cmd.combined_output()
        if err != nil {
            t.errorf("build failed: %v \n%s", err, out)
        }
        let exe = filepath::join(tmpdir, exe_name)
        cmd = testenv::command(t, exe)
        (out, err) = cmd.combined_output()
        if err != nil {
            t.errorf("failed to run with err %v, output: %s", err, out)
        }
        let (mutable f, _re_5_1) = objfile::open(exe)
        err = _re_5_1
        if err != nil {
            t.fatalf("failed to open file:%v\n", err)
        }
        defer f.close()
        let mutable fname: {string: boolean} = { "_main.foo": false, "_main.bar": false, "_main.baz": false }
        let (syms, _re_6_1) = f.symbols()
        err = _re_6_1
        if err != nil {
            t.errorf("failed to get symbols with err %v", err)
        }
        for s in syms {
            let mutable fn = s.name
            {
                let (_, ok) = fname[fn]
                if not ok {
                    fn = "_" + s.name
                    {
                        let (_, ok) = fname[fn]
                        if not ok {
                            continue
                        }
                    }
                }
            }
            if s.addr % align != 0 {
                t.fatalf("unaligned function: %s %x. Expected alignment: %d\n", fn, s.addr, align)
            }
            fname[fn] = true
        }
        for (k, v) in fname {
            if not v {
                t.fatalf("function %s not found\n", k)
            }
        }
    }
    align_test(16)
    align_test(32)
}

const TEST_TRAMP_SRC = "\npackage main\nimport \"fmt\"\nfunc main() {\n\tfmt.Println(\"hello\")\n\n\tdefer func(){\n\t\tif e := recover(); e == nil {\n\t\t\tpanic(\"did not panic\")\n\t\t}\n\t}()\n\tf1()\n}\n\n// Test deferreturn trampolines. See issue #39049.\nfunc f1() { defer f2() }\nfunc f2() { panic(\"XXX\") }\n"

export function test_trampoline(mutable t: &testing::T) {
    let mutable buildmodes = ["default"]
    when runtime::GOARCH is {
        "arm" | "arm64" | "loong64" => {
        }
        "ppc64le" | "ppc64" => {
            when runtime::GOOS is {
                "aix" => {
                }
                "linux" => {
                    buildmodes = buildmodes.appending("pie")
                }
                _ => {
                    t.skipf("trampoline insertion is not implemented on %s-%s", runtime::GOARCH, runtime::GOOS)
                }
            }
        }
        _ => {
            t.skipf("trampoline insertion is not implemented on %s", runtime::GOARCH)
        }
    }
    testenv::must_have_go_build(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "hello.go")
    let err = os::write_file(src, TEST_TRAMP_SRC as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    let exe = filepath::join(tmpdir, "hello.exe")
    for mode in buildmodes {
        let mutable cmd = go_cmd(t, "build", "-buildmode=" + mode, "-ldflags=-debugtramp=2", "-o", exe, src)
        let (mutable out, mutable err) = cmd.combined_output()
        if err != nil {
            t.fatalf("build (%s) failed: %v\n%s", mode, err, out)
        }
        cmd = testenv::command(t, exe)
        (out, err) = cmd.combined_output()
        if err != nil {
            t.errorf("executable failed to run (%s): %v\n%s", mode, err, out)
        }
        if out as string != "hello\n" {
            t.errorf("unexpected output (%s):\n%s", mode, out)
        }
        (out, err) = testenv::command(t, testenv::go_tool_path(t), "tool", "nm", exe).combined_output()
        if err != nil {
            t.errorf("nm failure: %s\n%s\n", err, out as string)
        }
        {
            let (ok, _) = regexp::match("T runtime.deferreturn(\\+0)?-tramp0", out)
            if not ok {
                t.errorf("Trampoline T runtime.deferreturn(+0)?-tramp0 is missing")
            }
        }
    }
}

const TEST_TRAMP_CGO_SRC = "\npackage main\n\n// #include <stdio.h>\n// void CHello() { printf(\"hello\\n\"); fflush(stdout); }\nimport \"C\"\n\nfunc main() {\n\tC.CHello()\n}\n"

export function test_trampoline_cgo(mutable t: &testing::T) {
    let mutable buildmodes = ["default"]
    when runtime::GOARCH is {
        "arm" | "arm64" | "loong64" => {
        }
        "ppc64le" | "ppc64" => {
            buildmodes = buildmodes.appending("pie")
        }
        _ => {
            t.skipf("trampoline insertion is not implemented on %s", runtime::GOARCH)
        }
    }
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "hello.go")
    let err = os::write_file(src, TEST_TRAMP_CGO_SRC as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    let exe = filepath::join(tmpdir, "hello.exe")
    for mode in buildmodes {
        let mutable cmd = go_cmd(t, "build", "-buildmode=" + mode, "-ldflags=-debugtramp=2", "-o", exe, src)
        let (mutable out, mutable err) = cmd.combined_output()
        if err != nil {
            t.fatalf("build (%s) failed: %v\n%s", mode, err, out)
        }
        cmd = testenv::command(t, exe)
        (out, err) = cmd.combined_output()
        if err != nil {
            t.errorf("executable failed to run (%s): %v\n%s", mode, err, out)
        }
        if out as string != "hello\n" and out as string != "hello\r\n" {
            t.errorf("unexpected output (%s):\n%s", mode, out)
        }
        if not testenv::can_internal_link(true) {
            continue
        }
        cmd = go_cmd(t, "build", "-buildmode=" + mode, "-ldflags=-debugtramp=2 -linkmode=internal", "-o", exe, src)
        (out, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("build (%s) failed: %v\n%s", mode, err, out)
        }
        cmd = testenv::command(t, exe)
        (out, err) = cmd.combined_output()
        if err != nil {
            t.errorf("executable failed to run (%s): %v\n%s", mode, err, out)
        }
        if out as string != "hello\n" and out as string != "hello\r\n" {
            t.errorf("unexpected output (%s):\n%s", mode, out)
        }
    }
}

export function test_index_mismatch(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_internal_link(t, testenv::no_special_build_types)
    t.parallel()
    let tmpdir = t.temp_dir()
    let a_src = filepath::join("testdata", "testIndexMismatch", "a.go")
    let b_src = filepath::join("testdata", "testIndexMismatch", "b.go")
    let m_src = filepath::join("testdata", "testIndexMismatch", "main.go")
    let a_obj = filepath::join(tmpdir, "a.o")
    let m_obj = filepath::join(tmpdir, "main.o")
    let exe = filepath::join(tmpdir, "main.exe")
    let importcfg_file = filepath::join(tmpdir, "runtime.importcfg")
    testenv::write_importcfg(t, importcfg_file, nil, "runtime")
    let importcfg_with_a_file = filepath::join(tmpdir, "witha.importcfg")
    testenv::write_importcfg(t, importcfg_with_a_file, { "a": a_obj }, "runtime")
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-importcfg=" + importcfg_file, "-p=a", "-o", a_obj, a_src)
    t.log(cmd)
    let (mutable out, mutable err) = cmd.combined_output()
    if err != nil {
        t.fatalf("compiling a.go failed: %v\n%s", err, out)
    }
    cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-importcfg=" + importcfg_with_a_file, "-p=main", "-I", tmpdir, "-o", m_obj, m_src)
    t.log(cmd)
    (out, err) = cmd.combined_output()
    if err != nil {
        t.fatalf("compiling main.go failed: %v\n%s", err, out)
    }
    cmd = link_cmd(t, "-importcfg=" + importcfg_with_a_file, "-L", tmpdir, "-o", exe, m_obj)
    t.log(cmd)
    (out, err) = cmd.combined_output()
    if err != nil {
        if runtime::GOOS == "android" and runtime::GOARCH == "arm64" {
            testenv::skip_flaky(t, 58806)
        }
        t.errorf("linking failed: %v\n%s", err, out)
    }
    cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-importcfg=" + importcfg_file, "-p=a", "-o", a_obj, b_src)
    t.log(cmd)
    (out, err) = cmd.combined_output()
    if err != nil {
        t.fatalf("compiling a.go failed: %v\n%s", err, out)
    }
    cmd = link_cmd(t, "-importcfg=" + importcfg_with_a_file, "-L", tmpdir, "-o", exe, m_obj)
    t.log(cmd)
    (out, err) = cmd.combined_output()
    if err == nil {
        t.fatalf("linking didn't fail")
    }
    if not bytes::contains(out, "fingerprint mismatch" as [byte]) {
        t.errorf("did not see expected error message. out:\n%s", out)
    }
}

export function test_p_ersrc_binutils(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if (runtime::GOARCH != "386" and runtime::GOARCH != "amd64") or runtime::GOOS != "windows" {
        t.skipf("this is only for windows/amd64 and windows/386")
    }
    t.parallel()
    let tmpdir = t.temp_dir()
    let pkgdir = filepath::join("testdata", "pe-binutils")
    let exe = filepath::join(tmpdir, "a.exe")
    let mutable cmd = go_cmd(t, "build", "-o", exe)
    cmd.dir = pkgdir
    let (out, mutable err) = cmd.combined_output()
    if err != nil {
        t.fatalf("building failed: %v, output:\n%s", err, out)
    }
    let (b, _re_7_1) = os::read_file(exe)
    err = _re_7_1
    if err != nil {
        t.fatalf("reading output failed: %v", err)
    }
    if not bytes::contains(b, "Hello Gophers!" as [byte]) {
        t.fatalf("binary does not contain expected content")
    }
}

export function test_p_ersrc_llvm(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::GOOS != "windows" {
        t.skipf("this is a windows-only test")
    }
    t.parallel()
    let tmpdir = t.temp_dir()
    let pkgdir = filepath::join("testdata", "pe-llvm")
    let exe = filepath::join(tmpdir, "a.exe")
    let mutable cmd = go_cmd(t, "build", "-o", exe)
    cmd.dir = pkgdir
    let (out, mutable err) = cmd.combined_output()
    if err != nil {
        t.fatalf("building failed: %v, output:\n%s", err, out)
    }
    let (b, _re_8_1) = os::read_file(exe)
    err = _re_8_1
    if err != nil {
        t.fatalf("reading output failed: %v", err)
    }
    if not bytes::contains(b, "resname RCDATA a.rc" as [byte]) {
        t.fatalf("binary does not contain expected content")
    }
}

export function test_content_addressable_symbols(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let src = filepath::join("testdata", "testHashedSyms", "p.go")
    let mutable cmd = go_cmd(t, "run", src)
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.errorf("command %s failed: %v\n%s", cmd, err, out)
    }
}

export function test_read_only(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let src = filepath::join("testdata", "testRO", "x.go")
    let mutable cmd = go_cmd(t, "run", src)
    let (out, err) = cmd.combined_output()
    if err == nil {
        t.errorf("running test program did not fail. output:\n%s", out)
    }
}

const TEST_ISSUE38554_SRC = "\npackage main\n\ntype T [10<<20]byte\n\n//go:noinline\nfunc f() T {\n\treturn T{} // compiler will make a large stmp symbol, but not used.\n}\n\nfunc main() {\n\tx := f()\n\tprintln(x[1])\n}\n"

export function test_issue38554(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "x.go")
    let mutable err = os::write_file(src, TEST_ISSUE38554_SRC as [byte], 0o666)
    if err != nil {
        t.fatalf("failed to write source file: %v", err)
    }
    let exe = filepath::join(tmpdir, "x.exe")
    let mutable cmd = go_cmd(t, "build", "-o", exe, src)
    let (out, _re_9_1) = cmd.combined_output()
    err = _re_9_1
    if err != nil {
        t.fatalf("build failed: %v\n%s", err, out)
    }
    let (fi, _re_10_1) = os::stat(exe)
    err = _re_10_1
    if err != nil {
        t.fatalf("failed to stat output file: %v", err)
    }
    // The test program is not much different from a helloworld, which is
    // typically a little over 1 MB. We allow 5 MB. If the bad stmp is live,
    // it will be over 10 MB.
    const WANT = 5 << 20
    {
        let got = fi.size()
        if got > WANT {
            t.errorf("binary too big: got %d, want < %d", got, WANT)
        }
    }
}

const TEST_ISSUE42396SRC = "\npackage main\n\n//go:noinline\n//go:nosplit\nfunc callee(x int) {\n}\n\nfunc main() {\n\tcallee(9)\n}\n"

export function test_issue42396(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if not platform::race_detector_supported(runtime::GOOS, runtime::GOARCH) {
        t.skip("no race detector support")
    }
    t.parallel()
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "main.go")
    let mutable err = os::write_file(src, TEST_ISSUE42396SRC as [byte], 0o666)
    if err != nil {
        t.fatalf("failed to write source file: %v", err)
    }
    let exe = filepath::join(tmpdir, "main.exe")
    let mutable cmd = go_cmd(t, "build", "-gcflags=-race", "-o", exe, src)
    let (out, _re_11_1) = cmd.combined_output()
    err = _re_11_1
    if err == nil {
        t.fatalf("build unexpectedly succeeded")
    }
    if strings::contains(out as string, "panic:") {
        t.fatalf("build should not fail with panic:\n%s", out)
    }
    const WANT = "reference to undefined builtin"
    if not strings::contains(out as string, WANT) {
        t.fatalf("error message incorrect: expected it to contain %q but instead got:\n%s\n", WANT, out)
    }
}

const TEST_LARGE_RELOC_SRC = "\npackage main\n\nvar x = [1<<25]byte{1<<23: 23, 1<<24: 24}\n\nvar addr = [...]*byte{\n\t&x[1<<23-1],\n\t&x[1<<23],\n\t&x[1<<23+1],\n\t&x[1<<24-1],\n\t&x[1<<24],\n\t&x[1<<24+1],\n}\n\nfunc main() {\n\t// check relocations in instructions\n\tcheck(x[1<<23-1], 0)\n\tcheck(x[1<<23], 23)\n\tcheck(x[1<<23+1], 0)\n\tcheck(x[1<<24-1], 0)\n\tcheck(x[1<<24], 24)\n\tcheck(x[1<<24+1], 0)\n\n\t// check absolute address relocations in data\n\tcheck(*addr[0], 0)\n\tcheck(*addr[1], 23)\n\tcheck(*addr[2], 0)\n\tcheck(*addr[3], 0)\n\tcheck(*addr[4], 24)\n\tcheck(*addr[5], 0)\n}\n\nfunc check(x, y byte) {\n\tif x != y {\n\t\tpanic(\"FAIL\")\n\t}\n}\n"

export function test_large_reloc(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "x.go")
    let mutable err = os::write_file(src, TEST_LARGE_RELOC_SRC as [byte], 0o666)
    if err != nil {
        t.fatalf("failed to write source file: %v", err)
    }
    let mutable cmd = go_cmd(t, "run", src)
    let (mutable out, _re_12_1) = cmd.combined_output()
    err = _re_12_1
    if err != nil {
        t.errorf("build failed: %v. output:\n%s", err, out)
    }
    if testenv::has_cgo() {
        cmd = go_cmd(t, "run", "-ldflags=-linkmode=external", src)
        (out, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("build failed: %v. output:\n%s", err, out)
        }
    }
}

export function test_unlinkable_obj(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    if true {
        t.skip("TODO(mdempsky): Fix ICE when importing unlinkable objects for GOEXPERIMENT=unified")
    }
    let tmpdir = t.temp_dir()
    let x_src = filepath::join(tmpdir, "x.go")
    let p_src = filepath::join(tmpdir, "p.go")
    let x_obj = filepath::join(tmpdir, "x.o")
    let p_obj = filepath::join(tmpdir, "p.o")
    let exe = filepath::join(tmpdir, "x.exe")
    let importcfgfile = filepath::join(tmpdir, "importcfg")
    testenv::write_importcfg(t, importcfgfile, { "p": p_obj })
    let mutable err = os::write_file(x_src, "package main\nimport _ \"p\"\nfunc main() {}\n" as [byte], 0o666)
    if err != nil {
        t.fatalf("failed to write source file: %v", err)
    }
    err = os::write_file(p_src, "package p\n" as [byte], 0o666)
    if err != nil {
        t.fatalf("failed to write source file: %v", err)
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-importcfg=" + importcfgfile, "-o", p_obj, p_src)
    let (mutable out, _re_13_1) = cmd.combined_output()
    err = _re_13_1
    if err != nil {
        t.fatalf("compile p.go failed: %v. output:\n%s", err, out)
    }
    cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-importcfg=" + importcfgfile, "-p=main", "-o", x_obj, x_src)
    (out, err) = cmd.combined_output()
    if err != nil {
        t.fatalf("compile x.go failed: %v. output:\n%s", err, out)
    }
    cmd = link_cmd(t, "-importcfg=" + importcfgfile, "-o", exe, x_obj)
    (out, err) = cmd.combined_output()
    if err == nil {
        t.fatalf("link did not fail")
    }
    if not bytes::contains(out, "unlinkable object" as [byte]) {
        t.errorf("did not see expected error message. out:\n%s", out)
    }
    cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-importcfg=" + importcfgfile, "-p=p", "-o", p_obj, p_src)
    (out, err) = cmd.combined_output()
    if err != nil {
        t.fatalf("compile p.go failed: %v. output:\n%s", err, out)
    }
    cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-importcfg=" + importcfgfile, "-o", x_obj, x_src)
    (out, err) = cmd.combined_output()
    if err != nil {
        t.fatalf("compile failed: %v. output:\n%s", err, out)
    }
    cmd = link_cmd(t, "-importcfg=" + importcfgfile, "-o", exe, x_obj)
    (out, err) = cmd.combined_output()
    if err != nil {
        t.errorf("link failed: %v. output:\n%s", err, out)
    }
}

export function test_ext_link_cmdline_determinism(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    t.parallel()
    let test_src = "\npackage main\nimport \"C\"\n//export F1\nfunc F1() {}\n//export F2\nfunc F2() {}\n//export F3\nfunc F3() {}\nfunc main() {}\n"
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "x.go")
    {
        let err = os::write_file(src, test_src as [byte], 0o666)
        if err != nil {
            t.fatal(err)
        }
    }
    let exe = filepath::join(tmpdir, "x.exe")
    let linktmp = filepath::join(tmpdir, "linktmp")
    {
        let err = os::mkdir(linktmp, 0o777)
        if err != nil {
            t.fatal(err)
        }
    }
    let ldflags = "-ldflags=-v -linkmode=external -tmpdir=" + linktmp
    let mutable out0: [byte] = nil
    let mutable full_out0: [byte] = nil
    {
        let mutable i = 0
        while i < 5 {
            let mutable cmd = go_cmd(t, "build", ldflags, "-x", "-o", exe, src)
            let (full_out, err) = cmd.combined_output()
            let mutable out = full_out
            if err != nil {
                t.fatalf("build failed: %v, output:\n%s", err, out)
            }
            {
                let err = os::remove(exe)
                if err != nil {
                    t.fatal(err)
                }
            }
            let j = bytes::index(out, "\nhost link:" as [byte])
            if j == -1 {
                t.fatalf("host link step not found, output:\n%s", out)
            }
            out = out[j + 1..]
            let k = bytes::index(out, "\n" as [byte])
            if k == -1 {
                t.fatalf("no newline after host link, output:\n%s", out)
            }
            out = out[..<k]
            let mutable fs = bytes::fields(out)
            for (i, f) in fs {
                if bytes::equal(f, "\"-o\"" as [byte]) and i + 1 < fs.length() {
                    fs[i + 1] = "a.out" as [byte]
                    break
                }
            }
            out = bytes::join(fs, [' '])
            if i == 0 {
                out0 = out
                full_out0 = full_out
                i += 1
                continue
            }
            if not bytes::equal(out0, out) {
                t.fatalf("output differ:\n%s\n==========\n%s\n\nfull output:\n%s\n==========\n%s", out0, out, full_out0, full_out)
            }
            i += 1
        }
    }
}

// test_response_file tests that creating a response file to pass to the
// external linker works correctly.
export function test_response_file(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "x.go")
    {
        let err = os::write_file(src, "package main; import \"C\"; func main() {}" as [byte], 0o666)
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", "output", "x.go")
    cmd.dir = tmpdir
    let mutable sb = strings::Builder {}
    sb.write_string("'-ldflags=all=\"-extldflags=")
    {
        let mutable i = 0
        while i < sys::EXEC_ARG_LENGTH_LIMIT / "-g".length() {
            if i > 0 {
                sb.write_string(" ")
            }
            sb.write_string("-g")
            i += 1
        }
    }
    sb.write_string("\"'")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GOFLAGS=" + sb.string())
    let (out, err) = cmd.combined_output()
    if out.length() > 0 {
        t.logf("%s", out)
    }
    if err != nil {
        t.error(err)
    }
}

export function test_dynimport_var(mutable t: &testing::T) {
    if runtime::GOOS != "darwin" {
        t.skip("skip on non-darwin platform")
    }
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let exe = filepath::join(tmpdir, "a.exe")
    let src = filepath::join("testdata", "dynimportvar", "main.go")
    for mode in (([string]) { "internal", "external" }) {
        let mutable cmd = go_cmd(t, "build", "-ldflags=-linkmode=" + mode, "-o", exe, src)
        let (mutable out, mutable err) = cmd.combined_output()
        if err != nil {
            t.fatalf("build (linkmode=%s) failed: %v\n%s", mode, err, out)
        }
        cmd = testenv::command(t, exe)
        (out, err) = cmd.combined_output()
        if err != nil {
            t.errorf("executable failed to run (%s): %v\n%s", mode, err, out)
        }
    }
}

const HELLO_SRC = "\npackage main\nvar X = 42\nvar Y int\nfunc main() { println(\"hello\", X, Y) }\n"

export function test_flag_s(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let exe = filepath::join(tmpdir, "a.exe")
    let src = filepath::join(tmpdir, "a.go")
    let err = os::write_file(src, HELLO_SRC as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    let mutable modes = ["auto"]
    if testenv::has_cgo() {
        modes = modes.appending("external")
    }
    let syms = ["main.main", "main.X", "main.Y"]
    for mode in modes {
        let mutable cmd = go_cmd(t, "build", "-ldflags=-s -linkmode=" + mode, "-o", exe, src)
        let (mutable out, mutable err) = cmd.combined_output()
        if err != nil {
            t.fatalf("build (linkmode=%s) failed: %v\n%s", mode, err, out)
        }
        cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "nm", exe)
        (out, err) = cmd.combined_output()
        if err != nil {
            {
                let (_, ok) = errors::as_type<&exec::ExitError>(err)
                if not ok {
                    t.errorf("(mode=%s) go tool nm failed: %v\n%s", mode, err, out)
                }
            }
        }
        for s in syms {
            if bytes::contains(out, s as [byte]) {
                t.errorf("(mode=%s): unexpected symbol %s", mode, s)
            }
        }
    }
}

export function test_rand_layout(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "hello.go")
    let err = os::write_file(src, trivial_src as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    let mutable syms: [string; 2] = ([string; 2])::zero()
    for (i, seed) in (([string]) { "123", "456" }) {
        let exe = filepath::join(tmpdir, "hello" + seed + ".exe")
        let mutable cmd = go_cmd(t, "build", "-ldflags=-randlayout=" + seed, "-o", exe, src)
        let (mutable out, mutable err) = cmd.combined_output()
        if err != nil {
            t.fatalf("seed=%v: build failed: %v\n%s", seed, err, out)
        }
        cmd = testenv::command(t, exe)
        err = cmd.run()
        if err != nil {
            t.fatalf("seed=%v: executable failed to run: %v\n%s", seed, err, out)
        }
        cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "nm", exe)
        (out, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("seed=%v: fail to run \"go tool nm\": %v\n%s", seed, err, out)
        }
        syms[i] = out as string
    }
    if syms[0] == syms[1] {
        t.errorf("randlayout with different seeds produced same layout:\n%s\n===\n\n%s", syms[0], syms[1])
    }
}

export function test_check_linkname(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let tests: [struct { src: string, ok: boolean }] = [
        struct { src: string, ok: boolean } { src: "ok.go", ok: true },
        struct { src: string, ok: boolean } { src: "push.go", ok: true },
        struct { src: string, ok: boolean } { src: "textvar", ok: true },
        struct { src: string, ok: boolean } { src: "coro.go", ok: false },
        struct { src: string, ok: boolean } { src: "coro_var.go", ok: false },
        struct { src: string, ok: boolean } { src: "coro_asm", ok: false },
        struct { src: string, ok: boolean } { src: "coro2.go", ok: false },
        struct { src: string, ok: boolean } { src: "builtin.go", ok: false },
        struct { src: string, ok: boolean } { src: "systemstack.go", ok: not buildcfg::experiment.flags.regabi_wrappers },
        struct { src: string, ok: boolean } { src: "addmoduledata.go", ok: false },
        struct { src: string, ok: boolean } { src: "freegc.go", ok: false },
        struct { src: string, ok: boolean } { src: "fastrand.go", ok: true },
        struct { src: string, ok: boolean } { src: "badlinkname.go", ok: true }
    ]
    for test in tests {
        t.run(test.src, function(mutable t: &testing::T) {
            t.parallel()
            let src = "./testdata/linkname/" + test.src
            let exe = filepath::join(tmpdir, test.src + ".exe")
            let mutable cmd = go_cmd(t, "build", "-o", exe, src)
            let (out, err) = cmd.combined_output()
            if test.ok and err != nil {
                t.errorf("build failed unexpectedly: %v:\n%s", err, out)
            }
            if not test.ok and err == nil {
                t.errorf("build succeeded unexpectedly: %v:\n%s", err, out)
            }
        })
    }
}

export function test_linkname_bss(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let src = filepath::join("testdata", "linkname", "sched.go")
    let exe = filepath::join(tmpdir, "sched.exe")
    let mutable cmd = go_cmd(t, "build", "-o", exe, src)
    let (mutable out, mutable err) = cmd.combined_output()
    if err != nil {
        t.fatalf("build failed unexpectedly: %v:\n%s", err, out)
    }
    let (mutable f, _re_14_1) = objfile::open(exe)
    err = _re_14_1
    if err != nil {
        t.fatalf("fail to open executable: %v", err)
    }
    defer f.close()
    let (syms, _re_15_1) = f.symbols()
    err = _re_15_1
    if err != nil {
        t.fatalf("fail to get symbols: %v", err)
    }
    let mutable found = false
    for s in syms {
        if s.name == "runtime.sched" or s.name == "_runtime.sched" {
            found = true
            if s.size < 100 {
                t.errorf("runtime.sched symbol size too small: want > 100, got %d", s.size)
            }
        }
    }
    if not found {
        t.errorf("runtime.sched symbol not found")
    }
    cmd = testenv::command(t, exe)
    (out, err) = cmd.combined_output()
    if err != nil {
        t.errorf("executable failed to run: %v\n%s", err, out)
    }
}

// set_value_from_bytes copies from a [byte] to a variable.
// This is used to get correctly aligned values in TestFuncdataPlacement.
function set_value_from_bytes<T>(p: &T, s: [byte]) {
    unsafe::slice(p as unsafe::Pointer as &byte, unsafe::sizeof(*p)).copy_from(s)
}

// Test that all funcdata values are stored in the .gopclntab section.
// This is pretty ugly as there is no API for accessing this data.
// This test will have to be updated when the data formats change.
export function test_funcdata_placement(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "x.go")
    {
        let err = os::write_file(src, trivial_src as [byte], 0o444)
        if err != nil {
            t.fatal(err)
        }
    }
    let exe = filepath::join(tmpdir, "x.exe")
    let mutable cmd = go_cmd(t, "build", "-o", exe, src)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("build failed; %v, output:\n%s", err, out)
        }
    }
    let (mutable ef, _) = elf::open(exe)
    let (mutable mf, _) = macho::open(exe)
    let (mutable pf, _) = pe::open(exe)
    let (mutable xf, _) = xcoff::open(exe)
    if ef == nil and mf == nil and pf == nil and xf == nil {
        t.skip("unrecognized executable file format")
    }
    const MODDATA_SYM_NAME = "runtime.firstmoduledata"
    const GOFUNC_SYM_NAME = "go:func.*"
    let mutable pclntab: [byte] = nil
    let mutable pclntab_addr: uint64 = 0
    let mutable pclntab_end: uint64 = 0
    let mutable moddata_addr: uint64 = 0
    let mutable moddata_bytes: [byte] = nil
    let mutable gofunc_addr: uint64 = 0
    let mutable image_base: uint64 = 0
    when {
        ef != nil => {
            defer ef.close()
            let (syms, err) = ef.symbols()
            if err != nil {
                t.fatal(err)
            }
            for sym in syms {
                when sym.name is {
                    MODDATA_SYM_NAME => {
                        moddata_addr = sym.value
                    }
                    GOFUNC_SYM_NAME => {
                        gofunc_addr = sym.value
                    }
                }
            }
            for sec in ef.sections {
                if sec.section_header.name == ".gopclntab" {
                    let (data, err) = sec.data()
                    if err != nil {
                        t.fatal(err)
                    }
                    pclntab = data
                    pclntab_addr = sec.section_header.addr
                    pclntab_end = sec.section_header.addr + sec.section_header.size
                }
                if sec.section_header.flags & elf::SHF_ALLOC != 0 and moddata_addr >= sec.section_header.addr and moddata_addr < sec.section_header.addr + sec.section_header.size {
                    let (data, err) = sec.data()
                    if err != nil {
                        t.fatal(err)
                    }
                    moddata_bytes = data[moddata_addr - sec.section_header.addr..]
                }
            }
        }
        mf != nil => {
            defer mf.close()
            for sym in mf.symtab.syms {
                when sym.name is {
                    MODDATA_SYM_NAME => {
                        moddata_addr = sym.value
                    }
                    GOFUNC_SYM_NAME => {
                        gofunc_addr = sym.value
                    }
                }
            }
            for sec in mf.sections {
                if sec.section_header.name == "__gopclntab" {
                    let (data, err) = sec.data()
                    if err != nil {
                        t.fatal(err)
                    }
                    pclntab = data
                    pclntab_addr = sec.section_header.addr
                    pclntab_end = sec.section_header.addr + sec.section_header.size
                }
                if moddata_addr >= sec.section_header.addr and moddata_addr < sec.section_header.addr + sec.section_header.size {
                    let (data, err) = sec.data()
                    if err != nil {
                        t.fatal(err)
                    }
                    moddata_bytes = data[moddata_addr - sec.section_header.addr..]
                }
            }
        }
        pf != nil => {
            defer pf.close()
            when pf.optional_header is {
                &pe::OptionalHeader32 as ohdr => {
                    image_base = ohdr.image_base as uint64
                }
                &pe::OptionalHeader64 as ohdr => {
                    image_base = ohdr.image_base
                }
            }
            let mutable moddata_sym: &pe::Symbol = nil
            let mutable gofunc_sym: &pe::Symbol = nil
            let mutable pclntab_sym: &pe::Symbol = nil
            let mutable epclntab_sym: &pe::Symbol = nil
            for sym in pf.symbols {
                when sym.name is {
                    MODDATA_SYM_NAME => {
                        moddata_sym = sym
                    }
                    GOFUNC_SYM_NAME => {
                        gofunc_sym = sym
                    }
                    "runtime.pclntab" => {
                        pclntab_sym = sym
                    }
                    "runtime.epclntab" => {
                        epclntab_sym = sym
                    }
                }
            }
            if moddata_sym == nil {
                t.fatalf("could not find symbol %s", MODDATA_SYM_NAME)
            }
            if gofunc_sym == nil {
                t.fatalf("could not find symbol %s", GOFUNC_SYM_NAME)
            }
            if pclntab_sym == nil {
                t.fatal("could not find symbol runtime.pclntab")
            }
            if epclntab_sym == nil {
                t.fatal("could not find symbol runtime.epclntab")
            }
            let mutable sec = pf.sections[moddata_sym.section_number - 1]
            let (mutable data, mutable err) = sec.data()
            if err != nil {
                t.fatal(err)
            }
            moddata_bytes = data[moddata_sym.value..]
            moddata_addr = (sec.section_header.virtual_address + moddata_sym.value) as uint64
            sec = pf.sections[gofunc_sym.section_number - 1]
            gofunc_addr = (sec.section_header.virtual_address + gofunc_sym.value) as uint64
            if pclntab_sym.section_number != epclntab_sym.section_number {
                t.fatalf("runtime.pclntab section %d != runtime.epclntab section %d", pclntab_sym.section_number, epclntab_sym.section_number)
            }
            sec = pf.sections[pclntab_sym.section_number - 1]
            (data, err) = sec.data()
            if err != nil {
                t.fatal(err)
            }
            pclntab = data[pclntab_sym.value..<epclntab_sym.value]
            pclntab_addr = (sec.section_header.virtual_address + pclntab_sym.value) as uint64
            pclntab_end = (sec.section_header.virtual_address + epclntab_sym.value) as uint64
        }
        xf != nil => {
            defer xf.close()
            let mutable moddata_sym: &xcoff::Symbol = nil
            let mutable gofunc_sym: &xcoff::Symbol = nil
            let mutable pclntab_sym: &xcoff::Symbol = nil
            let mutable epclntab_sym: &xcoff::Symbol = nil
            for sym in xf.symbols {
                when sym.name is {
                    MODDATA_SYM_NAME => {
                        moddata_sym = sym
                    }
                    GOFUNC_SYM_NAME => {
                        gofunc_sym = sym
                    }
                    "runtime.pclntab" => {
                        pclntab_sym = sym
                    }
                    "runtime.epclntab" => {
                        epclntab_sym = sym
                    }
                }
            }
            if moddata_sym == nil {
                t.fatalf("could not find symbol %s", MODDATA_SYM_NAME)
            }
            if gofunc_sym == nil {
                t.fatalf("could not find symbol %s", GOFUNC_SYM_NAME)
            }
            if pclntab_sym == nil {
                t.fatal("could not find symbol runtime.pclntab")
            }
            if epclntab_sym == nil {
                t.fatal("could not find symbol runtime.epclntab")
            }
            let mutable sec = xf.sections[moddata_sym.section_number - 1]
            let (mutable data, mutable err) = sec.data()
            if err != nil {
                t.fatal(err)
            }
            moddata_bytes = data[moddata_sym.value..]
            moddata_addr = (sec.section_header.virtual_address + moddata_sym.value) as uint64
            sec = xf.sections[gofunc_sym.section_number - 1]
            gofunc_addr = (sec.section_header.virtual_address + gofunc_sym.value) as uint64
            if pclntab_sym.section_number != epclntab_sym.section_number {
                t.fatalf("runtime.pclntab section %d != runtime.epclntab section %d", pclntab_sym.section_number, epclntab_sym.section_number)
            }
            sec = xf.sections[pclntab_sym.section_number - 1]
            (data, err) = sec.data()
            if err != nil {
                t.fatal(err)
            }
            pclntab = data[pclntab_sym.value..<epclntab_sym.value]
            pclntab_addr = (sec.section_header.virtual_address + pclntab_sym.value) as uint64
            pclntab_end = (sec.section_header.virtual_address + epclntab_sym.value) as uint64
        }
        _ => {
            panic("can't happen")
        }
    }
    if pclntab.length() == 0 {
        t.fatal("could not find pclntab section")
    }
    if moddata_addr == 0 {
        t.fatalf("could not find %s symbol", MODDATA_SYM_NAME)
    }
    if gofunc_addr == 0 {
        t.fatalf("could not find %s symbol", GOFUNC_SYM_NAME)
    }
    if gofunc_addr < pclntab_addr or gofunc_addr >= pclntab_end {
        t.fatalf("%s out of range: value %#x not between %#x and %#x", GOFUNC_SYM_NAME, gofunc_addr, pclntab_addr, pclntab_end)
    }
    if moddata_bytes.length() == 0 {
        t.fatal("could not find module data")
    }
    // What a slice looks like in the object file.
    struct ModdataSlice {
        addr: uintptr,
        len: integer,
        cap: integer,
    }
    // This needs to match the struct defined in runtime/symtab.go,
    // and written out by (*Link).symtab.
    // This is not the complete moddata struct, only what we need here.
    struct ModdataType {
        pc_header: uintptr,
        funcnametab: ModdataSlice,
        cutab: ModdataSlice,
        filetab: ModdataSlice,
        pctab: ModdataSlice,
        pclntable: ModdataSlice,
        ftab: ModdataSlice,
        findfunctab: uintptr,
        minpc: uintptr,
        maxpc: uintptr,
        text: uintptr,
        etext: uintptr,
        noptrdata: uintptr,
        enoptrdata: uintptr,
        data: uintptr,
        edata: uintptr,
        bss: uintptr,
        ebss: uintptr,
        noptrbss: uintptr,
        enoptrbss: uintptr,
        covctrs: uintptr,
        ecovctrs: uintptr,
        end: uintptr,
        gcdata: uintptr,
        gcbss: uintptr,
        types: uintptr,
        etypes: uintptr,
        rodata: uintptr,
        gofunc: uintptr,
    }
    let mutable moddata = ModdataType {}
    set_value_from_bytes(&moddata, moddata_bytes)
    let ftab_addr = (moddata.ftab.addr as uint64) - image_base
    if ftab_addr < pclntab_addr or ftab_addr >= pclntab_end {
        t.fatalf("ftab address %#x not between %#x and %#x", ftab_addr, pclntab_addr, pclntab_end)
    }
    // From runtime/symtab.go and the linker function writePCToFunc.
    struct Functab {
        entryoff: uint32,
        funcoff: uint32,
    }
    let ftab_len = moddata.ftab.len - 1
    let ftab = ([Functab])::with_length(ftab_len)
    ftab.copy_from(unsafe::slice((&pclntab[ftab_addr - pclntab_addr]) as unsafe::Pointer as &Functab, ftab_len))
    let ftab_base = (moddata.pclntable.addr as uint64) - image_base
    // From runtime/runtime2.go _func and the linker function writeFuncs.
    struct FuncEntry {
        entry_off: uint32,
        name_off: int32,
        args: int32,
        deferreturn: uint32,
        pcsp: uint32,
        pcfile: uint32,
        pcln: uint32,
        npcdata: uint32,
        cu_offset: uint32,
        start_line: int32,
        func_id: abi::FuncID,
        flag: abi::FuncFlag,
        _: [byte; 1],
        nfuncdata: uint8,
    }
    for (i, ftab_entry) in ftab {
        let func_addr = ftab_base + (ftab_entry.funcoff as uint64)
        if func_addr < pclntab_addr or func_addr >= pclntab_end {
            t.errorf("ftab entry %d address %#x not between %#x and %#x", i, func_addr, pclntab_addr, pclntab_end)
            continue
        }
        let mutable fe = FuncEntry {}
        set_value_from_bytes(&fe, pclntab[func_addr - pclntab_addr..])
        let funcdata_vals = func_addr + (unsafe::sizeof(fe) as uint64) + ((fe.npcdata * 4) as uint64)
        {
            let mutable j: byte = 0
            while j < fe.nfuncdata {
                let mutable funcdata_val: uint32 = 0
                set_value_from_bytes(&funcdata_val, pclntab[funcdata_vals + (j as uint64) * 4 - pclntab_addr..])
                if funcdata_val == ~(0 as uint32) {
                    j += 1
                    continue
                }
                let funcdata_addr = gofunc_addr + (funcdata_val as uint64)
                if funcdata_addr < pclntab_addr or funcdata_addr >= pclntab_end {
                    t.errorf("ftab entry %d funcdata %d address %#x not between %#x and %#x", i, j, funcdata_addr, pclntab_addr, pclntab_end)
                }
                j += 1
            }
        }
    }
    if (moddata.findfunctab as uint64) - image_base < pclntab_addr or (moddata.findfunctab as uint64) - image_base >= pclntab_end {
        t.errorf("findfunctab address %#x not between %#x and %#x", moddata.findfunctab, pclntab_addr, pclntab_end)
    }
}

// Test that moduledata winds up in its own .go.module section.
export function test_moduledata_placement(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "x.go")
    {
        let err = os::write_file(src, trivial_src as [byte], 0o444)
        if err != nil {
            t.fatal(err)
        }
    }
    let exe = filepath::join(tmpdir, "x.exe")
    let mutable cmd = go_cmd(t, "build", "-o", exe, src)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("build failed; %v, output:\n%s", err, out)
        }
    }
    let (mutable ef, _) = elf::open(exe)
    let (mutable mf, _) = macho::open(exe)
    let (mutable pf, _) = pe::open(exe)
    let (mutable xf, _) = xcoff::open(exe)
    if ef == nil and mf == nil and pf == nil and xf == nil {
        t.skip("unrecognized executable file format")
    }
    const MODDATA_SYM_NAME = "runtime.firstmoduledata"
    when {
        ef != nil => {
            defer ef.close()
            let (syms, err) = ef.symbols()
            if err != nil {
                t.fatal(err)
            }
            for sym in syms {
                if sym.name == MODDATA_SYM_NAME {
                    let sec = ef.sections[sym.section]
                    if sec.section_header.name != ".go.module" {
                        t.errorf("moduledata in section %s, not .go.module", sec.section_header.name)
                    }
                    if sym.value != sec.section_header.addr {
                        t.errorf("moduledata address %#x != section start address %#x", sym.value, sec.section_header.addr)
                    }
                    break
                }
            }
        }
        mf != nil => {
            defer mf.close()
            for sym in mf.symtab.syms {
                if sym.name == MODDATA_SYM_NAME {
                    if sym.sect == 0 {
                        t.error("moduledata not in a section")
                    } else {
                        let sec = mf.sections[sym.sect - 1]
                        if sec.section_header.name != "__go_module" {
                            t.errorf("moduledata in section %s, not __go.module", sec.section_header.name)
                        }
                        if sym.value != sec.section_header.addr {
                            t.errorf("moduledata address %#x != section start address %#x", sym.value, sec.section_header.addr)
                        }
                    }
                    break
                }
            }
        }
        pf != nil | xf != nil => {
            if pf != nil {
                defer pf.close()
            }
            if xf != nil {
                defer xf.close()
            }
        }
    }
}

const TYPE_SRC = "\npackage main\n\nimport (\n\t\"fmt\"\n\t\"unsafe\"\n)\n\ntype MyInt int\n\nvar vals = []any{\n\t0,\n\t0.1,\n\t\"\",\n\tMyInt(0),\n\tstruct{ f int }{0},\n\tfunc() {},\n}\n\nvar global int\n\nfunc main() {\n\tfmt.Printf(\"global %#x\\n\", &global)\n\tfor _, v := range vals {\n\t\t// Unsafe assumption: the first word of a value\n\t\t// of type any is the type descriptor.\n\t\ttd := *(*uintptr)(unsafe.Pointer(&v))\n\t\tfmt.Printf(\"%#x\\n\", td)\n\t}\n}\n"

// Test that type data is stored in the types section.
export function test_type_placement(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    t.parallel()
    let tmpdir = t.temp_dir()
    let src = filepath::join(tmpdir, "x.go")
    {
        let err = os::write_file(src, TYPE_SRC as [byte], 0o444)
        if err != nil {
            t.fatal(err)
        }
    }
    let exe = filepath::join(tmpdir, "x.exe")
    let mutable cmd = go_cmd(t, "build", "-o", exe, src)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("build failed; %v, output:\n%s", err, out)
        }
    }
    cmd = testenv::command(t, exe)
    let mutable stdout = strings::Builder {}
    let mutable stderr = strings::Builder {}
    cmd.stdout = &stdout
    cmd.stderr = &stderr
    {
        let err = cmd.run()
        if err != nil {
            t.fatalf("running test program failed: %v, stdout:\n%s\nstderr:\n%s", err, &stdout, &stderr)
        }
    }
    let stderr_string = stderr.string()
    if stderr_string != "" {
        t.fatalf("running test program printed to stderr:\n%s", stderr_string)
    }
    t.logf("\n%s", &stdout)
    let mutable global_exe_addr: uint64 = 0
    let mutable addrs: [uint64] = nil
    let mutable global_next = false
    for s in strings::fields_seq(stdout.string()) {
        if global_next {
            let (v, err) = strconv::parse_uint(s, 0, 64)
            if err != nil {
                t.errorf("failed to parse test program output %s: %v", s, err)
            }
            global_exe_addr = v
            global_next = false
        } else if s == "global" {
            global_next = true
        } else {
            let (addr, err) = strconv::parse_uint(s, 0, 64)
            if err != nil {
                t.errorf("failed to parse test program output %q: %v", s, err)
            }
            addrs = addrs.appending(addr)
        }
    }
    let (mutable ef, _) = elf::open(exe)
    let (mutable mf, _) = macho::open(exe)
    let (mutable pf, _) = pe::open(exe)
    let (mutable xf, _) = xcoff::open(exe)
    if ef == nil and mf == nil and pf == nil and xf == nil {
        t.skip("unrecognized executable file format")
    }
    const GLOBAL_NAME = "main.global"
    let mutable type_start: uint64 = 0
    let mutable type_end: uint64 = 0
    let mutable global_obj_addr: uint64 = 0
    when {
        ef != nil => {
            defer ef.close()
            for sec in ef.sections {
                if sec.section_header.name == ".go.type" {
                    type_start = sec.section_header.addr
                    type_end = sec.section_header.addr + sec.section_header.size
                    break
                }
            }
            let (syms, err) = ef.symbols()
            if err != nil {
                t.fatal(err)
            }
            if type_start == 0 and type_end == 0 {
                for sym in syms {
                    when sym.name is {
                        "runtime.types" => {
                            type_start = sym.value
                        }
                        "runtime.etypes" => {
                            type_end = sym.value
                        }
                    }
                }
            }
            for sym in syms {
                if sym.name == GLOBAL_NAME {
                    global_obj_addr = sym.value
                    break
                }
            }
        }
        mf != nil => {
            defer mf.close()
            for sec in mf.sections {
                if sec.section_header.name == "__go_type" {
                    type_start = sec.section_header.addr
                    type_end = sec.section_header.addr + sec.section_header.size
                    break
                }
            }
            for sym in mf.symtab.syms {
                if sym.name == GLOBAL_NAME {
                    global_obj_addr = sym.value
                    break
                }
            }
        }
        pf != nil => {
            defer pf.close()
            let mutable image_base: uint64 = 0
            when pf.optional_header is {
                &pe::OptionalHeader32 as ohdr => {
                    image_base = ohdr.image_base as uint64
                }
                &pe::OptionalHeader64 as ohdr => {
                    image_base = ohdr.image_base
                }
            }
            let mutable type_sym: &pe::Symbol = nil
            let mutable e_type_sym: &pe::Symbol = nil
            for sym in pf.symbols {
                when sym.name is {
                    "runtime.types" => {
                        type_sym = sym
                    }
                    "runtime.etypes" => {
                        e_type_sym = sym
                    }
                    GLOBAL_NAME => {
                        let global_sec = pf.sections[sym.section_number - 1]
                        global_obj_addr = image_base + ((global_sec.section_header.virtual_address + sym.value) as uint64)
                    }
                }
            }
            if type_sym == nil {
                t.fatal("could not find symbol runtime.types")
            }
            if e_type_sym == nil {
                t.fatal("could not find symbol runtime.etypes")
            }
            if type_sym.section_number != e_type_sym.section_number {
                t.fatalf("runtime.types section %d != runtime.etypes section %d", type_sym.section_number, e_type_sym.section_number)
            }
            let sec = pf.sections[type_sym.section_number - 1]
            type_start = image_base + ((sec.section_header.virtual_address + type_sym.value) as uint64)
            type_end = image_base + ((sec.section_header.virtual_address + e_type_sym.value) as uint64)
        }
        xf != nil => {
            defer xf.close()
            let mutable type_sym: &xcoff::Symbol = nil
            let mutable e_type_sym: &xcoff::Symbol = nil
            for sym in xf.symbols {
                when sym.name is {
                    "runtime.types" => {
                        type_sym = sym
                    }
                    "runtime.etypes" => {
                        e_type_sym = sym
                    }
                    GLOBAL_NAME => {
                        let global_sec = xf.sections[sym.section_number - 1]
                        global_obj_addr = (global_sec.section_header.virtual_address + sym.value) as uint64
                    }
                }
            }
            if type_sym == nil {
                t.fatal("could not find symbol runtime.types")
            }
            if e_type_sym == nil {
                t.fatal("could not find symbol runtime.etypes")
            }
            if type_sym.section_number != e_type_sym.section_number {
                t.fatalf("runtime.types section %d != runtime.etypes section %d", type_sym.section_number, e_type_sym.section_number)
            }
            let sec = xf.sections[type_sym.section_number - 1]
            type_start = (sec.section_header.virtual_address + type_sym.value) as uint64
            type_end = (sec.section_header.virtual_address + e_type_sym.value) as uint64
        }
    }
    if type_start == 0 or type_end == 0 {
        t.fatalf("failed to find type descriptor addresses; found %#x to %#x", type_start, type_end)
    }
    t.logf("type start: %#x type end: %#x", type_start, type_end)
    let mutable offset = global_exe_addr - global_obj_addr
    t.logf("execution offset: %#x", offset)
    if runtime::GOOS == "aix" {
        offset = 0
    }
    for addr in addrs {
        addr -= offset
        if addr < type_start or addr >= type_end {
            t.errorf("type descriptor address %#x out of range: not between %#x and %#x", addr, type_start, type_end)
        }
    }
}
