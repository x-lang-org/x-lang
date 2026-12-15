// Copyright 2014 Google Inc. All Rights Reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

// X 0.0.2 — src/cmd/vendor/github.com/google/pprof/internal/driver/interactive.x
module driver

import fmt
import io
import regexp
import sort
import strconv
import strings
import "github.com/google/pprof/internal/plugin"
import "github.com/google/pprof/internal/report"
import "github.com/google/pprof/profile"

let comment_start = "//:"

let mutable tail_digits_re = regexp::must_compile("[0-9]+$")

// interactive starts a shell to read pprof commands.
function interactive(mutable p: &profile::Profile, o: &plugin::Options) -> Error {
    o.ui.set_auto_complete(new_completer(function_names(p)))
    configure("compact_labels", "true")
    config_help["sample_index"] += fmt::sprintf("Or use sample_index=name, with name in %v.\n", sample_types(p))
    interactive_mode = true
    let shortcuts = profile_shortcuts(p)
    let copier = make_profile_copier(p)
    greetings(p, o.ui)
    loop {
        let (input, err) = o.ui.read_line("(pprof) ")
        if err != nil {
            if err != io::eof {
                return err
            }
            if input == "" {
                return nil
            }
        }
        for input in shortcuts.expand(input) {
            {
                let s = strings::split_n(input, "=", 2)
                if s.length() > 0 {
                    let name = strings::trim_space(s[0])
                    let mutable value: string = ""
                    if s.length() == 2 {
                        value = s[1]
                        {
                            let comment = strings::last_index(value, comment_start)
                            if comment != -1 {
                                value = value[..<comment]
                            }
                        }
                        value = strings::trim_space(value)
                    }
                    if is_configurable(name) {
                        if s.length() == 1 and not is_bool_config(name) {
                            o.ui.print_err(fmt::errorf("please specify a value, e.g. %s=<val>", name))
                            continue
                        }
                        if name == "sample_index" {
                            let (index, err) = p.sample_index_by_name(value)
                            if err != nil {
                                o.ui.print_err(err)
                                continue
                            }
                            if index < 0 or index >= p.sample_type.length() {
                                o.ui.print_err(fmt::errorf("invalid sample_index %q", value))
                                continue
                            }
                            value = p.sample_type[index].type
                        }
                        {
                            let err = configure(name, value)
                            if err != nil {
                                o.ui.print_err(err)
                            }
                        }
                        continue
                    }
                }
            }
            let tokens = strings::fields(input)
            if tokens.length() == 0 {
                continue
            }
            when tokens[0] is {
                "o" | "options" => {
                    print_current_options(p, o.ui)
                    continue
                }
                "exit" | "quit" | "q" => {
                    return nil
                }
                "help" => {
                    command_help(strings::join(tokens[1..], " "), o.ui)
                    continue
                }
            }
            let (args, cfg, mutable err) = parse_command_line(tokens)
            if err == nil {
                err = generate_report_wrapper(copier.new_copy(), args, cfg, o)
            }
            if err != nil {
                o.ui.print_err(err)
            }
        }
    }
}

let generate_report_wrapper = generate_report

// greetings prints a brief welcome and some overall profile
// information before accepting interactive commands.
function greetings(p: &profile::Profile, ui: plugin::UI) {
    let num_label_units = identify_num_label_units(p, ui)
    let (ropt, err) = report_options(p, num_label_units, current_config())
    if err == nil {
        let mutable rpt = report::new(p, ropt)
        ui.print(strings::join(report::profile_labels(rpt), "\n"))
        if rpt.total() == 0 and p.sample_type.length() > 1 {
            ui.print("No samples were found with the default sample value type.")
            ui.print("Try \"sample_index\" command to analyze different sample values.", "\n")
        }
    }
    ui.print("Entering interactive mode (type \"help\" for commands, \"o\" for options)")
}

// Shortcuts represents composite commands that expand into a sequence
// of other commands.
type Shortcuts = {string: [string]}

function (a: Shortcuts).expand(mutable input: string) -> [string] {
    input = strings::trim_space(input)
    if a != nil {
        {
            let (r, ok) = a[input]
            if ok {
                return r
            }
        }
    }
    return [input]
}

let pprof_shortcuts: Shortcuts = { ":": ["focus=", "ignore=", "hide=", "tagfocus=", "tagignore="] }

// profile_shortcuts creates macros for convenience and backward compatibility.
function profile_shortcuts(p: &profile::Profile) -> Shortcuts {
    let mutable s = pprof_shortcuts
    for st in p.sample_type {
        let command = fmt::sprintf("sample_index=%s", st.type)
        s[st.type] = [command]
        s["total_" + st.type] = ["mean=0", command]
        s["mean_" + st.type] = ["mean=1", command]
    }
    return s
}

function sample_types(p: &profile::Profile) -> [string] {
    let mutable types = ([string])::with_length(p.sample_type.length())
    for (i, t) in p.sample_type {
        types[i] = t.type
    }
    return types
}

function print_current_options(p: &profile::Profile, ui: plugin::UI) {
    let mutable args: [string] = nil
    let mutable current = current_config()
    for f in config_fields {
        let n = f.name
        let mutable v = current.get(f)
        let mutable comment = ""
        when {
            f.choices.length() > 0 => {
                let values = ([string])::with_length(0).extend(f.choices)
                sort::strings(values)
                comment = "[" + strings::join(values, " | ") + "]"
            }
            n == "sample_index" => {
                let st = sample_types(p)
                if v == "" {
                    v = st[st.length() - 1]
                }
                comment = "[" + strings::join(st, " | ") + "]"
            }
            n == "source_path" => {
                continue
            }
            n == "nodecount" and v == "-1" => {
                comment = "default"
            }
            v == "" => {
                v = "\"\""
            }
        }
        if n == "granularity" and v == "" {
            v = "(default)"
        }
        if comment != "" {
            comment = comment_start + " " + comment
        }
        args = args.appending(fmt::sprintf("  %-25s = %-20s %s", n, v, comment))
    }
    sort::strings(args)
    ui.print(strings::join(args, "\n"))
}

// parse_command_line parses a command and returns the pprof command to
// execute and the configuration to use for the report.
function parse_command_line(input: [string]) -> ([string], Config, Error) {
    let mutable cmd = input[..<1]
    let mutable args = input[1..]
    let mutable name = cmd[0]
    let mutable c = pprof_commands[name]
    if c == nil {
        {
            let d = tail_digits_re.find_string(name)
            if d != "" and d != name {
                name = name[..<name.length() - d.length()]
                (cmd[0], args) = (name, ([string]) { d }.extend(args))
                c = pprof_commands[name]
            }
        }
    }
    if c == nil {
        {
            let (_, ok) = config_help[name]
            if ok {
                let mutable value = "<val>"
                if args.length() > 0 {
                    value = args[0]
                }
                return (nil, Config {}, fmt::errorf("did you mean: %s=%s", name, value))
            }
        }
        return (nil, Config {}, fmt::errorf("unrecognized command: %q", name))
    }
    if c.has_param {
        if args.length() == 0 {
            return (nil, Config {}, fmt::errorf("command %s requires an argument", name))
        }
        cmd = cmd.appending(args[0])
        args = args[1..]
    }
    let mutable vcopy = current_config()
    let mutable focus: string = ""
    let mutable ignore: string = ""
    {
        let mutable i = 0
        while i < args.length() {
            let t = args[i]
            {
                let (n, err) = strconv::parse_int(t, 10, 32)
                if err == nil {
                    vcopy.node_count = n as integer
                    i += 1
                    continue
                }
            }
            when t[0] is {
                '>' => {
                    let mutable output_file = t[1..]
                    if output_file == "" {
                        i += 1
                        if i >= args.length() {
                            return (nil, Config {}, fmt::errorf("unexpected end of line after >"))
                        }
                        output_file = args[i]
                    }
                    vcopy.output = output_file
                }
                '-' => {
                    if t == "--cum" or t == "-cum" {
                        vcopy.sort = "cum"
                        i += 1
                        continue
                    }
                    ignore = cat_regex(ignore, t[1..])
                }
                _ => {
                    focus = cat_regex(focus, t)
                }
            }
            i += 1
        }
    }
    if name == "tags" {
        if focus != "" {
            vcopy.tag_focus = focus
        }
        if ignore != "" {
            vcopy.tag_ignore = ignore
        }
    } else {
        if focus != "" {
            vcopy.focus = focus
        }
        if ignore != "" {
            vcopy.ignore = ignore
        }
    }
    if vcopy.node_count == -1 and (name == "text" or name == "top") {
        vcopy.node_count = 10
    }
    return (cmd, vcopy, nil)
}

function cat_regex(a: string, b: string) -> string {
    if a != "" and b != "" {
        return a + "|" + b
    }
    return a + b
}

// command_help displays help and usage information for all Commands
// and Variables or a specific Command or Variable.
function command_help(args: string, ui: plugin::UI) {
    if args == "" {
        let mutable help = usage(false)
        help = help + "\n  :   Clear focus/ignore/hide/tagfocus/tagignore\n\n  type \"help <cmd|option>\" for more information\n"
        ui.print(help)
        return
    }
    {
        let mutable c = pprof_commands[args]
        if c != nil {
            ui.print(c.help(args))
            return
        }
    }
    {
        let (help, ok) = config_help[args]
        if ok {
            ui.print(help + "\n")
            return
        }
    }
    ui.print_err("Unknown command: " + args)
}

// new_completer creates an autocompletion function for a set of commands.
function new_completer(fns: [string]) -> (string) -> string {
    return function(line: string) -> string {
        {
            let tokens = strings::fields(line)
            when tokens.length() is {
                0 => {
                }
                1 => {
                    {
                        let match = match_variable_or_command(tokens[0])
                        if match != "" {
                            return match
                        }
                    }
                }
                2 => {
                    if tokens[0] == "help" {
                        {
                            let match = match_variable_or_command(tokens[1])
                            if match != "" {
                                return tokens[0] + " " + match
                            }
                        }
                        return line
                    }
                    {
                        {
                            let cmd = pprof_commands[tokens[0]]
                            if cmd != nil and tokens[0] != "tags" {
                                let last_token_idx = tokens.length() - 1
                                let mutable last_token = tokens[last_token_idx]
                                if strings::has_prefix(last_token, "-") {
                                    last_token = "-" + function_completer(last_token[1..], fns)
                                } else {
                                    last_token = function_completer(last_token, fns)
                                }
                                return strings::join(tokens[..<last_token_idx].appending(last_token), " ")
                            }
                        }
                    }
                }
                _ => {
                    {
                        let cmd = pprof_commands[tokens[0]]
                        if cmd != nil and tokens[0] != "tags" {
                            let last_token_idx = tokens.length() - 1
                            let mutable last_token = tokens[last_token_idx]
                            if strings::has_prefix(last_token, "-") {
                                last_token = "-" + function_completer(last_token[1..], fns)
                            } else {
                                last_token = function_completer(last_token, fns)
                            }
                            return strings::join(tokens[..<last_token_idx].appending(last_token), " ")
                        }
                    }
                }
            }
        }
        return line
    }
}

// match_variable_or_command attempts to match a string token to the prefix of a Command.
function match_variable_or_command(mutable token: string) -> string {
    token = strings::to_lower(token)
    let mutable matches: [string] = nil
    for (cmd, _) in pprof_commands {
        if strings::has_prefix(cmd, token) {
            matches = matches.appending(cmd)
        }
    }
    matches = matches.extend(complete_config(token))
    if matches.length() == 1 {
        return matches[0]
    }
    return ""
}

// function_completer replaces provided substring with a function
// name retrieved from a profile if a single match exists. Otherwise,
// it returns unchanged substring. It defaults to no-op if the profile
// is not specified.
function function_completer(substring: string, fns: [string]) -> string {
    let mutable found = ""
    for f_name in fns {
        if strings::contains(f_name, substring) {
            if found != "" {
                return substring
            }
            found = f_name
        }
    }
    if found != "" {
        return found
    }
    return substring
}

function function_names(p: &profile::Profile) -> [string] {
    let mutable fns: [string] = nil
    for fn in p.function {
        fns = fns.appending(fn.name)
    }
    return fns
}
