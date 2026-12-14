// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package relnote supports working with release notes.
//
// Its main feature is the ability to merge Markdown fragments into a single
// document. (See [Merge].)
//
// This package has minimal imports, so that it can be vendored into the
// main go repo.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/build/relnote/relnote.go
module relnote

import bufio
import bytes
import errors
import fmt
import io
import io.fs
import path
import regexp
import slices
import strconv
import strings
import "rsc.io/markdown" as md

// new_parser returns a properly configured Markdown parser.
export function new_parser() -> &md::Parser {
    let mutable p = md::Parser {}
    p.heading_i_ds = true
    return &p
}

// check_fragment reports problems in a release-note fragment.
export function check_fragment(data: string) -> Error {
    let doc = new_parser().parse(data)
    let mutable txt = ""
    if doc.blocks.length() > 0 {
        txt = text(doc)
    }
    if not strings::contains(txt, "TODO") and not strings::contains_any(txt, ".?!") {
        return errors::new("File must contain a complete sentence or a TODO.")
    }
    return nil
}

// text returns all the text in a block, without any formatting.
function text(b: md::Block) -> string {
    {
        let b = b
        when b is {
            &md::Document as b => {
                return blocks_text(b.blocks)
            }
            &md::Heading as b => {
                return text(b.text)
            }
            &md::Text as b => {
                return inline_text(b.inline)
            }
            &md::CodeBlock as b => {
                return strings::join(b.text, "\n")
            }
            &md::HTMLBlock as b => {
                return strings::join(b.text, "\n")
            }
            &md::List as b => {
                return blocks_text(b.items)
            }
            &md::Item as b => {
                return blocks_text(b.blocks)
            }
            &md::Empty => {
                return ""
            }
            &md::Paragraph as b => {
                return text(b.text)
            }
            &md::Quote as b => {
                return blocks_text(b.blocks)
            }
            &md::ThematicBreak => {
                return "---"
            }
            _ => {
                panic(fmt::sprintf("unknown block type %T", b))
            }
        }
    }
}

// blocks_text returns all the text in a slice of block nodes.
function blocks_text(bs: [md::Block]) -> string {
    let mutable d = strings::Builder {}
    for b in bs {
        io::write_string(&d, text(b))
        fmt::fprintln(&d)
    }
    return d.string()
}

// inline_text returns all the next in a slice of inline nodes.
function inline_text(ins: [md::Inline]) -> string {
    let mutable buf = bytes::Buffer {}
    for in in ins {
        in.print_text(&buf)
    }
    return buf.string()
}

// merge combines the markdown documents (files ending in ".md") in the tree rooted
// at fs into a single document.
// The blocks of the documents are concatenated in lexicographic order by filename.
// Heading with no content are removed.
// The link keys must be unique, and are combined into a single map.
// Files in the "minor changes" directory (the unique directory matching the glob
// "*stdlib/*minor") are named after the package to which they refer, and will have
// the package heading inserted automatically and links to other standard library
// symbols expanded automatically. For example, if a file *stdlib/minor/bytes/f.md
// contains the text
// [Reader] implements `io::Reader`.
// then that will become
// [Reader](/pkg/bytes#Reader) implements [io.Reader](/pkg/io#Reader).
export function merge(fsys: fs::FS) -> (&md::Document, Error) {
    let (filenames, err) = sorted_markdown_filenames(fsys)
    if err != nil {
        return (nil, err)
    }
    let mutable doc = &md::Document { links: ({string: &md::Link})::new() }
    let mutable prev_pkg: string = ""
    for filename in filenames {
        let (newdoc, err) = parse_markdown_file(fsys, filename)
        if err != nil {
            return (nil, err)
        }
        if newdoc.blocks.length() == 0 {
            continue
        }
        let pkg = stdlib_package(filename)
        add_symbol_links(newdoc, pkg)
        if doc.blocks.length() > 0 {
            if pkg != "" and pkg != prev_pkg {
                let h = stdlib_package_heading(pkg, last_block(doc).pos().end_line)
                doc.blocks = doc.blocks.appending(h)
            }
            prev_pkg = pkg
            let last_line = last_block(doc).pos().end_line
            let delta = last_line + 2 - newdoc.blocks[0].pos().start_line
            for b in newdoc.blocks {
                add_lines(b, delta)
            }
        }
        for b in newdoc.blocks {
            {
                let (_, ok) = try_as<&md::Empty>(b)
                if not ok {
                    doc.blocks = doc.blocks.appending(b)
                }
            }
        }
        for (key, link) in newdoc.links {
            if doc.links[key] != nil {
                return (nil, fmt::errorf("duplicate link reference %q; second in %s", key, filename))
            }
            doc.links[key] = link
        }
    }
    doc.blocks = remove_empty_sections(doc.blocks)
    if doc.blocks.length() > 0 and doc.links.length() > 0 {
        let mutable last_pos = last_block(doc).pos()
        last_pos.start_line += 2
        last_pos.end_line += 2
        doc.blocks = doc.blocks.appending(&md::Empty { position: last_pos })
    }
    return (doc, nil)
}

// stdlib_package returns the standard library package for the given filename.
// If the filename does not represent a package, it returns the empty string.
// A filename represents package P if it is in a directory matching the glob
// "*stdlib/*minor/P".
function stdlib_package(filename: string) -> string {
    let (mutable dir, mutable rest, _) = strings::cut(filename, "/")
    if not strings::has_suffix(dir, "stdlib") {
        return ""
    }
    (dir, rest, _) = strings::cut(rest, "/")
    if not strings::has_suffix(dir, "minor") {
        return ""
    }
    let pkg = path::dir(rest)
    if pkg == "." {
        return ""
    }
    return pkg
}

function stdlib_package_heading(pkg: string, last_line: integer) -> &md::Heading {
    let line = last_line + 2
    let pos = md::Position { start_line: line, end_line: line }
    return &md::Heading { position: pos, level: 4, text: &md::Text { position: pos, inline: [&md::Link { inner: [&md::Code { text: pkg }], url: "/pkg/" + pkg + "/" }] } }
}

// remove_empty_sections removes headings with no content. A heading has no content
// if there are no blocks between it and the next heading at the same level, or the
// end of the document.
function remove_empty_sections(bs: [md::Block]) -> [md::Block] {
    let mutable res = bs[..<0]
    let mutable delta = 0
    let rem = function(level: integer) {
        while res.length() > 0 {
            let last = res[res.length() - 1]
            {
                let (lh, ok) = try_as<&md::Heading>(last)
                if ok and lh.level >= level {
                    res = res[..<res.length() - 1]
                    delta += lh.position.end_line - lh.position.start_line + 2
                } else {
                    break
                }
            }
        }
    }
    for b in bs {
        {
            let (h, ok) = try_as<&md::Heading>(b)
            if ok {
                rem(h.level)
            }
        }
        add_lines(b, -delta)
        res = res.appending(b)
    }
    rem(1)
    return res
}

function sorted_markdown_filenames(fsys: fs::FS) -> ([string], Error) {
    let mutable filenames: [string] = nil
    let err = fs::walk_dir(fsys, ".", function(path: string, d: fs::DirEntry, err: Error) -> Error {
        if err != nil {
            return err
        }
        if not d.is_dir() and strings::has_suffix(path, ".md") {
            filenames = filenames.appending(path)
        }
        return nil
    })
    if err != nil {
        return (nil, err)
    }
    slices::sort(filenames)
    return (filenames, nil)
}

// last_block returns the last block in the document.
// It panics if the document has no blocks.
function last_block(doc: &md::Document) -> md::Block {
    return doc.blocks[doc.blocks.length() - 1]
}

// add_lines adds n lines to the position of b.
// n can be negative.
function add_lines(b: md::Block, n: integer) {
    let mutable pos = position(b)
    pos.start_line += n
    pos.end_line += n
}

function position(b: md::Block) -> &md::Position {
    {
        let b = b
        when b is {
            &md::Heading as b => {
                return &b.position
            }
            &md::Text as b => {
                return &b.position
            }
            &md::CodeBlock as b => {
                return &b.position
            }
            &md::HTMLBlock as b => {
                return &b.position
            }
            &md::List as b => {
                return &b.position
            }
            &md::Item as b => {
                return &b.position
            }
            &md::Empty as b => {
                return &b.position
            }
            &md::Paragraph as b => {
                return &b.position
            }
            &md::Quote as b => {
                return &b.position
            }
            &md::ThematicBreak as b => {
                return &b.position
            }
            _ => {
                panic(fmt::sprintf("unknown block type %T", b))
            }
        }
    }
}

function parse_markdown_file(fsys: fs::FS, path: string) -> (&md::Document, Error) {
    let (f, mutable err) = fsys.open(path)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    let mutable data: [byte] = nil
    (data, err) = io::read_all(f)
    if err != nil {
        return (nil, err)
    }
    let in = data as string
    let doc = new_parser().parse(in)
    return (doc, nil)
}

// An APIFeature is a symbol mentioned in an API file,
// like the ones in the main go repo in the api directory.
export struct APIFeature {
    export package: string,
    export build: string,
    export feature: string,
    export issue: integer,
}

// This regexp has four capturing groups: package, build, feature and issue.
let mutable api_file_line_regexp = regexp::must_compile("^pkg ([^ \\t]+)[ \\t]*(\\([^)]+\\))?, ([^#]*)(#\\d+)?$")

// parse_api_file parses a file in the api format and returns a list of the file's features.
// A feature is represented by a single line that looks like
// pkg PKG (BUILD) FEATURE #ISSUE
// where the BUILD and ISSUE may be absent.
function parse_api_file(fsys: fs::FS, filename: string) -> ([APIFeature], Error) {
    let (f, err) = fsys.open(filename)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    let mutable features: [APIFeature] = nil
    let mutable scan = bufio::new_scanner(f)
    while scan.scan() {
        let line = strings::trim_space(scan.text())
        if line == "" or line[0] == '#' {
            continue
        }
        let matches = api_file_line_regexp.find_string_submatch(line)
        if matches.length() == 0 {
            return (nil, fmt::errorf("%s: malformed line %q", filename, line))
        }
        if matches.length() != 5 {
            return (nil, fmt::errorf("wrong number of matches for line %q", line))
        }
        let mutable f = APIFeature { package: matches[1], build: matches[2], feature: strings::trim_space(matches[3]) }
        {
            let issue = matches[4]
            if issue != "" {
                let mutable err: Error = nil
                (f.issue, err) = strconv::atoi(issue[1..])
                if err != nil {
                    return (nil, err)
                }
            }
        }
        features = features.appending(f)
    }
    if scan.err() != nil {
        return (nil, scan.err())
    }
    return (features, nil)
}

// group_api_features_by_file returns a map of the given features keyed by
// the doc filename that they are associated with.
// A feature with package P and issue N should be documented in the file
// "P/N.md".
export function group_api_features_by_file(fs: [APIFeature]) -> ({string: [APIFeature]}, Error) {
    let mutable m = ({string: [APIFeature]})::new()
    for f in fs {
        if f.issue == 0 {
            return (nil, fmt::errorf("%+v: zero issue", f))
        }
        let filename = fmt::sprintf("%s/%d.md", f.package, f.issue)
        m[filename] = m[filename].appending(f)
    }
    return (m, nil)
}

// check_api_file reads the api file at filename in apiFS, and checks the corresponding
// release-note files under docFS. It checks that the files exist and that they have
// some minimal content (see `check_fragment`).
// The docRoot argument is the path from the repo or project root to the root of docFS.
// It is used only for error messages.
export function check_api_file(api_fs: fs::FS, filename: string, doc_fs: fs::FS, doc_root: string) -> Error {
    let (features, mutable err) = parse_api_file(api_fs, filename)
    if err != nil {
        return err
    }
    let mutable by_file: {string: [APIFeature]} = nil
    (by_file, err) = group_api_features_by_file(features)
    if err != nil {
        return err
    }
    let mutable filenames: [string] = nil
    for fn in by_file.keys() {
        filenames = filenames.appending(fn)
    }
    slices::sort(filenames)
    let mutable mc_dir: string = ""
    (mc_dir, err) = minor_changes_dir(doc_fs)
    if err != nil {
        return err
    }
    let mutable errs: [Error] = nil
    for fn in filenames {
        fn = path::join(mc_dir, fn)
        {
            let err = check_fragment_file(doc_fs, fn)
            if err != nil {
                errs = errs.appending(fmt::errorf("%s: %v\nSee doc/README.md for more information.", path::join(doc_root, fn), err))
            }
        }
    }
    return errors::join(errs...)
}

// minor_changes_dir returns the unique directory in docFS that corresponds to the
// "Minor changes to the standard library" section of the release notes.
function minor_changes_dir(doc_fs: fs::FS) -> (string, Error) {
    let (dirs, err) = fs::glob(doc_fs, "*stdlib/*minor")
    if err != nil {
        return ("", err)
    }
    let mutable bad: string = ""
    if dirs.length() == 0 {
        bad = "No"
    } else if dirs.length() > 1 {
        bad = "More than one"
    }
    if bad != "" {
        return ("", fmt::errorf("%s directory matches *stdlib/*minor.\nThis shouldn't happen; please file a bug at https://go.dev/issues/new.", bad))
    }
    return (dirs[0], nil)
}

function check_fragment_file(fsys: fs::FS, filename: string) -> Error {
    let (f, mutable err) = fsys.open(filename)
    if err != nil {
        if errors::is(err, fs::err_not_exist) {
            err = errors::new("File does not exist. Every API change must have a corresponding release note file.")
        }
        return err
    }
    defer f.close()
    let mutable data: [byte] = nil
    (data, err) = io::read_all(f)
    if err != nil {
        return err
    }
    return check_fragment(data as string)
}
