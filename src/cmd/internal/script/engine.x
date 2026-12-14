// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package script implements a small, customizable, platform-agnostic scripting
// language.
//
// Scripts are run by an [Engine] configured with a set of available commands
// and conditions that guard those commands. Each script has an associated
// working directory and environment, along with a buffer containing the stdout
// and stderr output of a prior command, tracked in a [State] that commands can
// inspect and modify.
//
// The default commands configured by [NewEngine] resemble a simplified Unix
// shell.
//
// # Script Language
//
// Each line of a script is parsed into a sequence of space-separated command
// words, with environment variable expansion within each word and # marking an
// end-of-line comment. Additional variables named ':' and '/' are expanded
// within script arguments (expanding to the value of os.PathListSeparator and
// os.PathSeparator respectively) but are not inherited in subprocess
// environments.
//
// Adding single quotes around text keeps spaces in that text from being treated
// as word separators and also disables environment variable expansion.
// Inside a single-quoted block of text, a repeated single quote indicates
// a literal single quote, as in:
//
//	'Don''t communicate by sharing memory.'
//
// A line beginning with # is a comment and conventionally explains what is
// being done or tested at the start of a new section of the script.
//
// Commands are executed one at a time, and errors are checked for each command;
// if any command fails unexpectedly, no subsequent commands in the script are
// executed. The command prefix ! indicates that the command on the rest of the
// line (typically go or a matching predicate) must fail instead of succeeding.
// The command prefix ? indicates that the command may or may not succeed, but
// the script should continue regardless.
//
// The command prefix [cond] indicates that the command on the rest of the line
// should only run when the condition is satisfied.
//
// A condition can be negated: [!root] means to run the rest of the line only if
// the user is not root. Multiple conditions may be given for a single command,
// for example, '[linux] [amd64] skip'. The command will run if all conditions
// are satisfied.

// Translated from go1.27.5 src/cmd/internal/script/engine.go
module script

import bufio
import context
import errors
import fmt
import io
import maps
import slices
import sort
import strings
import time

// An Engine stores the configuration for executing a set of scripts.
// The same Engine may execute multiple scripts concurrently.
export struct Engine {
    export cmds: {string: Cmd},
    export conds: {string: Cond},
    export quiet: boolean,
}

// A Cmd is a command that is available to a script.
export interface Cmd {
    function run(s: &State, args: [string]...) -> (WaitFunc, Error)
    function usage() -> &CmdUsage
}

// A WaitFunc is a function called to retrieve the results of a Cmd.
export type WaitFunc = (&State) -> (string, string, Error)

// A CmdUsage describes the usage of a Cmd, independent of its name
// (which can change based on its registration).
export struct CmdUsage {
    export summary: string,
    export args: string,
    export detail: [string],
    export async: boolean,
    export regexp_args: ([string]) -> [integer],
}

// A Cond is a condition deciding whether a command should be run.
export interface Cond {
    function eval(s: &State, suffix: string) -> (boolean, Error)
    function usage() -> &CondUsage
}

// A CondUsage describes the usage of a Cond, independent of its name
// (which can change based on its registration).
export struct CondUsage {
    export summary: string,
    export prefix: boolean,
}

// Engine.execute reads and executes script, writing the output to log.
// Execute stops and returns an error at the first command that does not succeed.
// The returned error's text begins with "file:line: ".
// If the script runs to completion or ends by a 'stop' command,
// Execute returns nil.
// Execute does not stop background commands started by the script
// before returning. To stop those, use `State.close_and_wait` or the
// `wait` command.
export function (mutable e: &Engine).execute(mutable s: &State, file: string, mutable script: &bufio::Reader, log: io::Writer) -> Error {
    let mutable err: Error = nil
    defer function(prev: &Engine) {
        s.engine = prev
    }(s.engine)
    s.engine = e
    let mutable section_start = time::Time {}
    let end_section = function(ok: boolean) -> Error {
        let mutable err: Error = nil
        if section_start.is_zero() {
            if s.log.len() > 0 {
                err = s.flush_log(log)
            }
        } else if s.log.len() == 0 {
            (_, err) = io::write_string(log, "\n")
        } else {
            (_, err) = fmt::fprintf(log, " (%.3fs)\n", time::since(section_start).seconds())
            if err == nil and (not ok or not e.quiet) {
                err = s.flush_log(log)
            } else {
                s.log.reset()
            }
        }
        section_start = time::Time {}
        return err
    }
    let mutable lineno: integer = 0
    let line_err = function(err: Error) -> Error {
        {
            let (_, ok) = errors::as_type<&CommandError>(err)
            if ok {
                return err
            }
        }
        return fmt::errorf("%s:%d: %w", file, lineno, err)
    }
    defer function() {
        {
            let s_err = end_section(false)
            if s_err != nil and err == nil {
                err = line_err(s_err)
            }
        }
    }()
    loop {
        {
            let err = s.ctx.err()
            if err != nil {
                return line_err(err)
            }
        }
        let (mutable line, mutable err) = script.read_string('\n')
        if err == io::eof {
            if line == "" {
                break
            }
        } else if err != nil {
            return line_err(err)
        }
        line = strings::trim_suffix(line, "\n")
        lineno += 1
        if strings::has_prefix(line, "#") {
            {
                let err = end_section(true)
                if err != nil {
                    return line_err(err)
                }
            }
            (_, err) = fmt::fprintf(log, "%s", line)
            section_start = time::now()
            if err != nil {
                return line_err(err)
            }
            continue
        }
        let mutable cmd: &Command = nil
        (cmd, err) = parse(file, lineno, line)
        if cmd == nil and err == nil {
            continue
        }
        s.logf("> %s\n", line)
        if err != nil {
            return line_err(err)
        }
        let mutable ok: boolean = false
        (ok, err) = e.conditions_active(s, cmd.conds)
        if err != nil {
            return line_err(err)
        }
        if not ok {
            s.logf("[condition not met]\n")
            continue
        }
        let impl = e.cmds[cmd.name]
        let mutable regexp_args: [integer] = nil
        if impl != nil {
            let usage = impl.usage()
            if usage.regexp_args != nil {
                let mutable raw_args = ([string])::with_capacity(cmd.raw_args.length())
                for frags in cmd.raw_args {
                    let mutable b = strings::Builder {}
                    for frag in frags {
                        b.write_string(frag.s)
                    }
                    raw_args = raw_args.appending(b.string())
                }
                regexp_args = usage.regexp_args(raw_args...)
            }
        }
        cmd.args = expand_args(s, cmd.raw_args, regexp_args)
        err = e.run_command(s, cmd, impl)
        if err != nil {
            {
                let (stop, ok) = errors::as_type<StopError>(err)
                if ok {
                    err = end_section(true)
                    s.logf("%v\n", stop)
                    if err == nil {
                        return nil
                    }
                }
            }
            return line_err(err)
        }
    }
    {
        let err = end_section(true)
        if err != nil {
            return line_err(err)
        }
    }
    return nil
}

// A command is a complete command parsed from a script.
struct Command {
    file: string,
    line: integer,
    want: ExpectedStatus,
    conds: [Condition],
    name: string,
    raw_args: [[ArgFragment]],
    args: [string],
    background: boolean,
}

// An expectedStatus describes the expected outcome of a command.
// Script execution halts when a command does not match its expected status.
type ExpectedStatus = string

const SUCCESS: ExpectedStatus = ""

const FAILURE: ExpectedStatus = "!"

const SUCCESS_OR_FAILURE: ExpectedStatus = "?"

struct ArgFragment {
    s: string,
    quoted: boolean,
}

struct Condition {
    want: boolean,
    tag: string,
}

const ARG_SEP_CHARS = " \t\r\n#"

// parse parses a single line as a list of space-separated arguments.
// subject to environment variable expansion (but not resplitting).
// Single quotes around text disable splitting and expansion.
// To embed a single quote, double it:
// 'Don''t communicate by sharing memory.'
function parse(filename: string, lineno: integer, line: string) -> (&Command, Error) {
    let mutable cmd: &Command = nil
    cmd = &Command { file: filename, line: lineno }
    let mutable raw_arg: [ArgFragment] = nil
    let mutable start = -1
    let mutable quoted = false
    let flush_arg = function() -> Error {
        if raw_arg.length() == 0 {
            return nil
        }
        defer function() {
            raw_arg = nil
        }()
        if cmd.name == "" and raw_arg.length() == 1 and not raw_arg[0].quoted {
            let mutable arg = raw_arg[0].s
            {
                let want = arg as ExpectedStatus
                when want is {
                    FAILURE | SUCCESS_OR_FAILURE => {
                        if cmd.want != "" {
                            return errors::new("duplicated '!' or '?' token")
                        }
                        cmd.want = want
                        return nil
                    }
                }
            }
            if strings::has_prefix(arg, "[") and strings::has_suffix(arg, "]") {
                let mutable want = true
                arg = strings::trim_space(arg[1..<arg.length() - 1])
                if strings::has_prefix(arg, "!") {
                    want = false
                    arg = strings::trim_space(arg[1..])
                }
                if arg == "" {
                    return errors::new("empty condition")
                }
                cmd.conds = cmd.conds.appending(Condition { want: want, tag: arg })
                return nil
            }
            if arg == "" {
                return errors::new("empty command")
            }
            cmd.name = arg
            return nil
        }
        cmd.raw_args = cmd.raw_args.appending(raw_arg)
        return nil
    }
    {
        let mutable i = 0
        loop {
            if not quoted and (i >= line.length() or strings::contains_rune(ARG_SEP_CHARS, line[i] as character)) {
                if start >= 0 {
                    raw_arg = raw_arg.appending(ArgFragment { s: line[start..<i], quoted: false })
                    start = -1
                }
                {
                    let err = flush_arg()
                    if err != nil {
                        return (nil, err)
                    }
                }
                if i >= line.length() or line[i] == '#' {
                    break
                }
                i += 1
                continue
            }
            if i >= line.length() {
                return (nil, errors::new("unterminated quoted argument"))
            }
            if line[i] == '\'' {
                if not quoted {
                    if start >= 0 {
                        raw_arg = raw_arg.appending(ArgFragment { s: line[start..<i], quoted: false })
                    }
                    start = i + 1
                    quoted = true
                    i += 1
                    continue
                }
                if i + 1 < line.length() and line[i + 1] == '\'' {
                    raw_arg = raw_arg.appending(ArgFragment { s: line[start..<i], quoted: true })
                    start = i + 1
                    i += 1
                    i += 1
                    continue
                }
                raw_arg = raw_arg.appending(ArgFragment { s: line[start..<i], quoted: true })
                start = i + 1
                quoted = false
                i += 1
                continue
            }
            if start < 0 {
                start = i
            }
            i += 1
        }
    }
    if cmd.name == "" {
        if cmd.want != "" or cmd.conds.length() > 0 or cmd.raw_args.length() > 0 or cmd.background {
            return (nil, errors::new("missing command"))
        }
        return (nil, nil)
    }
    {
        let n = cmd.raw_args.length()
        if n > 0 {
            let last = cmd.raw_args[n - 1]
            if last.length() == 1 and not last[0].quoted and last[0].s == "&" {
                cmd.background = true
                cmd.raw_args = cmd.raw_args[..<n - 1]
            }
        }
    }
    return (cmd, nil)
}

// expand_args expands the shell variables in rawArgs and joins them to form the
// final arguments to pass to a command.
function expand_args(mutable s: &State, raw_args: [[ArgFragment]], regexp_args: [integer]) -> [string] {
    let mutable args = ([string])::with_capacity(raw_args.length())
    for (i, frags) in raw_args {
        let mutable is_regexp = false
        for j in regexp_args {
            if i == j {
                is_regexp = true
                break
            }
        }
        let mutable b = strings::Builder {}
        for frag in frags {
            if frag.quoted {
                b.write_string(frag.s)
            } else {
                b.write_string(s.expand_env(frag.s, is_regexp))
            }
        }
        args = args.appending(b.string())
    }
    return args
}

// quote_args returns a string that parse would parse as args when passed to a command.
function quote_args(args: [string]) -> string {
    let mutable b = strings::Builder {}
    for (i, arg) in args {
        if i > 0 {
            b.write_string(" ")
        }
        if arg.length() == 0 or strings::contains_any(arg, "&'$" + ARG_SEP_CHARS) {
            b.write_string("'")
            b.write_string(strings::replace_all(arg, "'", "''"))
            b.write_string("'")
        } else {
            b.write_string(arg)
        }
    }
    return b.string()
}

function (e: &Engine).conditions_active(s: &State, conds: [Condition]) -> (boolean, Error) {
    for cond in conds {
        let mutable impl: Cond = nil
        let (prefix, suffix, ok) = strings::cut(cond.tag, ":")
        if ok {
            impl = e.conds[prefix]
            if impl == nil {
                return (false, fmt::errorf("unknown condition prefix %q; known: %v", prefix, slices::collect(maps::keys(e.conds))))
            }
            if not impl.usage().prefix {
                return (false, fmt::errorf("condition %q cannot be used with a suffix", prefix))
            }
        } else {
            impl = e.conds[cond.tag]
            if impl == nil {
                return (false, fmt::errorf("unknown condition %q", cond.tag))
            }
            if impl.usage().prefix {
                return (false, fmt::errorf("condition %q requires a suffix", cond.tag))
            }
        }
        let (active, err) = impl.eval(s, suffix)
        if err != nil {
            return (false, fmt::errorf("evaluating condition %q: %w", cond.tag, err))
        }
        if active != cond.want {
            return (false, nil)
        }
    }
    return (true, nil)
}

function (e: &Engine).run_command(mutable s: &State, cmd: &Command, impl: Cmd) -> Error {
    if impl == nil {
        return cmd_error(cmd, errors::new("unknown command"))
    }
    let async_val = impl.usage().async
    if cmd.background and not async_val {
        return cmd_error(cmd, errors::new("command cannot be run in background"))
    }
    let (wait, run_err) = impl.run(s, cmd.args...)
    if wait == nil {
        if async_val and run_err == nil {
            return cmd_error(cmd, errors::new("internal error: async command returned a nil WaitFunc"))
        }
        return check_status(cmd, run_err)
    }
    if run_err != nil {
        return cmd_error(cmd, errors::new("internal error: command returned both an error and a WaitFunc"))
    }
    if cmd.background {
        s.background = s.background.appending(BackgroundCmd { command: cmd, wait: wait })
        s.stdout_field = ""
        s.stderr_field = ""
        return nil
    }
    let (stdout, stderr, wait_err) = wait(s)
    s.stdout_field = stdout
    s.stderr_field = stderr
    if stdout != "" {
        s.logf("[stdout]\n%s", stdout)
    }
    if stderr != "" {
        s.logf("[stderr]\n%s", stderr)
    }
    {
        let cmd_err = check_status(cmd, wait_err)
        if cmd_err != nil {
            return cmd_err
        }
    }
    if wait_err != nil {
        s.logf("[%v]\n", wait_err)
    }
    return nil
}

function check_status(cmd: &Command, err: Error) -> Error {
    if err == nil {
        if cmd.want == FAILURE {
            return cmd_error(cmd, err_unexpected_success)
        }
        return nil
    }
    {
        let (_, ok) = errors::as_type<StopError>(err)
        if ok {
            return cmd_error(cmd, err)
        }
    }
    {
        let (_, ok) = errors::as_type<WaitError>(err)
        if ok {
            return cmd_error(cmd, err)
        }
    }
    if cmd.want == SUCCESS {
        return cmd_error(cmd, err)
    }
    if cmd.want == FAILURE and (errors::is(err, context::deadline_exceeded) or errors::is(err, context::canceled)) {
        return cmd_error(cmd, err)
    }
    return nil
}

// Engine.list_cmds prints to w a list of the named commands,
// annotating each with its arguments and a short usage summary.
// If verbose is true, ListCmds prints full details for each command.
// Each of the name arguments should be a command name.
// If no names are passed as arguments, ListCmds lists all the
// commands registered in e.
export function (e: &Engine).list_cmds(w: io::Writer, verbose: boolean, mutable names: [string]...) -> Error {
    if names == nil {
        names = ([string])::with_capacity(e.cmds.length())
        for name in e.cmds.keys() {
            names = names.appending(name)
        }
        sort::strings(names)
    }
    for name in names {
        let cmd = e.cmds[name]
        let usage = cmd.usage()
        let mutable suffix = ""
        if usage.async {
            suffix = " [&]"
        }
        let (_, err) = fmt::fprintf(w, "%s %s%s\n\t%s\n", name, usage.args, suffix, usage.summary)
        if err != nil {
            return err
        }
        if verbose {
            {
                let (_, err) = io::write_string(w, "\n")
                if err != nil {
                    return err
                }
            }
            for line in usage.detail {
                {
                    let err = wrap_line(w, line, 60, "\t")
                    if err != nil {
                        return err
                    }
                }
            }
            {
                let (_, err) = io::write_string(w, "\n")
                if err != nil {
                    return err
                }
            }
        }
    }
    return nil
}

function wrap_line(w: io::Writer, mutable line: string, cols: integer, indent: string) -> Error {
    line = strings::trim_left(line, " ")
    while line.length() > cols {
        let mutable best_space = -1
        for (i, r) in line {
            if r == ' ' {
                if i <= cols or best_space < 0 {
                    best_space = i
                }
                if i > cols {
                    break
                }
            }
        }
        if best_space < 0 {
            break
        }
        {
            let (_, err) = fmt::fprintf(w, "%s%s\n", indent, line[..<best_space])
            if err != nil {
                return err
            }
        }
        line = line[best_space + 1..]
    }
    let (_, err) = fmt::fprintf(w, "%s%s\n", indent, line)
    return err
}

// Engine.list_conds prints to w a list of conditions, one per line,
// annotating each with a description and whether the condition
// is true in the state s (if s is non-nil).
// Each of the tag arguments should be a condition string of
// the form "name" or "name:suffix". If no tags are passed as
// arguments, ListConds lists all conditions registered in
// the engine e.
export function (e: &Engine).list_conds(w: io::Writer, s: &State, mutable tags: [string]...) -> Error {
    if tags == nil {
        tags = ([string])::with_capacity(e.conds.length())
        for name in e.conds.keys() {
            tags = tags.appending(name)
        }
        sort::strings(tags)
    }
    for tag in tags {
        {
            let (prefix, suffix, ok) = strings::cut(tag, ":")
            if ok {
                let cond = e.conds[prefix]
                if cond == nil {
                    return fmt::errorf("unknown condition prefix %q", prefix)
                }
                let usage = cond.usage()
                if not usage.prefix {
                    return fmt::errorf("condition %q cannot be used with a suffix", prefix)
                }
                let mutable active_str = ""
                if s != nil {
                    {
                        let (active, _) = cond.eval(s, suffix)
                        if active {
                            active_str = " (active)"
                        }
                    }
                }
                let (_, err) = fmt::fprintf(w, "[%s]%s\n\t%s\n", tag, active_str, usage.summary)
                if err != nil {
                    return err
                }
                continue
            }
        }
        let cond = e.conds[tag]
        if cond == nil {
            return fmt::errorf("unknown condition %q", tag)
        }
        let mutable err: Error = nil
        let usage = cond.usage()
        if usage.prefix {
            (_, err) = fmt::fprintf(w, "[%s:*]\n\t%s\n", tag, usage.summary)
        } else {
            let mutable active_str = ""
            if s != nil {
                {
                    let (ok, _) = cond.eval(s, "")
                    if ok {
                        active_str = " (active)"
                    }
                }
            }
            (_, err) = fmt::fprintf(w, "[%s]%s\n\t%s\n", tag, active_str, usage.summary)
        }
        if err != nil {
            return err
        }
    }
    return nil
}
