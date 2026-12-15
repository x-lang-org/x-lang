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

// X 0.0.2 — src/cmd/vendor/github.com/google/pprof/internal/driver/commands.x
module driver

import bytes
import fmt
import io
import os
import os.exec
import runtime
import sort
import strings
import time
import "github.com/google/pprof/internal/plugin"
import "github.com/google/pprof/internal/report"

// Commands describes the commands accepted by pprof.
type Commands = {string: &Command}

// Command describes the actions for a pprof command. Includes a
// function for command-line completion, the report format to use
// during report generation, any postprocessing functions, and whether
// the command expects a regexp parameter (typically a function name).
struct Command {
    format: integer,
    post_process: PostProcessor,
    visualizer: PostProcessor,
    has_param: boolean,
    description: string,
    usage: string,
}

// Command.help returns a help string for a command.
function (c: &Command).help(name: string) -> string {
    let mutable message = c.description + "\n"
    if c.usage != "" {
        message += "  Usage:\n"
        let lines = strings::split(c.usage, "\n")
        for line in lines {
            message += fmt::sprintf("    %s\n", line)
        }
    }
    return message + "\n"
}

// add_command adds an additional command to the set of commands
// accepted by pprof. This enables extensions to add new commands for
// specialized visualization formats. If the command specified already
// exists, it is overwritten.
export function add_command(cmd: string, format: integer, post: PostProcessor, desc: string, usage: string) {
    pprof_commands[cmd] = &Command { format: format, post_process: post, visualizer: nil, has_param: false, description: desc, usage: usage }
}

// set_variable_default sets the default value for a pprof
// variable. This enables extensions to set their own defaults.
export function set_variable_default(variable: string, value: string) {
    configure(variable, value)
}

// PostProcessor is a function that applies post-processing to the report output
export type PostProcessor = (io::Reader, io::Writer, plugin::UI) -> Error

// interactive_mode is true if pprof is running on interactive mode, reading
// commands from its shell.
let mutable interactive_mode = false

// pprof_commands are the report generation commands recognized by pprof.
let mutable pprof_commands: Commands = {
    "comments": &Command {
        format: report::COMMENTS,
        post_process: nil,
        visualizer: nil,
        has_param: false,
        description: "Output all profile comments",
        usage: "",
    },
    "disasm": &Command {
        format: report::DIS,
        post_process: nil,
        visualizer: nil,
        has_param: true,
        description: "Output assembly listings annotated with samples",
        usage: list_help("disasm", true),
    },
    "dot": &Command {
        format: report::DOT,
        post_process: nil,
        visualizer: nil,
        has_param: false,
        description: "Outputs a graph in DOT format",
        usage: report_help("dot", false, true),
    },
    "list": &Command {
        format: report::LIST,
        post_process: nil,
        visualizer: nil,
        has_param: true,
        description: "Output annotated source for functions matching regexp",
        usage: list_help("list", false),
    },
    "peek": &Command {
        format: report::TREE,
        post_process: nil,
        visualizer: nil,
        has_param: true,
        description: "Output callers/callees of functions matching regexp",
        usage: "peek func_regex\nDisplay callers and callees of functions matching func_regex.",
    },
    "raw": &Command {
        format: report::RAW,
        post_process: nil,
        visualizer: nil,
        has_param: false,
        description: "Outputs a text representation of the raw profile",
        usage: "",
    },
    "tags": &Command {
        format: report::TAGS,
        post_process: nil,
        visualizer: nil,
        has_param: false,
        description: "Outputs all tags in the profile",
        usage: "tags [tag_regex]* [-ignore_regex]* [>file]\nList tags with key:value matching tag_regex and exclude ignore_regex.",
    },
    "text": &Command {
        format: report::TEXT,
        post_process: nil,
        visualizer: nil,
        has_param: false,
        description: "Outputs top entries in text form",
        usage: report_help("text", true, true),
    },
    "top": &Command {
        format: report::TEXT,
        post_process: nil,
        visualizer: nil,
        has_param: false,
        description: "Outputs top entries in text form",
        usage: report_help("top", true, true),
    },
    "traces": &Command {
        format: report::TRACES,
        post_process: nil,
        visualizer: nil,
        has_param: false,
        description: "Outputs all profile samples in text form",
        usage: "",
    },
    "tree": &Command {
        format: report::TREE,
        post_process: nil,
        visualizer: nil,
        has_param: false,
        description: "Outputs a text rendering of call graph",
        usage: report_help("tree", true, true),
    },
    "callgrind": &Command {
        format: report::CALLGRIND,
        post_process: nil,
        visualizer: away_from_tty("callgraph.out"),
        has_param: false,
        description: "Outputs a graph in callgrind format",
        usage: report_help("callgrind", false, true),
    },
    "proto": &Command {
        format: report::PROTO,
        post_process: nil,
        visualizer: away_from_tty("pb.gz"),
        has_param: false,
        description: "Outputs the profile in compressed protobuf format",
        usage: "",
    },
    "topproto": &Command {
        format: report::TOP_PROTO,
        post_process: nil,
        visualizer: away_from_tty("pb.gz"),
        has_param: false,
        description: "Outputs top entries in compressed protobuf format",
        usage: "",
    },
    "gif": &Command {
        format: report::DOT,
        post_process: invoke_dot("gif"),
        visualizer: away_from_tty("gif"),
        has_param: false,
        description: "Outputs a graph image in GIF format",
        usage: report_help("gif", false, true),
    },
    "pdf": &Command {
        format: report::DOT,
        post_process: invoke_dot("pdf"),
        visualizer: away_from_tty("pdf"),
        has_param: false,
        description: "Outputs a graph in PDF format",
        usage: report_help("pdf", false, true),
    },
    "png": &Command {
        format: report::DOT,
        post_process: invoke_dot("png"),
        visualizer: away_from_tty("png"),
        has_param: false,
        description: "Outputs a graph image in PNG format",
        usage: report_help("png", false, true),
    },
    "ps": &Command {
        format: report::DOT,
        post_process: invoke_dot("ps"),
        visualizer: away_from_tty("ps"),
        has_param: false,
        description: "Outputs a graph in PS format",
        usage: report_help("ps", false, true),
    },
    "svg": &Command {
        format: report::DOT,
        post_process: massage_dot_svg(),
        visualizer: away_from_tty("svg"),
        has_param: false,
        description: "Outputs a graph in SVG format",
        usage: report_help("svg", false, true),
    },
    "eog": &Command {
        format: report::DOT,
        post_process: invoke_dot("svg"),
        visualizer: invoke_visualizer("svg", ["eog"]),
        has_param: false,
        description: "Visualize graph through eog",
        usage: report_help("eog", false, false),
    },
    "evince": &Command {
        format: report::DOT,
        post_process: invoke_dot("pdf"),
        visualizer: invoke_visualizer("pdf", ["evince"]),
        has_param: false,
        description: "Visualize graph through evince",
        usage: report_help("evince", false, false),
    },
    "gv": &Command {
        format: report::DOT,
        post_process: invoke_dot("ps"),
        visualizer: invoke_visualizer("ps", ["gv --noantialias"]),
        has_param: false,
        description: "Visualize graph through gv",
        usage: report_help("gv", false, false),
    },
    "web": &Command {
        format: report::DOT,
        post_process: massage_dot_svg(),
        visualizer: invoke_visualizer("svg", browsers()),
        has_param: false,
        description: "Visualize graph through web browser",
        usage: report_help("web", false, false),
    },
    "kcachegrind": &Command {
        format: report::CALLGRIND,
        post_process: nil,
        visualizer: invoke_visualizer("grind", kcachegrind),
        has_param: false,
        description: "Visualize report in KCachegrind",
        usage: report_help("kcachegrind", false, false),
    },
    "weblist": &Command {
        format: report::WEB_LIST,
        post_process: nil,
        visualizer: invoke_visualizer("html", browsers()),
        has_param: true,
        description: "Display annotated source in a web browser",
        usage: list_help("weblist", false),
    },
}

// config_help contains help text per configuration parameter.
let mutable config_help: {string: string} = {
    "output": help_text("Output filename for file-based outputs"),
    "drop_negative": help_text("Ignore negative differences", "Do not show any locations with values <0."),
    "call_tree": help_text("Create a context-sensitive call tree", "Treat locations reached through different paths as separate."),
    "relative_percentages": help_text("Show percentages relative to focused subgraph", "If unset, percentages are relative to full graph before focusing", "to facilitate comparison with original graph."),
    "unit": help_text("Measurement units to display", "Scale the sample values to this unit.", "For time-based profiles, use seconds, milliseconds, nanoseconds, etc.", "For memory profiles, use megabytes, kilobytes, bytes, etc.", "Using auto will scale each value independently to the most natural unit."),
    "compact_labels": "Show minimal headers",
    "source_path": "Search path for source files",
    "trim_path": "Path to trim from source paths before search",
    "intel_syntax": help_text("Show assembly in Intel syntax", "Only applicable to commands `disasm` and `weblist`"),
    "nodecount": help_text("Max number of nodes to show", "Uses heuristics to limit the number of locations to be displayed.", "On graphs, dotted edges represent paths through nodes that have been removed."),
    "nodefraction": "Hide nodes below <f>*total",
    "edgefraction": "Hide edges below <f>*total",
    "trim": help_text("Honor nodefraction/edgefraction/nodecount defaults", "Set to false to get the full profile, without any trimming."),
    "focus": help_text("Restricts to samples going through a node matching regexp", "Discard samples that do not include a node matching this regexp.", "Matching includes the function name, filename or object name."),
    "ignore": help_text("Skips paths going through any nodes matching regexp", "If set, discard samples that include a node matching this regexp.", "Matching includes the function name, filename or object name."),
    "prune_from": help_text("Drops any functions below the matched frame.", "If set, any frames matching the specified regexp and any frames", "below it will be dropped from each sample."),
    "hide": help_text("Skips nodes matching regexp", "Discard nodes that match this location.", "Other nodes from samples that include this location will be shown.", "Matching includes the function name, filename or object name."),
    "show": help_text("Only show nodes matching regexp", "If set, only show nodes that match this location.", "Matching includes the function name, filename or object name."),
    "show_from": help_text("Drops functions above the highest matched frame.", "If set, all frames above the highest match are dropped from every sample.", "Matching includes the function name, filename or object name."),
    "tagroot": help_text("Adds pseudo stack frames for labels key/value pairs at the callstack root.", "A comma-separated list of label keys.", "The first key creates frames at the new root."),
    "tagleaf": help_text("Adds pseudo stack frames for labels key/value pairs at the callstack leaf.", "A comma-separated list of label keys.", "The last key creates frames at the new leaf."),
    "tagfocus": help_text("Restricts to samples with tags in range or matched by regexp", "Use name=value syntax to limit the matching to a specific tag.", "Numeric tag filter examples: 1kb, 1kb:10kb, memory=32mb:", "String tag filter examples: foo, foo.*bar, mytag=foo.*bar"),
    "tagignore": help_text("Discard samples with tags in range or matched by regexp", "Use name=value syntax to limit the matching to a specific tag.", "Numeric tag filter examples: 1kb, 1kb:10kb, memory=32mb:", "String tag filter examples: foo, foo.*bar, mytag=foo.*bar"),
    "tagshow": help_text("Only consider tags matching this regexp", "Discard tags that do not match this regexp"),
    "taghide": help_text("Skip tags matching this regexp", "Discard tags that match this regexp"),
    "divide_by": help_text("Ratio to divide all samples before visualization", "Divide all samples values by a constant, eg the number of processors or jobs."),
    "mean": help_text("Average sample value over first value (count)", "For memory profiles, report average memory per allocation.", "For time-based profiles, report average time per event."),
    "sample_index": help_text("Sample value to report (0-based index or name)", "Profiles contain multiple values per sample.", "Use sample_index=i to select the ith value (starting at 0)."),
    "normalize": help_text("Scales profile based on the base profile."),
    "flat": help_text("Sort entries based on own weight"),
    "cum": help_text("Sort entries based on cumulative weight"),
    "functions": help_text("Aggregate at the function level.", "Ignores the filename where the function was defined."),
    "filefunctions": help_text("Aggregate at the function level.", "Takes into account the filename where the function was defined."),
    "files": "Aggregate at the file level.",
    "lines": "Aggregate at the source code line level.",
    "addresses": help_text("Aggregate at the address level.", "Includes functions' addresses in the output."),
    "noinlines": help_text("Ignore inlines.", "Attributes inlined functions to their first out-of-line caller."),
    "showcolumns": help_text("Show column numbers at the source code line level."),
}

function help_text(s: [string]...) -> string {
    return strings::join(s, "\n") + "\n"
}

// usage returns a string describing the pprof commands and configuration
// options.  if commandLine is set, the output reflect cli usage.
function usage(command_line: boolean) -> string {
    let mutable prefix: string = ""
    if command_line {
        prefix = "-"
    }
    let fmt_help = function(c: string, d: string) -> string {
        return fmt::sprintf("    %-16s %s", c, strings::split_n(d, "\n", 2)[0])
    }
    let mutable commands: [string] = nil
    for (name, cmd) in pprof_commands {
        commands = commands.appending(fmt_help(prefix + name, cmd.description))
    }
    sort::strings(commands)
    let mutable help: string = ""
    if command_line {
        help = "  Output formats (select at most one):\n"
    } else {
        help = "  Commands:\n"
        commands = commands.appending(fmt_help("o/options", "List options and their current values"))
        commands = commands.appending(fmt_help("q/quit/exit/^D", "Exit pprof"))
    }
    help = help + strings::join(commands, "\n") + "\n\n" + "  Options:\n"
    let mutable variables: [string] = nil
    let mutable radio_strings: [string] = nil
    for f in config_fields {
        if f.choices.length() == 0 {
            variables = variables.appending(fmt_help(prefix + f.name, config_help[f.name]))
            continue
        }
        let mutable s = [fmt_help(f.name, "")]
        for choice in f.choices {
            s = s.appending("  " + fmt_help(prefix + choice, config_help[choice]))
        }
        radio_strings = radio_strings.appending(strings::join(s, "\n"))
    }
    sort::strings(variables)
    sort::strings(radio_strings)
    return help + strings::join(variables, "\n") + "\n\n" + "  Option groups (only set one per group):\n" + strings::join(radio_strings, "\n")
}

function report_help(c: string, cum: boolean, redirect: boolean) -> string {
    let mutable h = [c + " [n] [focus_regex]* [-ignore_regex]*", "Include up to n samples", "Include samples matching focus_regex, and exclude ignore_regex."]
    if cum {
        h[0] += " [-cum]"
        h = h.appending("-cum sorts the output by cumulative weight")
    }
    if redirect {
        h[0] += " >f"
        h = h.appending("Optionally save the report on the file f")
    }
    return strings::join(h, "\n")
}

function list_help(c: string, redirect: boolean) -> string {
    let mutable h = [c + "<func_regex|address> [-focus_regex]* [-ignore_regex]*", "Include functions matching func_regex, or including the address specified.", "Include samples matching focus_regex, and exclude ignore_regex."]
    if redirect {
        h[0] += " >f"
        h = h.appending("Optionally save the report on the file f")
    }
    return strings::join(h, "\n")
}

// browsers returns a list of commands to attempt for web visualization.
function browsers() -> [string] {
    let mutable cmds: [string] = nil
    {
        let user_browser = os::getenv("BROWSER")
        if user_browser != "" {
            cmds = cmds.appending(user_browser)
        }
    }
    when runtime::GOOS is {
        "darwin" => {
            cmds = cmds.appending("/usr/bin/open")
        }
        "windows" => {
            cmds = cmds.appending("cmd /c start")
        }
        _ => {
            cmds = cmds.extend(([string]) { "chrome", "google-chrome", "chromium", "firefox", "sensible-browser" })
            if os::getenv("DISPLAY") != "" {
                cmds = cmds.appending("xdg-open")
            }
        }
    }
    return cmds
}

let kcachegrind = ["kcachegrind"]

// away_from_tty saves the output in a file if it would otherwise go to
// the terminal screen. This is used to avoid dumping binary data on
// the screen.
function away_from_tty(format: string) -> PostProcessor {
    return function(input: io::Reader, mutable output: io::Writer, ui: plugin::UI) -> Error {
        if output == os::stdout and (ui.is_terminal() or interactive_mode) {
            let (mutable temp_file, err) = new_temp_file("", "profile", "." + format)
            if err != nil {
                return err
            }
            ui.print_err("Generating report in ", temp_file.name())
            output = temp_file
        }
        let (_, err) = io::copy(output, input)
        return err
    }
}

function invoke_dot(format: string) -> PostProcessor {
    return function(input: io::Reader, output: io::Writer, ui: plugin::UI) -> Error {
        let mutable cmd = exec::command("dot", "-T" + format)
        (cmd.stdin, cmd.stdout, cmd.stderr) = (input, output, os::stderr)
        {
            let err = cmd.run()
            if err != nil {
                return fmt::errorf("failed to execute dot. Is Graphviz installed? Error: %v", err)
            }
        }
        return nil
    }
}

// massage_dot_svg invokes the dot tool to generate an SVG image and alters
// the image to have panning capabilities when viewed in a browser.
function massage_dot_svg() -> PostProcessor {
    let generate_svg = invoke_dot("svg")
    return function(input: io::Reader, output: io::Writer, ui: plugin::UI) -> Error {
        let mutable base_svg = &bytes::Buffer {}
        {
            let err = generate_svg(input, base_svg, ui)
            if err != nil {
                return err
            }
        }
        let (_, err) = output.write(massage_svg(base_svg.string()) as [byte])
        return err
    }
}

function invoke_visualizer(suffix: string, visualizers: [string]) -> PostProcessor {
    return function(input: io::Reader, output: io::Writer, ui: plugin::UI) -> Error {
        let (mutable temp_file, mutable err) = new_temp_file(os::temp_dir(), "pprof", "." + suffix)
        if err != nil {
            return err
        }
        defer_delete_temp_file(temp_file.name())
        {
            let (_, err) = io::copy(temp_file, input)
            if err != nil {
                return err
            }
        }
        temp_file.close()
        for v in visualizers {
            let args = strings::split(v, " ")
            if args.length() == 0 {
                continue
            }
            let mutable viewer = exec::command(args[0], args[1..].appending(temp_file.name())...)
            viewer.stderr = os::stderr
            {
                err = viewer.start()
                if err == nil {
                    defer function(t: Channel<time::Time>) {
                        t.receive()
                    }(time::after(time::SECOND))
                    if not interactive_mode {
                        return viewer.wait()
                    }
                    return nil
                }
            }
        }
        return err
    }
}

// string_to_bool is a custom parser for bools. We avoid using strconv.ParseBool
// to remain compatible with old pprof behavior (e.g., treating "" as true).
function string_to_bool(s: string) -> (boolean, Error) {
    when strings::to_lower(s) is {
        "true" | "t" | "yes" | "y" | "1" | "" => {
            return (true, nil)
        }
        "false" | "f" | "no" | "n" | "0" => {
            return (false, nil)
        }
        _ => {
            return (false, fmt::errorf("illegal value \"%s\" for bool variable", s))
        }
    }
}
