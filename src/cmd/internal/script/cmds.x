// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/script/cmds.go
module script

import cmd.internal.pathcache
import cmd.internal.robustio
import errors
import fmt
import internal.diff
import io.fs
import os
import os.exec as exec_pkg
import path.filepath
import regexp
import runtime
import strconv
import strings
import sync
import time

// default_cmds returns a set of broadly useful script commands.
// Run the 'help' command within a script engine to view a list of the available
// commands.
export function default_cmds() -> {string: Cmd} {
    return {
        "cat": cat(),
        "cd": cd(),
        "chmod": chmod(),
        "cmp": cmp(),
        "cmpenv": cmpenv(),
        "cp": cp(),
        "echo": echo(),
        "env": env(),
        "exec": exec(function(mutable cmd: &exec_pkg::Cmd) -> Error {
            return cmd.process.signal(os::interrupt)
        }, 100 * time::MILLISECOND),
        "exists": exists(),
        "grep": grep(),
        "help": help(),
        "mkdir": mkdir(),
        "mv": mv(),
        "rm": rm(),
        "replace": replace(),
        "sleep": sleep(),
        "stderr": stderr(),
        "stdout": stdout(),
        "stop": stop(),
        "symlink": symlink(),
        "wait": wait(),
    }
}

// command returns a new Cmd with a Usage method that returns a copy of the
// given CmdUsage and a Run method calls the given function.
export function command(usage: CmdUsage, run: (&State, [string]) -> (WaitFunc, Error)) -> Cmd {
    return &FuncCmd { usage_field: usage, run_field: run }
}

// A funcCmd implements Cmd using a function value.
struct FuncCmd {
    usage_field: CmdUsage,
    run_field: (&State, [string]) -> (WaitFunc, Error),
}

export function (c: &FuncCmd).run(s: &State, args: [string]...) -> (WaitFunc, Error) {
    return c.run_field(s, args...)
}

export function (mutable c: &FuncCmd).usage() -> &CmdUsage {
    return &c.usage_field
}

// first_non_flag returns a slice containing the index of the first argument in
// rawArgs that is not a flag, or nil if all arguments are flags.
function first_non_flag(raw_args: [string]...) -> [integer] {
    for (i, arg) in raw_args {
        if not strings::has_prefix(arg, "-") {
            return [i]
        }
        if arg == "--" {
            return [i + 1]
        }
    }
    return nil
}

// cat writes the concatenated contents of the named file(s) to the script's
// stdout buffer.
export function cat() -> Cmd {
    return command(CmdUsage { summary: "concatenate files and print to the script's stdout buffer", args: "files..." }, function(mutable s: &State, args: [string]...) -> (WaitFunc, Error) {
        if args.length() == 0 {
            return (nil, err_usage)
        }
        let mutable paths = ([string])::with_capacity(args.length())
        for arg in args {
            paths = paths.appending(s.path(arg))
        }
        let mutable buf = strings::Builder {}
        let errc = Channel<Error>::new(1)
        concurrently { function() {
            for p in paths {
                let (b, err) = os::read_file(p)
                buf.write(b)
                if err != nil {
                    errc.send(err)
                    return
                }
            }
            errc.send(nil)
        }() }
        let wait = function(_: &State) -> (string, string, Error) {
            let mutable err: Error = nil
            err = errc.receive()
            return (buf.string(), "", err)
        }
        return (wait, nil)
    })
}

// cd changes the current working directory.
export function cd() -> Cmd {
    return command(CmdUsage { summary: "change the working directory", args: "dir" }, function(mutable s: &State, args: [string]...) -> (WaitFunc, Error) {
        if args.length() != 1 {
            return (nil, err_usage)
        }
        return (nil, s.chdir(args[0]))
    })
}

// chmod changes the permissions of a file or a directory..
export function chmod() -> Cmd {
    return command(CmdUsage { summary: "change file mode bits", args: "perm paths...", detail: ["Changes the permissions of the named files or directories to be equal to perm.", "Only numerical permissions are supported."] }, function(mutable s: &State, args: [string]...) -> (WaitFunc, Error) {
        if args.length() < 2 {
            return (nil, err_usage)
        }
        let (perm, err) = strconv::parse_uint(args[0], 0, 32)
        if err != nil or perm & (fs::MODE_PERM as uint64) != perm {
            return (nil, fmt::errorf("invalid mode: %s", args[0]))
        }
        for arg in args[1..] {
            let err = os::chmod(s.path(arg), perm as fs::FileMode)
            if err != nil {
                return (nil, err)
            }
        }
        return (nil, nil)
    })
}

// cmp compares the contents of two files, or the contents of either the
// "stdout" or "stderr" buffer and a file, returning a non-nil error if the
// contents differ.
export function cmp() -> Cmd {
    return command(CmdUsage { args: "[-q] file1 file2", summary: "compare files for differences", detail: ["By convention, file1 is the actual data and file2 is the expected data.", "The command succeeds if the file contents are identical.", "File1 can be 'stdout' or 'stderr' to compare the stdout or stderr buffer from the most recent command."] }, function(s: &State, args: [string]...) -> (WaitFunc, Error) {
        return (nil, do_compare(s, false, args...))
    })
}

// cmpenv is like Compare, but also performs environment substitutions
// on the contents of both arguments.
export function cmpenv() -> Cmd {
    return command(CmdUsage { args: "[-q] file1 file2", summary: "compare files for differences, with environment expansion", detail: ["By convention, file1 is the actual data and file2 is the expected data.", "The command succeeds if the file contents are identical after substituting variables from the script environment.", "File1 can be 'stdout' or 'stderr' to compare the script's stdout or stderr buffer."] }, function(s: &State, args: [string]...) -> (WaitFunc, Error) {
        return (nil, do_compare(s, true, args...))
    })
}

function do_compare(mutable s: &State, env: boolean, mutable args: [string]...) -> Error {
    let mutable quiet = false
    if args.length() > 0 and args[0] == "-q" {
        quiet = true
        args = args[1..]
    }
    if args.length() != 2 {
        return err_usage
    }
    let name1 = args[0]
    let name2 = args[1]
    let mutable text1: string = ""
    let mutable text2: string = ""
    when name1 is {
        "stdout" => {
            text1 = s.stdout()
        }
        "stderr" => {
            text1 = s.stderr()
        }
        _ => {
            let (data, err) = os::read_file(s.path(name1))
            if err != nil {
                return err
            }
            text1 = data as string
        }
    }
    let (data, err) = os::read_file(s.path(name2))
    if err != nil {
        return err
    }
    text2 = data as string
    if env {
        text1 = s.expand_env(text1, false)
        text2 = s.expand_env(text2, false)
    }
    if text1 != text2 {
        if not quiet {
            let diff_text = diff::diff(name1, text1 as [byte], name2, text2 as [byte])
            s.logf("%s\n", diff_text)
        }
        return fmt::errorf("%s and %s differ", name1, name2)
    }
    return nil
}

// cp copies one or more files to a new location.
export function cp() -> Cmd {
    return command(CmdUsage { summary: "copy files to a target file or directory", args: "src... dst", detail: ["src can include 'stdout' or 'stderr' to copy from the script's stdout or stderr buffer."] }, function(mutable s: &State, args: [string]...) -> (WaitFunc, Error) {
        if args.length() < 2 {
            return (nil, err_usage)
        }
        let dst = s.path(args[args.length() - 1])
        let (info, err) = os::stat(dst)
        let dst_dir = err == nil and info.is_dir()
        if args.length() > 2 and not dst_dir {
            return (nil, &fs::PathError { op: "cp", path: dst, err: errors::new("destination is not a directory") })
        }
        for arg in args[..<args.length() - 1] {
            let mutable src: string = ""
            let mutable data: [byte] = nil
            let mutable mode: fs::FileMode = 0
            when arg is {
                "stdout" => {
                    src = arg
                    data = s.stdout() as [byte]
                    mode = 0o666
                }
                "stderr" => {
                    src = arg
                    data = s.stderr() as [byte]
                    mode = 0o666
                }
                _ => {
                    src = s.path(arg)
                    let (info, mutable err) = os::stat(src)
                    if err != nil {
                        return (nil, err)
                    }
                    mode = info.mode() & 0o777
                    (data, err) = os::read_file(src)
                    if err != nil {
                        return (nil, err)
                    }
                }
            }
            let mutable targ = dst
            if dst_dir {
                targ = filepath::join(dst, filepath::base(src))
            }
            let err = os::write_file(targ, data, mode)
            if err != nil {
                return (nil, err)
            }
        }
        return (nil, nil)
    })
}

// echo writes its arguments to stdout, followed by a newline.
export function echo() -> Cmd {
    return command(CmdUsage { summary: "display a line of text", args: "string..." }, function(s: &State, args: [string]...) -> (WaitFunc, Error) {
        let mutable buf = strings::Builder {}
        for (i, arg) in args {
            if i > 0 {
                buf.write_string(" ")
            }
            buf.write_string(arg)
        }
        buf.write_string("\n")
        let out = buf.string()
        return (function(_: &State) -> (string, string, Error) {
            return (out, "", nil)
        }, nil)
    })
}

// env sets or logs the values of environment variables.
// With no arguments, Env reports all variables in the environment.
// "key=value" arguments set variables, and arguments without "="
// cause the corresponding value to be printed to the stdout buffer.
export function env() -> Cmd {
    return command(CmdUsage { summary: "set or log the values of environment variables", args: "[key[=value]...]", detail: ["With no arguments, print the script environment to the log.", "Otherwise, add the listed key=value pairs to the environment or print the listed keys."] }, function(mutable s: &State, args: [string]...) -> (WaitFunc, Error) {
        let mutable out = &strings::Builder {}
        if args.length() == 0 {
            for kv in s.env {
                fmt::fprintf(out, "%s\n", kv)
            }
        } else {
            for env in args {
                let i = strings::index(env, "=")
                if i < 0 {
                    fmt::fprintf(out, "%s=%s\n", env, s.env_map[env])
                    continue
                }
                {
                    let err = s.setenv(env[..<i], env[i + 1..])
                    if err != nil {
                        return (nil, err)
                    }
                }
            }
        }
        let mutable wait: WaitFunc = nil
        if out.len() > 0 or args.length() == 0 {
            wait = function(_: &State) -> (string, string, Error) {
                return (out.string(), "", nil)
            }
        }
        return (wait, nil)
    })
}

// exec runs an arbitrary executable as a subprocess.
// When the Script's context is canceled, Exec sends the interrupt signal, then
// waits for up to the given delay for the subprocess to flush output before
// terminating it with os.Kill.
export function exec(cancel: (&exec_pkg::Cmd) -> Error, wait_delay: time::Duration) -> Cmd {
    return command(CmdUsage {
        summary: "run an executable program with arguments",
        args: "program [args...]",
        detail: ["Note that 'exec' does not terminate the script (unlike Unix shells)."],
        async: true,
    }, function(s: &State, args: [string]...) -> (WaitFunc, Error) {
        if args.length() < 1 {
            return (nil, err_usage)
        }
        let name = filepath::from_slash(args[0])
        let mutable path = name
        if not strings::contains(name, filepath::SEPARATOR as string) {
            let mutable err: Error = nil
            (path, err) = look_path(s, name)
            if err != nil {
                return (nil, err)
            }
        }
        return start_command(s, name, path, args[1..], cancel, wait_delay)
    })
}

function start_command(mutable s: &State, name: string, path: string, args: [string], cancel: (&exec_pkg::Cmd) -> Error, wait_delay: time::Duration) -> (WaitFunc, Error) {
    let mutable cmd: &exec_pkg::Cmd = nil
    let mutable stdout_buf = strings::Builder {}
    let mutable stderr_buf = strings::Builder {}
    loop {
        cmd = exec_pkg::command_context(s.context(), path, args...)
        if cancel == nil {
            cmd.cancel = nil
        } else {
            cmd.cancel = function() -> Error {
                return cancel(cmd)
            }
        }
        cmd.wait_delay = wait_delay
        cmd.args[0] = name
        cmd.dir = s.getwd()
        cmd.env = s.env
        cmd.stdout = &stdout_buf
        cmd.stderr = &stderr_buf
        let err = cmd.start()
        if err == nil {
            break
        }
        if is_etxtbsy(err) {
        } else {
            return (nil, err)
        }
    }
    let wait = function(s: &State) -> (string, string, Error) {
        let mutable err: Error = nil
        err = cmd.wait()
        if errors::is(err, exec_pkg::err_wait_delay) {
            err = fmt::errorf("%w: output pipes not closed after waiting %v", err, cmd.wait_delay)
        }
        return (stdout_buf.string(), stderr_buf.string(), err)
    }
    return (wait, nil)
}

// look_path is (roughly) like exec.LookPath, but it uses the script's current
// PATH to find the executable.
function look_path(mutable s: &State, command: string) -> (string, Error) {
    let mutable str_equal: (string, string) -> boolean = nil
    if runtime::GOOS == "windows" or runtime::GOOS == "darwin" {
        str_equal = strings::equal_fold
    } else {
        str_equal = function(a: string, b: string) -> boolean {
            return a == b
        }
    }
    let mutable path_ext: [string] = nil
    let mutable search_ext: boolean = false
    let mutable is_executable: (os::FileInfo) -> boolean = nil
    if runtime::GOOS == "windows" {
        path_ext = strings::split(os::getenv("PathExt"), filepath::LIST_SEPARATOR as string)
        search_ext = true
        let cmd_ext = filepath::ext(command)
        for ext in path_ext {
            if str_equal(cmd_ext, ext) {
                search_ext = false
                break
            }
        }
        is_executable = function(fi: os::FileInfo) -> boolean {
            return fi.mode().is_regular()
        }
    } else {
        is_executable = function(fi: os::FileInfo) -> boolean {
            return fi.mode().is_regular() and fi.mode().perm() & 0o111 != 0
        }
    }
    let (path_env, _) = s.lookup_env(path_env_name())
    for dir in strings::split_seq(path_env, filepath::LIST_SEPARATOR as string) {
        if dir == "" {
            continue
        }
        let mutable sep = filepath::SEPARATOR as string
        if os::is_path_separator(dir[dir.length() - 1]) {
            sep = ""
        }
        if search_ext {
            let (ents, err) = os::read_dir(dir)
            if err != nil {
                continue
            }
            for ent in ents {
                for ext in path_ext {
                    if not ent.is_dir() and str_equal(ent.name(), command + ext) {
                        return (dir + sep + ent.name(), nil)
                    }
                }
            }
        } else {
            let path = dir + sep + command
            {
                let (fi, err) = os::stat(path)
                if err == nil and is_executable(fi) {
                    return (path, nil)
                }
            }
        }
    }
    return ("", &exec_pkg::ErrorValue { name: command, err: exec_pkg::err_not_found })
}

// path_env_name returns the platform-specific variable used by os/exec.LookPath
// to look up executable names (either "PATH" or "path").
// TODO(bcmills): Investigate whether we can instead use PATH uniformly and
// rewrite it to $path when executing subprocesses.
function path_env_name() -> string {
    when runtime::GOOS is {
        "plan9" => {
            return "path"
        }
        _ => {
            return "PATH"
        }
    }
}

// exists checks that the named file(s) exist.
export function exists() -> Cmd {
    return command(CmdUsage { summary: "check that files exist", args: "[-readonly] [-exec] file..." }, function(mutable s: &State, mutable args: [string]...) -> (WaitFunc, Error) {
        let mutable readonly: boolean = false
        let mutable exec: boolean = false
        label 'loop:
        while args.length() > 0 {
            when args[0] is {
                "-readonly" => {
                    readonly = true
                    args = args[1..]
                }
                "-exec" => {
                    exec = true
                    args = args[1..]
                }
                _ => {
                    break 'loop
                }
            }
        }
        if args.length() == 0 {
            return (nil, err_usage)
        }
        for file in args {
            file = s.path(file)
            let (info, err) = os::stat(file)
            if err != nil {
                return (nil, err)
            }
            if readonly and info.mode() & 0o222 != 0 {
                return (nil, fmt::errorf("%s exists but is writable", file))
            }
            if exec and runtime::GOOS != "windows" and info.mode() & 0o111 == 0 {
                return (nil, fmt::errorf("%s exists but is not executable", file))
            }
        }
        return (nil, nil)
    })
}

// grep checks that file content matches a regexp.
// Like stdout/stderr and unlike Unix grep, it accepts Go regexp syntax.
// Grep does not modify the State's stdout or stderr buffers.
// (Its output goes to the script log, not stdout.)
export function grep() -> Cmd {
    return command(CmdUsage {
        summary: "find lines in a file that match a pattern",
        args: MATCH_USAGE + " file",
        detail: ["The command succeeds if at least one match (or the exact count, if given) is found.", "The -q flag suppresses printing of matches."],
        regexp_args: first_non_flag,
    }, function(s: &State, args: [string]...) -> (WaitFunc, Error) {
        return (nil, match(s, args, "", "grep"))
    })
}

const MATCH_USAGE = "[-count=N] [-q] 'pattern'"

// match implements the Grep, Stdout, and Stderr commands.
function match(mutable s: &State, mutable args: [string], mutable text: string, mutable name: string) -> Error {
    let mutable n = 0
    if args.length() >= 1 and strings::has_prefix(args[0], "-count=") {
        let mutable err: Error = nil
        (n, err) = strconv::atoi(args[0]["-count=".length()..])
        if err != nil {
            return fmt::errorf("bad -count=: %v", err)
        }
        if n < 1 {
            return fmt::errorf("bad -count=: must be at least 1")
        }
        args = args[1..]
    }
    let mutable quiet = false
    if args.length() >= 1 and args[0] == "-q" {
        quiet = true
        args = args[1..]
    }
    let is_grep = name == "grep"
    let mutable want_args = 1
    if is_grep {
        want_args = 2
    }
    if args.length() != want_args {
        return err_usage
    }
    let pattern = "(?m)" + args[0]
    let (mutable re, err) = regexp::compile(pattern)
    if err != nil {
        return err
    }
    if is_grep {
        name = args[1]
        let (data, err) = os::read_file(s.path(args[1]))
        if err != nil {
            return err
        }
        text = data as string
    }
    if n > 0 {
        let count = re.find_all_string(text, -1).length()
        if count != n {
            return fmt::errorf("found %d matches for %#q in %s", count, pattern, name)
        }
        return nil
    }
    if not re.match_string(text) {
        return fmt::errorf("no match for %#q in %s", pattern, name)
    }
    if not quiet {
        let mutable loc = re.find_string_index(text)
        while loc[0] > 0 and text[loc[0] - 1] != '\n' {
            loc[0] -= 1
        }
        while loc[1] < text.length() and text[loc[1]] != '\n' {
            loc[1] += 1
        }
        let lines = strings::trim_suffix(text[loc[0]..<loc[1]], "\n")
        s.logf("matched: %s\n", lines)
    }
    return nil
}

// help writes command documentation to the script log.
export function help() -> Cmd {
    return command(CmdUsage { summary: "log help text for commands and conditions", args: "[-v] name...", detail: ["To display help for a specific condition, enclose it in brackets: 'help [amd64]'.", "To display complete documentation when listing all commands, pass the -v flag."] }, function(mutable s: &State, mutable args: [string]...) -> (WaitFunc, Error) {
        if s.engine == nil {
            return (nil, errors::new("no engine configured"))
        }
        let mutable verbose = false
        if args.length() > 0 {
            verbose = true
            if args[0] == "-v" {
                args = args[1..]
            }
        }
        let mutable cmds: [string] = nil
        let mutable conds: [string] = nil
        for arg in args {
            if strings::has_prefix(arg, "[") and strings::has_suffix(arg, "]") {
                conds = conds.appending(arg[1..<arg.length() - 1])
            } else {
                cmds = cmds.appending(arg)
            }
        }
        let mutable out = &strings::Builder {}
        if conds.length() > 0 or (args.length() == 0 and s.engine.conds.length() > 0) {
            if conds == nil {
                out.write_string("conditions:\n\n")
            }
            s.engine.list_conds(out, s, conds...)
        }
        if cmds.length() > 0 or args.length() == 0 {
            if args.length() == 0 {
                out.write_string("\ncommands:\n\n")
            }
            s.engine.list_cmds(out, verbose, cmds...)
        }
        let wait = function(_: &State) -> (string, string, Error) {
            return (out.string(), "", nil)
        }
        return (wait, nil)
    })
}

// mkdir creates a directory and any needed parent directories.
export function mkdir() -> Cmd {
    return command(CmdUsage { summary: "create directories, if they do not already exist", args: "path...", detail: ["Unlike Unix mkdir, parent directories are always created if needed."] }, function(mutable s: &State, args: [string]...) -> (WaitFunc, Error) {
        if args.length() < 1 {
            return (nil, err_usage)
        }
        for arg in args {
            {
                let err = os::mkdir_all(s.path(arg), 0o777)
                if err != nil {
                    return (nil, err)
                }
            }
        }
        return (nil, nil)
    })
}

// mv renames an existing file or directory to a new path.
export function mv() -> Cmd {
    return command(CmdUsage { summary: "rename a file or directory to a new path", args: "old new", detail: ["OS-specific restrictions may apply when old and new are in different directories."] }, function(mutable s: &State, args: [string]...) -> (WaitFunc, Error) {
        if args.length() != 2 {
            return (nil, err_usage)
        }
        return (nil, os::rename(s.path(args[0]), s.path(args[1])))
    })
}

// program returns a new command that runs the named program, found from the
// host process's PATH (not looked up in the script's PATH).
export function program(name: string, cancel: (&exec_pkg::Cmd) -> Error, wait_delay: time::Duration) -> Cmd {
    let mutable short_name: string = ""
    let mutable summary: string = ""
    let mutable look_path_once = sync::Once {}
    let mutable path: string = ""
    let mutable path_err: Error = nil
    if filepath::is_abs(name) {
        look_path_once.do(function() {
            path = filepath::clean(name)
        })
        short_name = strings::trim_suffix(filepath::base(path), ".exe")
        summary = "run the '" + short_name + "' program provided by the script host"
    } else {
        short_name = name
        summary = "run the '" + short_name + "' program from the script host's PATH"
    }
    return command(CmdUsage { summary: summary, args: "[args...]", async: true }, function(s: &State, args: [string]...) -> (WaitFunc, Error) {
        look_path_once.do(function() {
            (path, path_err) = pathcache::look_path(name)
        })
        if path_err != nil {
            return (nil, path_err)
        }
        return start_command(s, short_name, path, args, cancel, wait_delay)
    })
}

// replace replaces all occurrences of a string in a file with another string.
export function replace() -> Cmd {
    return command(CmdUsage { summary: "replace strings in a file", args: "[old new]... file", detail: ["The 'old' and 'new' arguments are unquoted as if in quoted Go strings."] }, function(mutable s: &State, args: [string]...) -> (WaitFunc, Error) {
        if args.length() % 2 != 1 {
            return (nil, err_usage)
        }
        let mutable old_new = ([string])::with_capacity(args.length() - 1)
        for arg in args[..<args.length() - 1] {
            let (s, err) = strconv::unquote("\"" + arg + "\"")
            if err != nil {
                return (nil, err)
            }
            old_new = old_new.appending(s)
        }
        let mutable r = strings::new_replacer(old_new...)
        let file = s.path(args[args.length() - 1])
        let (data, err) = os::read_file(file)
        if err != nil {
            return (nil, err)
        }
        let replaced = r.replace(data as string)
        return (nil, os::write_file(file, replaced as [byte], 0o666))
    })
}

// rm removes a file or directory.
// If a directory, Rm also recursively removes that directory's
// contents.
export function rm() -> Cmd {
    return command(CmdUsage { summary: "remove a file or directory", args: "path...", detail: ["If the path is a directory, its contents are removed recursively."] }, function(mutable s: &State, args: [string]...) -> (WaitFunc, Error) {
        if args.length() < 1 {
            return (nil, err_usage)
        }
        for arg in args {
            {
                let err = remove_all(s.path(arg))
                if err != nil {
                    return (nil, err)
                }
            }
        }
        return (nil, nil)
    })
}

// remove_all removes dir and all files and directories it contains.
// Unlike os.RemoveAll, removeAll attempts to make the directories writable if
// needed in order to remove their contents.
function remove_all(dir: string) -> Error {
    filepath::walk_dir(dir, function(path: string, info: fs::DirEntry, err: Error) -> Error {
        if err != nil or info.is_dir() {
            os::chmod(path, 0o777)
        }
        return nil
    })
    return robustio::remove_all(dir)
}

// sleep sleeps for the given Go duration or until the script's context is
// canceled, whichever happens first.
export function sleep() -> Cmd {
    return command(CmdUsage {
        summary: "sleep for a specified duration",
        args: "duration",
        detail: ["The duration must be given as a Go time.Duration string."],
        async: true,
    }, function(s: &State, args: [string]...) -> (WaitFunc, Error) {
        if args.length() != 1 {
            return (nil, err_usage)
        }
        let (d, err) = time::parse_duration(args[0])
        if err != nil {
            return (nil, err)
        }
        let mutable timer = time::new_timer(d)
        let wait = function(mutable s: &State) -> (string, string, Error) {
            let ctx = s.context()
            wait race {
                ctx.done().receive() => {
                    timer.stop()
                    return ("", "", ctx.err())
                }
                timer.c.receive() => {
                    return ("", "", nil)
                }
            }
        }
        return (wait, nil)
    })
}

// stderr searches for a regular expression in the stderr buffer.
export function stderr() -> Cmd {
    return command(CmdUsage {
        summary: "find lines in the stderr buffer that match a pattern",
        args: MATCH_USAGE + " file",
        detail: ["The command succeeds if at least one match (or the exact count, if given) is found.", "The -q flag suppresses printing of matches."],
        regexp_args: first_non_flag,
    }, function(mutable s: &State, args: [string]...) -> (WaitFunc, Error) {
        return (nil, match(s, args, s.stderr(), "stderr"))
    })
}

// stdout searches for a regular expression in the stdout buffer.
export function stdout() -> Cmd {
    return command(CmdUsage {
        summary: "find lines in the stdout buffer that match a pattern",
        args: MATCH_USAGE + " file",
        detail: ["The command succeeds if at least one match (or the exact count, if given) is found.", "The -q flag suppresses printing of matches."],
        regexp_args: first_non_flag,
    }, function(mutable s: &State, args: [string]...) -> (WaitFunc, Error) {
        return (nil, match(s, args, s.stdout(), "stdout"))
    })
}

// stop returns a sentinel error that causes script execution to halt
// and s.Execute to return with a nil error.
export function stop() -> Cmd {
    return command(CmdUsage { summary: "stop execution of the script", args: "[msg]", detail: ["The message is written to the script log, but no error is reported from the script engine."] }, function(s: &State, args: [string]...) -> (WaitFunc, Error) {
        if args.length() > 1 {
            return (nil, err_usage)
        }
        if args.length() == 1 {
            return (nil, StopError { msg: args[0] })
        }
        return (nil, StopError {})
    })
}

// StopError is the sentinel error type returned by the Stop command.
struct StopError {
    msg: string,
}

export function (s: StopError).error() -> string {
    if s.msg == "" {
        return "stop"
    }
    return "stop: " + s.msg
}

// symlink creates a symbolic link.
export function symlink() -> Cmd {
    return command(CmdUsage { summary: "create a symlink", args: "path -> target", detail: ["Creates path as a symlink to target.", "The '->' token (like in 'ls -l' output on Unix) is required."] }, function(mutable s: &State, args: [string]...) -> (WaitFunc, Error) {
        if args.length() != 3 or args[1] != "->" {
            return (nil, err_usage)
        }
        return (nil, os::symlink(filepath::from_slash(args[2]), s.path(args[0])))
    })
}

// wait waits for the completion of background commands.
// When Wait returns, the stdout and stderr buffers contain the concatenation of
// the background commands' respective outputs in the order in which those
// commands were started.
export function wait() -> Cmd {
    return command(CmdUsage { summary: "wait for completion of background commands", args: "", detail: ["Waits for all background commands to complete.", "The output (and any error) from each command is printed to the log in the order in which the commands were started.", "After the call to 'wait', the script's stdout and stderr buffers contain the concatenation of the background commands' outputs."] }, function(mutable s: &State, args: [string]...) -> (WaitFunc, Error) {
        if args.length() > 0 {
            return (nil, err_usage)
        }
        let mutable stdouts: [string] = nil
        let mutable stderrs: [string] = nil
        let mutable errs: [&CommandError] = nil
        for bg in s.background {
            let (stdout, stderr, err) = bg.wait(s)
            let mutable before_args = ""
            if bg.command.args.length() > 0 {
                before_args = " "
            }
            s.logf("[background] %s%s%s\n", bg.command.name, before_args, quote_args(bg.command.args))
            if stdout != "" {
                s.logf("[stdout]\n%s", stdout)
                stdouts = stdouts.appending(stdout)
            }
            if stderr != "" {
                s.logf("[stderr]\n%s", stderr)
                stderrs = stderrs.appending(stderr)
            }
            if err != nil {
                s.logf("[%v]\n", err)
            }
            {
                let cmd_err = check_status(bg.command, err)
                if cmd_err != nil {
                    errs = errs.appending(assert_as<&CommandError>(cmd_err))
                }
            }
        }
        s.stdout_field = strings::join(stdouts, "")
        s.stderr_field = strings::join(stderrs, "")
        s.background = nil
        if errs.length() > 0 {
            return (nil, WaitError { errs: errs })
        }
        return (nil, nil)
    })
}

// A waitError wraps one or more errors returned by background commands.
struct WaitError {
    errs: [&CommandError],
}

export function (w: WaitError).error() -> string {
    let mutable b = &strings::Builder {}
    for (i, err) in w.errs {
        if i != 0 {
            b.write_string("\n")
        }
        b.write_string(err.error())
    }
    return b.string()
}

export function (w: WaitError).unwrap() -> Error {
    if w.errs.length() == 1 {
        return w.errs[0]
    }
    return nil
}
