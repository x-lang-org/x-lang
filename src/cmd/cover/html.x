// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cover/html.go
module main

import bufio
import cmd.internal.browser
import fmt
import html.template
import io
import math
import os
import path.filepath
import strings
import "golang.org/x/tools/cover"

// html_output reads the profile data from profile and generates an HTML
// coverage report, writing it to outfile. If outfile is empty,
// it writes the report to a temporary file and opens it in a web browser.
function html_output(profile: string, outfile: string) -> Error {
    let (profiles, mutable err) = cover::parse_profiles(profile)
    if err != nil {
        return err
    }
    let mutable d = TemplateData {}
    let mutable dirs: {string: &Pkg} = nil
    (dirs, err) = find_pkgs(profiles)
    if err != nil {
        return err
    }
    for profile in profiles {
        let fn = profile.file_name
        if profile.mode == "set" {
            d.set = true
        }
        let (file, mutable err) = find_file(dirs, fn)
        if err != nil {
            return err
        }
        let mutable src: [byte] = nil
        (src, err) = os::read_file(file)
        if err != nil {
            return fmt::errorf("can't read %q: %v", fn, err)
        }
        let mutable buf = strings::Builder {}
        err = html_gen(&buf, src, profile.boundaries(src))
        if err != nil {
            return err
        }
        d.files = d.files.appending(&TemplateFile { name: fn, body: buf.string() as template::HTML, coverage: percent_covered(profile) })
    }
    let mutable out: &os::File = nil
    if outfile == "" {
        let mutable dir: string = ""
        (dir, err) = os::mkdir_temp("", "cover")
        if err != nil {
            return err
        }
        (out, err) = os::create(filepath::join(dir, "coverage.html"))
    } else {
        (out, err) = os::create(outfile)
    }
    if err != nil {
        return err
    }
    err = html_template.execute(out, d)
    {
        let err2 = out.close()
        if err == nil {
            err = err2
        }
    }
    if err != nil {
        return err
    }
    if outfile == "" {
        if not browser::open("file://" + out.name()) {
            fmt::fprintf(os::stderr, "HTML output written to %s\n", out.name())
        }
    }
    return nil
}

// percent_covered returns, as a percentage, the fraction of the statements in
// the profile covered by the test run.
// In effect, it reports the coverage of a given source file.
function percent_covered(p: &cover::Profile) -> float {
    let mutable total: int64 = 0
    let mutable covered: int64 = 0
    for b in p.blocks {
        total += b.num_stmt as int64
        if b.count > 0 {
            covered += b.num_stmt as int64
        }
    }
    if total == 0 {
        return 0
    }
    return (covered as float) / (total as float) * 100
}

// html_gen generates an HTML coverage report with the provided filename,
// source code, and tokens, and writes it to the given Writer.
function html_gen(w: io::Writer, src: [byte], mutable boundaries: [cover::Boundary]) -> Error {
    let mutable dst = bufio::new_writer(w)
    for i in 0..<src.length() {
        while boundaries.length() > 0 and boundaries[0].offset == i {
            let b = boundaries[0]
            if b.start {
                let mutable n = 0
                if b.count > 0 {
                    n = (math::floor(b.norm * 9) as integer) + 1
                }
                fmt::fprintf(dst, "<span class=\"cov%v\" title=\"%v\">", n, b.count)
            } else {
                dst.write_string("</span>")
            }
            boundaries = boundaries[1..]
        }
        {
            let b = src[i]
            when b is {
                '>' => {
                    dst.write_string("&gt;")
                }
                '<' => {
                    dst.write_string("&lt;")
                }
                '&' => {
                    dst.write_string("&amp;")
                }
                '\t' => {
                    dst.write_string("        ")
                }
                _ => {
                    dst.write_byte(b)
                }
            }
        }
    }
    return dst.flush()
}

// rgb returns an rgb value for the specified coverage value
// between 0 (no coverage) and 10 (max coverage).
function rgb(n: integer) -> string {
    if n == 0 {
        return "rgb(192, 0, 0)"
    }
    let r = 128 - 12 * (n - 1)
    let g = 128 + 12 * (n - 1)
    let b = 128 + 3 * (n - 1)
    return fmt::sprintf("rgb(%v, %v, %v)", r, g, b)
}

// colors generates the CSS rules for coverage colors.
function colors() -> template::CSS {
    let mutable buf = strings::Builder {}
    {
        let mutable i = 0
        while i < 11 {
            fmt::fprintf(&buf, ".cov%v { color: %v }\n", i, rgb(i))
            i += 1
        }
    }
    return buf.string() as template::CSS
}

let mutable html_template = template::must(template::new("html").funcs({ "colors": colors }).parse(TMPL_HTML))

struct TemplateData {
    export files: [&TemplateFile],
    export set: boolean,
}

// TemplateData.package_name returns a name for the package being shown.
// It does this by choosing the penultimate element of the path
// name, so foo.bar/baz/foo.go chooses 'baz'. This is cheap
// and easy, avoids parsing the Go file, and gets a better answer
// for package main. It returns the empty string if there is
// a problem.
export function (td: TemplateData).package_name() -> string {
    if td.files.length() == 0 {
        return ""
    }
    let file_name = td.files[0].name
    let elems = strings::split(file_name, "/")
    {
        let mutable i = elems.length() - 2
        while i >= 0 {
            if elems[i] != "" {
                return elems[i]
            }
            i -= 1
        }
    }
    return ""
}

struct TemplateFile {
    export name: string,
    export body: template::HTML,
    export coverage: float,
}

const TMPL_HTML = "\n<!DOCTYPE html>\n<html>\n\t<head>\n\t\t<meta http-equiv=\"Content-Type\" content=\"text/html; charset=utf-8\">\n\t\t<title>{{$pkg := .PackageName}}{{if $pkg}}{{$pkg}}: {{end}}Go Coverage Report</title>\n\t\t<style>\n\t\t\tbody {\n\t\t\t\tbackground: black;\n\t\t\t\tcolor: rgb(80, 80, 80);\n\t\t\t}\n\t\t\tbody, pre, #legend span {\n\t\t\t\tfont-family: Menlo, monospace;\n\t\t\t\tfont-weight: bold;\n\t\t\t}\n\t\t\t#topbar {\n\t\t\t\tbackground: black;\n\t\t\t\tposition: fixed;\n\t\t\t\ttop: 0; left: 0; right: 0;\n\t\t\t\theight: 42px;\n\t\t\t\tborder-bottom: 1px solid rgb(80, 80, 80);\n\t\t\t}\n\t\t\t#content {\n\t\t\t\tmargin-top: 50px;\n\t\t\t}\n\t\t\t#nav, #legend {\n\t\t\t\tfloat: left;\n\t\t\t\tmargin-left: 10px;\n\t\t\t}\n\t\t\t#legend {\n\t\t\t\tmargin-top: 12px;\n\t\t\t}\n\t\t\t#nav {\n\t\t\t\tmargin-top: 10px;\n\t\t\t}\n\t\t\t#legend span {\n\t\t\t\tmargin: 0 5px;\n\t\t\t}\n\t\t\t{{colors}}\n\t\t</style>\n\t</head>\n\t<body>\n\t\t<div id=\"topbar\">\n\t\t\t<div id=\"nav\">\n\t\t\t\t<select id=\"files\">\n\t\t\t\t{{range $i, $f := .Files}}\n\t\t\t\t<option value=\"file{{$i}}\">{{$f.Name}} ({{printf \"%.1f\" $f.Coverage}}%)</option>\n\t\t\t\t{{end}}\n\t\t\t\t</select>\n\t\t\t</div>\n\t\t\t<div id=\"legend\">\n\t\t\t\t<span>not tracked</span>\n\t\t\t{{if .Set}}\n\t\t\t\t<span class=\"cov0\">not covered</span>\n\t\t\t\t<span class=\"cov8\">covered</span>\n\t\t\t{{else}}\n\t\t\t\t<span class=\"cov0\">no coverage</span>\n\t\t\t\t<span class=\"cov1\">low coverage</span>\n\t\t\t\t<span class=\"cov2\">*</span>\n\t\t\t\t<span class=\"cov3\">*</span>\n\t\t\t\t<span class=\"cov4\">*</span>\n\t\t\t\t<span class=\"cov5\">*</span>\n\t\t\t\t<span class=\"cov6\">*</span>\n\t\t\t\t<span class=\"cov7\">*</span>\n\t\t\t\t<span class=\"cov8\">*</span>\n\t\t\t\t<span class=\"cov9\">*</span>\n\t\t\t\t<span class=\"cov10\">high coverage</span>\n\t\t\t{{end}}\n\t\t\t</div>\n\t\t</div>\n\t\t<div id=\"content\">\n\t\t{{range $i, $f := .Files}}\n\t\t<pre class=\"file\" id=\"file{{$i}}\" style=\"display: none\">{{$f.Body}}</pre>\n\t\t{{end}}\n\t\t</div>\n\t</body>\n\t<script>\n\t(function() {\n\t\tvar files = document.getElementById('files');\n\t\tvar visible;\n\t\tfiles.addEventListener('change', onChange, false);\n\t\tfunction select(part) {\n\t\t\tif (visible)\n\t\t\t\tvisible.style.display = 'none';\n\t\t\tvisible = document.getElementById(part);\n\t\t\tif (!visible)\n\t\t\t\treturn;\n\t\t\tfiles.value = part;\n\t\t\tvisible.style.display = 'block';\n\t\t\tlocation.hash = part;\n\t\t}\n\t\tfunction onChange() {\n\t\t\tselect(files.value);\n\t\t\twindow.scrollTo(0, 0);\n\t\t}\n\t\tif (location.hash != \"\") {\n\t\t\tselect(location.hash.substr(1));\n\t\t}\n\t\tif (!visible) {\n\t\t\tselect(\"file0\");\n\t\t}\n\t})();\n\t</script>\n</html>\n"
