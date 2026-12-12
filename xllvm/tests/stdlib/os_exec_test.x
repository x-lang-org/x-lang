// os/exec acceptance tests.
//
// The quoting cases are syscall's TestEscapeArg / makeCmdLine tables from
// src/syscall/exec_windows_test.go (Go @ 24e8bc0b); the behavioural cases are
// os/exec's TestOutput, TestCombinedOutput, TestRun, TestExitStatus,
// TestString, TestNoPath and the lp_windows lookPath cases, restricted to
// commands every Windows installation provides (cmd.exe, echo, exit, dir).
//
// Deviations the assertions encode:
//   * Start is synchronous: start() returns after the child exited, and every
//     Cmd's exit_code() is readable immediately.
//   * Output captures stderr as well; on failure the bytes are on
//     result.stderr (Go's ExitError.Stderr).  With no stderr there is no way to
//     tell a command that wrote nothing from one that failed, so the
//     behavioural checks use stdout-only children except the ExitError case.
//   * Commands are not resolved at construction (exec.command does not
//     LookPath), so "cmd" runs through the child's PATH lookup.
//   * Every spawned child is a short `cmd /c ...`; none reads stdin.
//
// Deferred: Stdin, the *Pipe methods, ExtraFiles, SysProcAttr,
// Process.Kill/Signal/Release, CommandContext (see library/stdlib/os/exec.x).

import std.os.exec
import std.strings
import std.strconv
import std.io

// ---- small helpers ---------------------------------------------------------

let mut failures = 0

function bool_text(b: boolean) -> string {
    if b {
        return "true"
    }
    return "false"
}

function q(s: string) -> string {
    return "\"" + s + "\""
}

function fail(what: string) {
    failures = failures + 1
    println("FAIL " + what)
}

function check_pair(what: string, got: string, want: string) {
    if got != want {
        fail(what + " = " + q(got) + ", want " + q(want))
    }
}

function check_bool(what: string, got: boolean, want: boolean) {
    // X cannot compare booleans with == / !=; branch instead.
    let differ = true
    if got {
        if want {
            differ = false
        }
    } else {
        if !want {
            differ = false
        }
    }
    if differ {
        fail(what + " = " + bool_text(got) + ", want " + bool_text(want))
    }
}

function check_int(what: string, got: integer, want: integer) {
    if got != want {
        fail(what + " = " + strconv.itoa(got) + ", want " + strconv.itoa(want))
    }
}

// bytes_text renders a byte list as decimal values so a mismatch names the
// exact byte.
function bytes_text(bytes: [integer]) -> string {
    let out = ""
    let mut i = 0
    while i < bytes.length() {
        if i > 0 {
            out = out + " "
        }
        out = out + strconv.itoa(bytes[i])
        i = i + 1
    }
    return "[" + out + "]"
}

function check_bytes(what: string, got: [integer], want: [integer]) {
    let mut same = true
    if got.length() != want.length() {
        same = false
    } else {
        let mut i = 0
        while i < got.length() {
            if got[i] != want[i] {
                same = false
            }
            i = i + 1
        }
    }
    if !same {
        fail(what + " = " + bytes_text(got) + ", want " + bytes_text(want))
    }
}

function ascii_text(bytes: [integer]) -> string {
    return strings.from_bytes(bytes, 0, bytes.length())
}

// args2 / args3 / args4 build argv lists for the behavioural cases.
function args2(a: string, b: string) -> [string] {
    let out: [string] = []
    out.push(a)
    out.push(b)
    return out
}

function args3(a: string, b: string, third: string) -> [string] {
    let out: [string] = []
    out.push(a)
    out.push(b)
    out.push(third)
    return out
}

function args4(a: string, b: string, third: string, d: string) -> [string] {
    let out: [string] = []
    out.push(a)
    out.push(b)
    out.push(third)
    out.push(d)
    return out
}

// ---- syscall TestEscapeArg ------------------------------------------------

function check_escape(input: string, want: string) {
    let got = exec.escape_arg(input)
    if got != want {
        fail("EscapeArg(" + q(input) + ") = " + q(got) + ", want " + q(want))
    }
}

function test_escape_arg() {
    check_escape("", "\"\"")
    check_escape("a", "a")
    check_escape(" ", "\" \"")
    check_escape("\\", "\\")
    check_escape("\"", "\\\"")
    check_escape("\\\"", "\\\\\\\"")
    check_escape("\\\\\"", "\\\\\\\\\\\"")
    check_escape("\\\\ ", "\"\\\\ \"")
    check_escape(" \\\\", "\" \\\\\\\\\"")
    check_escape("a ", "\"a \"")
    check_escape("C:\\", "C:\\")
    check_escape("C:\\Program Files (x32)\\Common\\", "\"C:\\Program Files (x32)\\Common\\\\\"")
    check_escape("C:\\Users\\Igor\\", "C:\\Users\\Igor\\")
    check_escape("Andrey\\file", "Andrey\\file")
    check_escape("C:\\Windows\\temp", "C:\\Windows\\temp")
    check_escape("c:\\temp\\newfile", "c:\\temp\\newfile")
    check_escape("\\\\?\\C:\\Windows", "\\\\?\\C:\\Windows")
    check_escape("\\\\?\\", "\\\\?\\")
    check_escape("\\\\.\\C:\\Windows\\", "\\\\.\\C:\\Windows\\")
    check_escape("\\\\server\\share\\file", "\\\\server\\share\\file")
    check_escape("\\\\newserver\\tempshare\\really.txt", "\\\\newserver\\tempshare\\really.txt")
    println("escapearg ok")
}

// ---- syscall makeCmdLine (joined through command_line) --------------------

function test_command_line() {
    let one: [string] = []
    one.push("a")
    check_pair("makeCmdLine([a])", exec.command_line(one), "a")

    let two: [string] = []
    two.push("a")
    two.push("b cmd")
    check_pair("makeCmdLine([a, b cmd])", exec.command_line(two), "a \"b cmd\"")

    let three: [string] = []
    three.push("cmd.exe")
    three.push("/c")
    three.push("echo")
    check_pair("makeCmdLine(cmd /c echo)", exec.command_line(three), "cmd.exe /c echo")

    let quoted: [string] = []
    quoted.push("prog")
    quoted.push("a\"b")
    check_pair("makeCmdLine(prog, a\"b)", exec.command_line(quoted), "prog a\\\"b")

    let spaced: [string] = []
    spaced.push("C:\\Program Files\\app.exe")
    spaced.push("--flag")
    check_pair("makeCmdLine(quoted path)", exec.command_line(spaced), "\"C:\\Program Files\\app.exe\" --flag")
    println("cmdline ok")
}

// ---- Cmd.String -----------------------------------------------------------

function test_string() {
    let cmd = exec.command("cmd.exe", args3("/c", "echo", "hello"))
    check_pair("Cmd.String", cmd.string(), "cmd.exe /c echo hello")

    // Go's TestStringPathNotResolved: a Cmd built with a bare name reports the
    // name, not a resolved path.
    let bare = exec.command("cmd_test_bare_name", args4("/c", "echo", "x", "y"))
    check_pair("Cmd.String unresolved", bare.string(), "cmd_test_bare_name /c echo x y")

    // Args includes argv[0].
    check_int("Cmd.Args length", cmd.args.length(), 4)
    check_pair("Cmd.Args[0]", cmd.args[0], "cmd.exe")
    check_pair("Cmd.Path", cmd.path, "cmd.exe")
    println("string ok")
}

// ---- Output ---------------------------------------------------------------

function test_output() {
    let cmd = exec.command("cmd.exe", args3("/c", "echo", "hello"))
    let r = cmd.output()
    let mut errnull = false
    if r.err == null {
        errnull = true
    }
    check_bool("Output error is nil", errnull, true)
    check_bytes("Output bytes", r.output, [104, 101, 108, 108, 111, 13, 10])
    check_int("Output exit code", cmd.exit_code(), 0)
    println("output ok")
}

// ---- CombinedOutput -------------------------------------------------------

function test_combined_output() {
    let cmd = exec.command("cmd.exe", args3("/c", "echo", "out & echo err 1>&2"))
    let r = cmd.combined_output()
    let text = ascii_text(r.output)
    check_bool("CombinedOutput contains out", strings.contains(text, "out"), true)
    check_bool("CombinedOutput contains err", strings.contains(text, "err"), true)
    let mut errnull = false
    if r.err == null {
        errnull = true
    }
    check_bool("CombinedOutput error is nil", errnull, true)
    println("combined ok")
}

// ---- Run and exit status --------------------------------------------------

function test_run() {
    let cmd = exec.command("cmd.exe", args3("/c", "exit", "0"))
    let e = cmd.run()
    let mut errnull = false
    if e == null {
        errnull = true
    }
    check_bool("Run exit 0 error is nil", errnull, true)
    check_int("Run exit 0 code", cmd.exit_code(), 0)

    let bad = exec.command("cmd.exe", args3("/c", "exit", "3"))
    let eb = bad.run()
    let mut has = false
    if eb != null {
        has = true
    }
    check_bool("Run exit 3 error is set", has, true)
    check_pair("Run exit 3 message", eb.error(), "exit status 3")
    check_int("Run exit 3 code", bad.exit_code(), 3)
    check_bool("is_exit_error(exit 3)", exec.is_exit_error(eb), true)

    // Start is synchronous, so exit_code is already set when start returns.
    let s = exec.command("cmd.exe", args3("/c", "exit", "0"))
    let es = s.start()
    let mut esnull = false
    if es == null {
        esnull = true
    }
    check_bool("Start error is nil", esnull, true)
    check_int("Start code", s.exit_code(), 0)
    let ws = s.wait()
    let mut wsnull = false
    if ws == null {
        wsnull = true
    }
    check_bool("Wait after Start is nil", wsnull, true)
    println("run ok")
}

// ---- Output failure carries stderr ---------------------------------------

function test_output_stderr() {
    let cmd = exec.command("cmd.exe", args3("/c", "echo", "bad 1>&2 & exit 5"))
    let r = cmd.output()
    check_pair("Output failure message", r.err.error(), "exit status 5")
    check_int("Output failure code", cmd.exit_code(), 5)
    let text = ascii_text(r.stderr)
    check_bool("Output stderr has bad", strings.contains(text, "bad"), true)
    check_bool("is_exit_error(output)", exec.is_exit_error(r.err), true)

    let ok = exec.command("cmd.exe", args3("/c", "echo", "fine"))
    let ro = ok.output()
    check_int("Output stderr empty length", ro.stderr.length(), 0)
    println("stderr ok")
}

// ---- errors ---------------------------------------------------------------

function test_errors() {
    let cmd = exec.command("nosuchbinary-xyz", args3("/c", "echo", "x"))
    let e = cmd.run()
    let mut has = false
    if e != null {
        has = true
    }
    check_bool("missing command errors", has, true)
    check_pair("missing command message", e.error(), "exec: \"nosuchbinary-xyz\": executable file not found in %PATH%")
    check_bool("missing command is not ExitError", exec.is_exit_error(e), false)
    check_int("missing command exit code", cmd.exit_code(), -1)

    let out = exec_Error("x", exec.ErrNotFound)
    check_pair("exec_Error text", out.error(), "exec: \"x\": executable file not found in %PATH%")

    // Wait before Start is Go's `exec: not started`.
    let fresh = exec.command("cmd.exe", args3("/c", "echo", "x"))
    let ew = fresh.wait()
    let mut wn = false
    if ew != null {
        wn = true
    }
    check_bool("Wait without Start errors", wn, true)
    check_pair("Wait without Start message", ew.error(), "exec: not started")
    println("errors ok")
}

// ---- LookPath -------------------------------------------------------------

function test_look_path() {
    let found = exec.look_path("cmd")
    let mut happy = false
    if found.err == null {
        happy = true
    }
    check_bool("LookPath(cmd) succeeds", happy, true)
    let lower = strings.to_lower(found.path)
    check_bool("LookPath(cmd) ends in cmd.exe", strings.has_suffix(lower, "cmd.exe"), true)

    let missing = exec.look_path("nosuchbinary-xyz")
    let mut unhappy = false
    if missing.err != null {
        unhappy = true
    }
    check_bool("LookPath(missing) fails", unhappy, true)
    check_pair("LookPath(missing) message", missing.err.error(), "exec: \"nosuchbinary-xyz\": executable file not found in %PATH%")

    let direct = exec.look_path("C:\\Windows\\System32\\cmd.exe")
    let mut directok = false
    if direct.err == null {
        directok = true
    }
    check_bool("LookPath(path with separator) succeeds", directok, true)

    let cmdline = exec.command_looked_up("cmd", args3("/c", "echo", "looked"))
    let mut lookedok = false
    if cmdline.err == null {
        lookedok = true
    }
    check_bool("command_looked_up(cmd) succeeds", lookedok, true)
    let r = cmdline.cmd.output()
    check_bytes("command_looked_up output", r.output, [108, 111, 111, 107, 101, 100, 13, 10])
    println("lookpath ok")
}

// ---- Dir and Env ----------------------------------------------------------

function test_dir() {
    let cmd = exec.command("cmd.exe", args2("/c", "cd"))
    cmd.dir = "C:\\Windows"
    let r = cmd.output()
    let mut errnull = false
    if r.err == null {
        errnull = true
    }
    check_bool("Dir output error is nil", errnull, true)
    let text = ascii_text(r.output)
    check_bool("Dir runs in C:\\Windows", strings.contains(strings.to_lower(text), "windows"), true)
    println("dir ok")
}

function test_env() {
    let cmd = exec.command("cmd.exe", args3("/c", "echo", "%EXEC_TEST_VALUE%"))
    let env: [string] = []
    env.push("EXEC_TEST_VALUE=hello env")
    cmd.env = env
    let r = cmd.output()
    let mut errnull = false
    if r.err == null {
        errnull = true
    }
    check_bool("Env output error is nil", errnull, true)
    check_bytes("Env value reaches child", r.output, [104, 101, 108, 108, 111, 32, 101, 110, 118, 13, 10])

    // An inherited variable survives alongside the override: the child gets the
    // parent environment plus Env, and the override wins.
    let over = exec.command("cmd.exe", args3("/c", "echo", "%EXEC_TEST_OVERRIDE%"))
    let over_env: [string] = []
    over_env.push("EXEC_TEST_OVERRIDE=child")
    over.env = over_env
    check_bytes("Env override", over.output().output, [99, 104, 105, 108, 100, 13, 10])
    println("env ok")
}

// ---- Stdout/Stderr writers ------------------------------------------------

class sink {
    public let mutable data: [integer]
    public new() {
        let none: [integer] = []
        this.data = none
    }
}

function sink_write(ctx: *(), buf: [integer], off: integer, n: integer) -> io_Result {
    let s = ctx as sink
    let mut i = 0
    while i < n {
        s.data.push(buf[off + i])
        i = i + 1
    }
    return io_Result(n, null)
}

function sink_writer(s: sink) -> io_Writer {
    return io_Writer(s as *(), sink_write)
}

function test_writers() {
    let cmd = exec.command("cmd.exe", args3("/c", "echo", "to-writer"))
    let s = sink()
    cmd.stdout = sink_writer(s)
    let e = cmd.run()
    let mut errnull = false
    if e == null {
        errnull = true
    }
    check_bool("Stdout writer run is nil", errnull, true)
    check_bytes("Stdout writer got bytes", s.data, [116, 111, 45, 119, 114, 105, 116, 101, 114, 13, 10])

    // Output refuses a caller-supplied Stdout (Go panics).
    let cmd2 = exec.command("cmd.exe", args3("/c", "echo", "x"))
    cmd2.stdout = sink_writer(sink())
    let r = cmd2.output()
    let mut refused = false
    if r.err != null {
        refused = true
    }
    check_bool("Output with Stdout set errors", refused, true)

    // With a caller Stderr writer the bytes go there, and result.stderr stays
    // empty: Go sets ExitError.Stderr only when it captured stderr itself.
    let err_cmd = exec.command("cmd.exe", args3("/c", "echo", "bad 1>&2 & exit 7"))
    let es = sink()
    err_cmd.stderr = sink_writer(es)
    let re = err_cmd.output()
    check_pair("Output+Stderr writer message", re.err.error(), "exit status 7")
    check_bytes("Output+Stderr writer got bytes", es.data, [98, 97, 100, 32, 32, 13, 10])
    check_int("Output+Stderr writer result.stderr empty", re.stderr.length(), 0)
    println("writers ok")
}

// ---- main -----------------------------------------------------------------

function main() -> integer {
    println("windows=true")
    test_escape_arg()
    test_command_line()
    test_string()
    test_output()
    test_combined_output()
    test_run()
    test_output_stderr()
    test_errors()
    test_look_path()
    test_dir()
    test_env()
    test_writers()
    println("failures=" + strconv.itoa(failures))
    if failures > 0 {
        return 1
    }
    return 0
}
