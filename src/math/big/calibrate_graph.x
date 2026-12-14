// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// This program converts CSV calibration data printed by
//
//	go test -run=Calibrate/Name -calibrate >file.csv
//
// into an SVG file. Invoke as:
//
//	go run calibrate_graph.go file.csv >file.svg
//
// See calibrate.md for more details.

// Translated from go1.27.5 src/math/big/calibrate_graph.go
module main

import bytes
import encoding.csv
import flag
import fmt
import log
import math
import os
import strconv
import unsafe as _

function usage() {
    fmt::fprintf(os::stderr, "usage: go run calibrate_graph.go file.csv >file.svg\n")
    os::exit(2)
}

// A Point is an X, Y coordinate in the data being plotted.
export struct Point {
    export x: float,
    export y: float,
}

// A Graph is a graph to draw as SVG.
export struct Graph {
    export title: string,
    export geomean: [Point],
    export lines: [[Point]],
    export x_axis: string,
    export y_axis: string,
    export min: Point,
    export max: Point,
}

//go:linkname y_max math/big.yMax
let y_max = flag::float64_val("ymax", 1.2, "maximum y axis value")

//go:linkname alpha_norm math/big.alphaNorm
let alpha_norm = flag::float64_val("alphanorm", 0.1, "alpha for a single norm line")

function main() {
    flag::usage = usage
    flag::parse()
    if flag::n_arg() != 1 {
        usage()
    }
    let (mutable fdata, mutable err) = os::read_file(flag::arg(0))
    if err != nil {
        log::fatal(err)
    }
    {
        let (_, after, ok) = bytes::cut(fdata, ".csv --\n" as [byte])
        if ok {
            fdata = after
        }
    }
    {
        let (before, _, ok) = bytes::cut(fdata, "-- eof --\n" as [byte])
        if ok {
            fdata = before
        }
    }
    let mutable rd = csv::new_reader(bytes::new_reader(fdata))
    rd.fields_per_record = -1
    let mutable records: [[string]] = nil
    (records, err) = rd.read_all()
    if err != nil {
        log::fatal(err)
    }
    let mutable g = &Graph { y_axis: "Relative Slowdown", min: Point { x: 0, y: 1 }, max: Point { x: 1, y: 1.2 } }
    let mutable meta = ({string: string})::new()
    let mutable table = 0
    let mutable thresholds: [float] = nil
    let mutable max_norm = 0.0
    for rec in records {
        if rec.length() == 0 {
            continue
        }
        if rec.length() == 2 {
            meta[rec[0]] = rec[1]
            continue
        }
        if rec[0] == "size \\ threshold" {
            table += 1
            if table == 2 {
                thresholds = parse_floats(rec)
                g.min.x = thresholds[0]
                g.max.x = thresholds[thresholds.length() - 1]
            }
            continue
        }
        if rec[0] == "geomean" {
            table = 3
            let geomeans = parse_floats(rec)
            g.geomean = floats_to_line(thresholds, geomeans)
            continue
        }
        if table == 2 {
            {
                let (_, err) = strconv::atoi(rec[0])
                if err != nil {
                    log::fatalf("invalid table line: %q", rec)
                }
            }
            let norms = parse_floats(rec)
            if norms.length() > thresholds.length() {
                log::fatalf("too many timings (%d > %d): %q", norms.length(), thresholds.length(), rec)
            }
            g.lines = g.lines.appending(floats_to_line(thresholds, norms))
            for y in norms {
                max_norm = max(max_norm, y)
            }
            continue
        }
    }
    g.max.y = min(*y_max, math::ceil(max_norm * 100) / 100)
    g.x_axis = meta["calibrate"] + "Threshold"
    g.title = meta["goos"] + "/" + meta["goarch"] + " " + meta["cpu"]
    os::stdout.write(g.svg())
}

//go:linkname parse_floats math/big.parseFloats
// parse_floats parses rec[1:] as floating point values.
// If a field is the empty string, it is represented as +Inf.
function parse_floats(rec: [string]) -> [float] {
    let mutable floats = ([float])::with_capacity(rec.length() - 1)
    for v in rec[1..] {
        if v == "" {
            floats = floats.appending(math::inf(+1))
            continue
        }
        let (f, err) = strconv::parse_float(v, 64)
        if err != nil {
            log::fatalf("invalid record: %q (%v)", rec, err)
        }
        floats = floats.appending(f)
    }
    return floats
}

//go:linkname floats_to_line math/big.floatsToLine
// floats_to_line converts a sequence of floats into a line, ignoring missing (infinite) values.
function floats_to_line(x: [float], y: [float]) -> [Point] {
    let mutable line: [Point] = nil
    for (i, yi) in y {
        if not math::is_inf(yi, 0) {
            line = line.appending(Point { x: x[i], y: yi })
        }
    }
    return line
}

const SVG_HEADER = "<svg width=\"%d\" height=\"%d\" version=\"1.1\" xmlns=\"http://www.w3.org/2000/svg\">\n  <defs>\n    <style type=\"text/css\"><![CDATA[\n      text { stroke-width: 0; white-space: pre; }\n      text.hjc { text-anchor: middle; }\n      text.hjl { text-anchor: start; }\n      text.hjr { text-anchor: end; }\n      .def { stroke-linecap: round; stroke-linejoin: round; fill: none; stroke: #000000; stroke-width: 1px; }\n      .tick { stroke: #000000; fill: #000000; font: %dpx Times; }\n      .title { stroke: #000000; fill: #000000; font: %dpx Times; font-weight: bold; }\n      .axis { stroke-width: 2px; }\n      .norm { stroke: rgba(0,0,0,%f); }\n      .geomean { stroke: #6666ff; stroke-width: 2px; }\n    ]]></style>\n  </defs>\n  <g class=\"def\">\n"

export const DX = 600

export const DY = 150

export const ML = 80

export const MT = 30

export const MR = 10

export const MB = 50

export const PS = 14

export const W = ML + DX + MR

export const H = MT + DY + MB

export const TICK = 5

// An SVGPoint is a point in the SVG image, in pixel units,
// with Y increasing down the page.
export struct SVGPoint {
    export x: integer,
    export y: integer,
}

export function (p: SVGPoint).string() -> string {
    return fmt::sprintf("%d,%d", p.x, p.y)
}

// Graph.pt converts an x, y data value (such as from a Point) to an SVGPoint.
function (g: &Graph).pt(x: float, y: float) -> SVGPoint {
    return SVGPoint { x: ML + (((x - g.min.x) / (g.max.x - g.min.x) * DX) as integer), y: H - MB - (((y - g.min.y) / (g.max.y - g.min.y) * DY) as integer) }
}

// Graph.svg returns the SVG text for the graph.
export function (mutable g: &Graph).svg() -> [byte] {
    let mutable svg = bytes::Buffer {}
    fmt::fprintf(&svg, SVG_HEADER, W, H, PS, PS, *alpha_norm)
    fmt::fprintf(&svg, "<clipPath id=\"cp\"><path d=\"M %v L %v L %v L %v Z\" /></clipPath>\n", g.pt(g.min.x, g.min.y), g.pt(g.max.x, g.min.y), g.pt(g.max.x, g.max.y), g.pt(g.min.x, g.max.y))
    fmt::fprintf(&svg, "<g clip-path=\"url(#cp)\">\n")
    for line in g.lines {
        if line.length() == 0 {
            continue
        }
        fmt::fprintf(&svg, "<path class=\"norm\" d=\"M %v", g.pt(line[0].x, line[0].y))
        for v in line[1..] {
            fmt::fprintf(&svg, " L %v", g.pt(v.x, v.y))
        }
        fmt::fprintf(&svg, "\"/>\n")
    }
    if g.geomean.length() > 0 {
        let line = g.geomean
        fmt::fprintf(&svg, "<path class=\"geomean\" d=\"M %v", g.pt(line[0].x, line[0].y))
        for v in line[1..] {
            fmt::fprintf(&svg, " L %v", g.pt(v.x, v.y))
        }
        fmt::fprintf(&svg, "\"/>\n")
    }
    fmt::fprintf(&svg, "</g>\n")
    fmt::fprintf(&svg, "<path class=\"axis\" d=\"")
    fmt::fprintf(&svg, " M %v L %v", g.pt(g.min.x, g.min.y), g.pt(g.max.x, g.min.y))
    fmt::fprintf(&svg, " M %v L %v", g.pt(g.min.x, g.min.y), g.pt(g.min.x, g.max.y))
    let mutable xscale = 10.0
    if g.max.x - g.min.x < 100 {
        xscale = 1.0
    }
    {
        let mutable x = math::ceil(g.min.x / xscale) as integer
        while (x as float) * xscale <= g.max.x {
            if x % 5 != 0 {
                fmt::fprintf(&svg, " M %v l 0,%d", g.pt((x as float) * xscale, g.min.y), TICK)
            } else {
                fmt::fprintf(&svg, " M %v l 0,%d", g.pt((x as float) * xscale, g.min.y), 2 * TICK)
            }
            x += 1
        }
    }
    let mutable yscale = 100.0
    if g.max.y - g.min.y > 0.5 {
        yscale = 10
    }
    {
        let mutable y = math::ceil(g.min.y * yscale) as integer
        while y as float <= g.max.y * yscale {
            if y % 5 != 0 {
                fmt::fprintf(&svg, " M %v l -%d,0", g.pt(g.min.x, (y as float) / yscale), TICK)
            } else {
                fmt::fprintf(&svg, " M %v l -%d,0", g.pt(g.min.x, (y as float) / yscale), 2 * TICK)
            }
            y += 1
        }
    }
    fmt::fprintf(&svg, "\"/>\n")
    {
        let mutable x = math::ceil(g.min.x / xscale) as integer
        while (x as float) * xscale <= g.max.x {
            if x % 5 == 0 {
                let p = g.pt((x as float) * xscale, g.min.y)
                fmt::fprintf(&svg, "<text x=\"%d\" y=\"%d\" class=\"tick hjc\">%d</text>\n", p.x, p.y + 2 * TICK + PS, x * (xscale as integer))
            }
            x += 1
        }
    }
    {
        let mutable y = math::ceil(g.min.y * yscale) as integer
        while y as float <= g.max.y * yscale {
            if y % 5 == 0 {
                let p = g.pt(g.min.x, (y as float) / yscale)
                fmt::fprintf(&svg, "<text x=\"%d\" y=\"%d\" class=\"tick hjr\">%.2f</text>\n", p.x - 2 * TICK - TICK, p.y + PS / 3, (y as float) / yscale)
            }
            y += 1
        }
    }
    fmt::fprintf(&svg, "<text x=\"%d\" y=\"%d\" class=\"title hjc\">%s</text>\n", ML + DX / 2, MT - PS / 3, g.title)
    fmt::fprintf(&svg, "<text x=\"%d\" y=\"%d\" class=\"title hjc\">%s</text>\n", ML + DX / 2, MT + DY + 2 * TICK + 2 * PS + PS / 2, g.x_axis)
    fmt::fprintf(&svg, "<g transform=\"translate(%d,%d) rotate(-90)\"><text x=\"0\" y=\"0\" class=\"title hjc\">%s</text></g>\n", ML - TICK - TICK - 3 * PS, MT + DY / 2, g.y_axis)
    fmt::fprintf(&svg, "</g></svg>\n")
    return svg.bytes()
}
