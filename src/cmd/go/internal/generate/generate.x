// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package generate implements the “go generate” command.

// Translated from go1.27.5 src/cmd/go/internal/generate/generate.go
module generate

import bufio
import bytes
import context
import fmt
import go.parser
import go.token
import io
import log
import os
import os.exec
import path.filepath
import regexp
import slices
import strconv
import strings
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.load
import cmd.go.internal.modload
import cmd.go.internal.str
import cmd.go.internal.work
import cmd.internal.pathcache
import go.ast

export let mutable cmd_generate = &base::Command {
    run: run_generate,
    usage_line: "go generate [-run regexp] [-n] [-v] [-x] [build flags] [file.go... | packages]",
    short: "generate Go files by processing source",
    long: "\nGenerate runs commands described by directives within existing\nfiles. Those commands can run any process but the intent is to\ncreate or update Go source files.\n\nGo generate is never run automatically by go build, go test,\nand so on. It must be run explicitly.\n\nGo generate scans the file for directives, which are lines of\nthe form,\n\n\t//go:generate command argument...\n\n(note: no leading spaces and no space in \"//go\") where command\nis the generator to be run, corresponding to an executable file\nthat can be run locally. It must either be in the shell path\n(gofmt), a fully qualified path (/usr/you/bin/mytool), or a\ncommand alias, described below.\n\nNote that go generate does not parse the file, so lines that look\nlike directives in comments or multiline strings will be treated\nas directives.\n\nThe arguments to the directive are space-separated tokens or\ndouble-quoted strings passed to the generator as individual\narguments when it is run.\n\nQuoted strings use Go syntax and are evaluated before execution; a\nquoted string appears as a single argument to the generator.\n\nTo convey to humans and machine tools that code is generated,\ngenerated source should have a line that matches the following\nregular expression (in Go syntax):\n\n\t^// Code generated .* DO NOT EDIT\\.$\n\nThis line must appear before the first non-comment, non-blank\ntext in the file.\n\nGo generate sets several variables when it runs the generator:\n\n\t$GOARCH\n\t\tThe execution architecture (arm, amd64, etc.)\n\t$GOOS\n\t\tThe execution operating system (linux, windows, etc.)\n\t$GOFILE\n\t\tThe base name of the file.\n\t$GOLINE\n\t\tThe line number of the directive in the source file.\n\t$GOPACKAGE\n\t\tThe name of the package of the file containing the directive.\n\t$GOROOT\n\t\tThe GOROOT directory for the 'go' command that invoked the\n\t\tgenerator, containing the Go toolchain and standard library.\n\t$DOLLAR\n\t\tA dollar sign.\n\t$PATH\n\t\tThe $PATH of the parent process, with $GOROOT/bin\n\t\tplaced at the beginning. This causes generators\n\t\tthat execute 'go' commands to use the same 'go'\n\t\tas the parent 'go generate' command.\n\nOther than variable substitution and quoted-string evaluation, no\nspecial processing such as \"globbing\" is performed on the command\nline.\n\nAs a last step before running the command, any invocations of any\nenvironment variables with alphanumeric names, such as $GOFILE or\n$HOME, are expanded throughout the command line. The syntax for\nvariable expansion is $NAME on all operating systems. Due to the\norder of evaluation, variables are expanded even inside quoted\nstrings. If the variable NAME is not set, $NAME expands to the\nempty string.\n\nA directive of the form,\n\n\t//go:generate -command xxx args...\n\nspecifies, for the remainder of this source file only, that the\nstring xxx represents the command identified by the arguments. This\ncan be used to create aliases or to handle multiword generators.\nFor example,\n\n\t//go:generate -command foo go tool foo\n\nspecifies that the command \"foo\" represents the generator\n\"go tool foo\".\n\nGenerate processes packages in the order given on the command line,\none at a time. If the command line lists .go files from a single directory,\nthey are treated as a single package. Within a package, generate processes the\nsource files in a package in file name order, one at a time. Within\na source file, generate runs generators in the order they appear\nin the file, one at a time. The go generate tool also sets the build\ntag \"generate\" so that files may be examined by go generate but ignored\nduring build.\n\nFor packages with invalid code, generate processes only source files with a\nvalid package clause.\n\nIf any generator returns an error exit status, \"go generate\" skips\nall further processing for that package.\n\nThe generator is run in the package's source directory.\n\nGo generate accepts two specific flags:\n\n\t-run=\"\"\n\t\tif non-empty, specifies a regular expression to select\n\t\tdirectives whose full original source text (excluding\n\t\tany trailing spaces and final newline) matches the\n\t\texpression.\n\n\t-skip=\"\"\n\t\tif non-empty, specifies a regular expression to suppress\n\t\tdirectives whose full original source text (excluding\n\t\tany trailing spaces and final newline) matches the\n\t\texpression. If a directive matches both the -run and\n\t\tthe -skip arguments, it is skipped.\n\nIt also accepts the standard build flags including -v, -n, and -x.\nThe -v flag prints the names of packages and files as they are\nprocessed.\nThe -n flag prints commands that would be executed.\nThe -x flag prints commands as they are executed.\n\nFor more about build flags, see 'go help build'.\n\nFor more about specifying packages, see 'go help packages'.\n\t",
}

let mutable generate_run_flag: string = ""

let mutable generate_run_re: &regexp::Regexp = nil

let mutable generate_skip_flag: string = ""

let mutable generate_skip_re: &regexp::Regexp = nil

function init() {
    work::add_build_flags(cmd_generate, work::OMIT_BUILD_ONLY_FLAGS)
    cmd_generate.flag.string_var(&generate_run_flag, "run", "", "")
    cmd_generate.flag.string_var(&generate_skip_flag, "skip", "", "")
}

function run_generate(ctx: context::Context, cmd: &base::Command, args: [string]) {
    let mutable module_loader = modload::new_loader()
    module_loader.init_workfile()
    if generate_run_flag != "" {
        let mutable err: Error = nil
        (generate_run_re, err) = regexp::compile(generate_run_flag)
        if err != nil {
            log::fatalf("generate: %s", err)
        }
    }
    if generate_skip_flag != "" {
        let mutable err: Error = nil
        (generate_skip_re, err) = regexp::compile(generate_skip_flag)
        if err != nil {
            log::fatalf("generate: %s", err)
        }
    }
    cfg::build_context.build_tags = cfg::build_context.build_tags.appending("generate")
    let mutable printed = false
    let pkg_opts = load::PackageOpts { ignore_imports: true }
    for pkg in load::packages_and_errors(module_loader, ctx, pkg_opts, args) {
        if module_loader.enabled() and pkg.package_public.module != nil and not pkg.package_public.module.main {
            if not printed {
                fmt::fprintf(os::stderr, "go: not generating in packages in dependency modules\n")
                printed = true
            }
            continue
        }
        if pkg.package_public.error != nil and pkg.internal_all_go_files().length() == 0 {
            base::errorf("%v", pkg.package_public.error)
        }
        for file in pkg.internal_go_files() {
            if not generate(file) {
                break
            }
        }
        for file in pkg.internal_x_go_files() {
            if not generate(file) {
                break
            }
        }
    }
    base::exit_if_errors()
}

// generate runs the generation directives for a single file.
function generate(abs_file: string) -> boolean {
    let (src, mutable err) = os::read_file(abs_file)
    if err != nil {
        log::fatalf("generate: %s", err)
    }
    let mutable file_pkg: &ast::File = nil
    (file_pkg, err) = parser::parse_file(token::new_file_set(), "", src, parser::PACKAGE_CLAUSE_ONLY | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        return true
    }
    let mutable g = &Generator {
        r: bytes::new_reader(src),
        path: abs_file,
        pkg: file_pkg.name.string(),
        commands: ({string: [string]})::new(),
    }
    return g.run()
}

// A Generator represents the state of a single Go source file
// being scanned for generator commands.
export struct Generator {
    r: io::Reader,
    path: string,
    dir: string,
    file: string,
    pkg: string,
    commands: {string: [string]},
    line_num: integer,
    env: [string],
}

// Generator.run runs the generators in the current file.
function (mutable g: &Generator).run() -> boolean {
    let mutable ok: boolean = false
    defer function() {
        let e = recover()
        if e != nil {
            ok = false
            if e != stop {
                panic(e)
            }
            base::set_exit_status(1)
        }
    }()
    (g.dir, g.file) = filepath::split(g.path)
    g.dir = filepath::clean(g.dir)
    if cfg::build_v {
        fmt::fprintf(os::stderr, "%s\n", base::short_path(g.path))
    }
    let mutable input = bufio::new_reader(g.r)
    let mutable err: Error = nil
    loop {
        g.line_num += 1
        let mutable buf: [byte] = nil
        (buf, err) = input.read_slice('\n')
        if err == bufio::err_buffer_full {
            if is_go_generate(buf) {
                g.errorf("directive too long")
            }
            while err == bufio::err_buffer_full {
                (_, err) = input.read_slice('\n')
            }
            if err != nil {
                break
            }
            continue
        }
        if err != nil {
            if err == io::eof and is_go_generate(buf) {
                err = io::err_unexpected_eof
            }
            break
        }
        if not is_go_generate(buf) {
            continue
        }
        if generate_run_flag != "" and not generate_run_re.match(bytes::trim_space(buf)) {
            continue
        }
        if generate_skip_flag != "" and generate_skip_re.match(bytes::trim_space(buf)) {
            continue
        }
        g.set_env()
        let words = g.split(buf as string)
        if words.length() == 0 {
            g.errorf("no arguments to directive")
        }
        if words[0] == "-command" {
            g.set_shorthand(words)
            continue
        }
        if cfg::build_n or cfg::build_x {
            fmt::fprintf(os::stderr, "%s\n", strings::join(words, " "))
        }
        if cfg::build_n {
            continue
        }
        g.exec(words)
    }
    if err != nil and err != io::eof {
        g.errorf("error reading %s: %s", base::short_path(g.path), err)
    }
    return true
}

function is_go_generate(buf: [byte]) -> boolean {
    return bytes::has_prefix(buf, "//go:generate " as [byte]) or bytes::has_prefix(buf, "//go:generate\t" as [byte])
}

// Generator.set_env sets the extra environment variables used when executing a
// single go:generate command.
function (mutable g: &Generator).set_env() {
    let mutable env = [
        "GOROOT=" + cfg::goroot, "GOARCH=" + cfg::build_context.goarch,
        "GOOS=" + cfg::build_context.goos, "GOFILE=" + g.file,
        "GOLINE=" + strconv::itoa(g.line_num), "GOPACKAGE=" + g.pkg, "DOLLAR=" + "$"
    ]
    env = base::append_path(env)
    env = base::append_pwd(env, g.dir)
    g.env = env
}

// Generator.split breaks the line into words, evaluating quoted
// strings and evaluating environment variables.
// The initial //go:generate element is present in line.
function (mutable g: &Generator).split(mutable line: string) -> [string] {
    let mutable words: [string] = nil
    line = line["//go:generate ".length()..<line.length() - 1]
    if line.length() > 0 and line[line.length() - 1] == '\r' {
        line = line[..<line.length() - 1]
    }
    label 'words:
    loop {
        line = strings::trim_left(line, " \t")
        if line.length() == 0 {
            break
        }
        if line[0] == '"' {
            {
                let mutable i = 1
                while i < line.length() {
                    let c = line[i]
                    when c is {
                        '\\' => {
                            if i + 1 == line.length() {
                                g.errorf("bad backslash")
                            }
                            i += 1
                        }
                        '"' => {
                            let (word, err) = strconv::unquote(line[0..<i + 1])
                            if err != nil {
                                g.errorf("bad quoted string")
                            }
                            words = words.appending(word)
                            line = line[i + 1..]
                            if line.length() > 0 and line[0] != ' ' and line[0] != '\t' {
                                g.errorf("expect space after quoted argument")
                            }
                            continue 'words
                        }
                    }
                    i += 1
                }
            }
            g.errorf("mismatched quoted string")
        }
        let mutable i = strings::index_any(line, " \t")
        if i < 0 {
            i = line.length()
        }
        words = words.appending(line[0..<i])
        line = line[i..]
    }
    if words.length() > 0 and g.commands[words[0]] != nil {
        let tmp_cmd_words = (nil as [string]).extend(g.commands[words[0]])
        words = tmp_cmd_words.extend(words[1..])
    }
    for (i, word) in words {
        words[i] = os::expand(word, g.expand_var)
    }
    return words
}

let stop = fmt::errorf("error in generation")

// Generator.errorf logs an error message prefixed with the file and line number.
// It then exits the program (with exit status 1) because generation stops
// at the first error.
function (g: &Generator).errorf(format: string, args: [any]...) {
    fmt::fprintf(os::stderr, "%s:%d: %s\n", base::short_path(g.path), g.line_num, fmt::sprintf(format, args...))
    panic(stop)
}

// Generator.expand_var expands the $XXX invocation in word. It is called
// by os.Expand.
function (g: &Generator).expand_var(word: string) -> string {
    let w = word + "="
    for e in g.env {
        if strings::has_prefix(e, w) {
            return e[w.length()..]
        }
    }
    return os::getenv(word)
}

// Generator.set_shorthand installs a new shorthand as defined by a -command directive.
function (mutable g: &Generator).set_shorthand(words: [string]) {
    if words.length() == 1 {
        g.errorf("no command specified for -command")
    }
    let command = words[1]
    if g.commands[command] != nil {
        g.errorf("command %q multiply defined", command)
    }
    g.commands[command] = slices::clip(words[2..])
}

// Generator.exec runs the command specified by the argument. The first word is
// the command name itself.
function (mutable g: &Generator).exec(words: [string]) {
    let mutable path = words[0]
    if path != "" and not strings::contains(path, os::PATH_SEPARATOR as string) {
        let (goroot_bin_path, err) = pathcache::look_path(filepath::join(cfg::goroo_tbin, path))
        if err == nil {
            path = goroot_bin_path
        }
    }
    let mutable cmd = exec::command(path, words[1..]...)
    cmd.args[0] = words[0]
    cmd.stdout = os::stdout
    cmd.stderr = os::stderr
    cmd.dir = g.dir
    cmd.env = str::string_list(cfg::orig_env, g.env)
    let err = cmd.run()
    if err != nil {
        g.errorf("running %q: %s", words[0], err)
    }
}
