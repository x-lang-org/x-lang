// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/html.go
module ssa

import bytes
import cmd.internal.src
import cmp
import fmt
import html
import io
import os
import os.exec
import path.filepath
import strconv
import strings
import unsafe as _

export struct HTMLWriter {
    w: io::WriteCloser,
    export func: &Func,
    path: string,
    dot: &DotWriter,
    prev_hash: [byte],
    pending_phases: [string],
    pending_titles: [string],
}

//go:linkname new_html_writer cmd/compile/internal/ssa.NewHTMLWriter
export function new_html_writer(mutable path: string, mutable f: &Func, cfg_mask: string) -> &HTMLWriter {
    path = strings::replace_all(path, "/", filepath::SEPARATOR as string)
    let (out, err) = os::open_file(path, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, 0o644)
    if err != nil {
        f.fatalf("%v", err)
    }
    let mutable report_path = path
    if not filepath::is_abs(report_path) {
        let (pwd, err) = os::getwd()
        if err != nil {
            f.fatalf("%v", err)
        }
        report_path = filepath::join(pwd, path)
    }
    let mutable html = HTMLWriter { w: out, func: f, path: report_path, dot: new_dot_writer(cfg_mask) }
    html.start()
    return &html
}

// HTMLWriter.fatalf reports an error and exits.
export function (mutable w: &HTMLWriter).fatalf(msg: string, args: [any]...) {
    let fe = w.func.frontend()
    fe.fatalf(src::no_x_pos, msg, args...)
}

// HTMLWriter.logf calls the (w *HTMLWriter).Func's Logf method passing along a msg and args.
export function (mutable w: &HTMLWriter).logf(msg: string, args: [any]...) {
    w.func.logf(msg, args...)
}

function (mutable w: &HTMLWriter).start() {
    if w == nil {
        return
    }
    w.write_string("<html>")
    w.write_string("<head>\n<meta http-equiv=\"Content-Type\" content=\"text/html;charset=UTF-8\">\n<style>\n\nbody {\n    font-size: 14px;\n    font-family: Arial, sans-serif;\n}\n\nh1 {\n    font-size: 18px;\n    display: inline-block;\n    margin: 0 1em .5em 0;\n}\n\n#helplink {\n    display: inline-block;\n}\n\n#help {\n    display: none;\n}\n\n.stats {\n    font-size: 60%;\n}\n\ntable {\n    border: 1px solid black;\n    table-layout: fixed;\n    width: 300px;\n}\n\nth, td {\n    border: 1px solid black;\n    overflow: hidden;\n    width: 400px;\n    vertical-align: top;\n    padding: 5px;\n}\n\ntd > h2 {\n    cursor: pointer;\n    font-size: 120%;\n    margin: 5px 0px 5px 0px;\n}\n\ntd.collapsed {\n    font-size: 12px;\n    width: 12px;\n    border: 1px solid white;\n    padding: 2px;\n    cursor: pointer;\n    background: #fafafa;\n}\n\ntd.collapsed div {\n    text-align: right;\n    transform: rotate(180deg);\n    writing-mode: vertical-lr;\n    white-space: pre;\n}\n\ncode, pre, .lines, .ast {\n    font-family: Menlo, monospace;\n    font-size: 12px;\n}\n\npre {\n    -moz-tab-size: 4;\n    -o-tab-size:   4;\n    tab-size:      4;\n}\n\n.allow-x-scroll {\n    overflow-x: scroll;\n}\n\n.lines {\n    float: left;\n    overflow: hidden;\n    text-align: right;\n    margin-top: 7px;\n}\n\n.lines div {\n    padding-right: 10px;\n    color: gray;\n}\n\ndiv.line-number {\n    font-size: 12px;\n}\n\n.ast {\n    white-space: nowrap;\n}\n\ntd.ssa-prog {\n    width: 600px;\n    word-wrap: break-word;\n}\n\nli {\n    list-style-type: none;\n}\n\nli.ssa-long-value {\n    text-indent: -2em;  /* indent wrapped lines */\n}\n\nli.ssa-value-list {\n    display: inline;\n}\n\nli.ssa-start-block {\n    padding: 0;\n    margin: 0;\n}\n\nli.ssa-end-block {\n    padding: 0;\n    margin: 0;\n}\n\nul.ssa-print-func {\n    padding-left: 0;\n}\n\nli.ssa-start-block button {\n    padding: 0 1em;\n    margin: 0;\n    border: none;\n    display: inline;\n    font-size: 14px;\n    float: right;\n}\n\nbutton:hover {\n    background-color: #eee;\n    cursor: pointer;\n}\n\ndl.ssa-gen {\n    padding-left: 0;\n}\n\ndt.ssa-prog-src {\n    padding: 0;\n    margin: 0;\n    float: left;\n    width: 4em;\n}\n\ndd.ssa-prog {\n    padding: 0;\n    margin-right: 0;\n    margin-left: 4em;\n}\n\n.dead-value {\n    color: gray;\n}\n\n.dead-block {\n    opacity: 0.5;\n}\n\n.depcycle {\n    font-style: italic;\n}\n\n.line-number {\n    font-size: 11px;\n}\n\n.no-line-number {\n    font-size: 11px;\n    color: gray;\n}\n\n.zoom {\n\tposition: absolute;\n\tfloat: left;\n\twhite-space: nowrap;\n\tbackground-color: #eee;\n}\n\n.zoom a:link, .zoom a:visited  {\n    text-decoration: none;\n    color: blue;\n    font-size: 16px;\n    padding: 4px 2px;\n}\n\nsvg {\n    cursor: default;\n    outline: 1px solid #eee;\n    width: 100%;\n}\n\nbody.darkmode {\n    background-color: rgb(21, 21, 21);\n    color: rgb(230, 255, 255);\n    opacity: 100%;\n}\n\ntd.darkmode {\n    background-color: rgb(21, 21, 21);\n    border: 1px solid gray;\n}\n\nbody.darkmode table, th {\n    border: 1px solid gray;\n}\n\nbody.darkmode text {\n    fill: white;\n}\n\nbody.darkmode svg polygon:first-child {\n    fill: rgb(21, 21, 21);\n}\n\n.highlight-aquamarine     { background-color: aquamarine; color: black; }\n.highlight-coral          { background-color: coral; color: black; }\n.highlight-lightpink      { background-color: lightpink; color: black; }\n.highlight-lightsteelblue { background-color: lightsteelblue; color: black; }\n.highlight-palegreen      { background-color: palegreen; color: black; }\n.highlight-skyblue        { background-color: skyblue; color: black; }\n.highlight-lightgray      { background-color: lightgray; color: black; }\n.highlight-yellow         { background-color: yellow; color: black; }\n.highlight-lime           { background-color: lime; color: black; }\n.highlight-khaki          { background-color: khaki; color: black; }\n.highlight-aqua           { background-color: aqua; color: black; }\n.highlight-salmon         { background-color: salmon; color: black; }\n\n/* Ensure all dead values/blocks continue to have gray font color in dark mode with highlights */\n.dead-value span.highlight-aquamarine,\n.dead-block.highlight-aquamarine,\n.dead-value span.highlight-coral,\n.dead-block.highlight-coral,\n.dead-value span.highlight-lightpink,\n.dead-block.highlight-lightpink,\n.dead-value span.highlight-lightsteelblue,\n.dead-block.highlight-lightsteelblue,\n.dead-value span.highlight-palegreen,\n.dead-block.highlight-palegreen,\n.dead-value span.highlight-skyblue,\n.dead-block.highlight-skyblue,\n.dead-value span.highlight-lightgray,\n.dead-block.highlight-lightgray,\n.dead-value span.highlight-yellow,\n.dead-block.highlight-yellow,\n.dead-value span.highlight-lime,\n.dead-block.highlight-lime,\n.dead-value span.highlight-khaki,\n.dead-block.highlight-khaki,\n.dead-value span.highlight-aqua,\n.dead-block.highlight-aqua,\n.dead-value span.highlight-salmon,\n.dead-block.highlight-salmon {\n    color: gray;\n}\n\n.outline-blue           { outline: #2893ff solid 2px; }\n.outline-red            { outline: red solid 2px; }\n.outline-blueviolet     { outline: blueviolet solid 2px; }\n.outline-darkolivegreen { outline: darkolivegreen solid 2px; }\n.outline-fuchsia        { outline: fuchsia solid 2px; }\n.outline-sienna         { outline: sienna solid 2px; }\n.outline-gold           { outline: gold solid 2px; }\n.outline-orangered      { outline: orangered solid 2px; }\n.outline-teal           { outline: teal solid 2px; }\n.outline-maroon         { outline: maroon solid 2px; }\n.outline-black          { outline: black solid 2px; }\n\nellipse.outline-blue           { stroke-width: 2px; stroke: #2893ff; }\nellipse.outline-red            { stroke-width: 2px; stroke: red; }\nellipse.outline-blueviolet     { stroke-width: 2px; stroke: blueviolet; }\nellipse.outline-darkolivegreen { stroke-width: 2px; stroke: darkolivegreen; }\nellipse.outline-fuchsia        { stroke-width: 2px; stroke: fuchsia; }\nellipse.outline-sienna         { stroke-width: 2px; stroke: sienna; }\nellipse.outline-gold           { stroke-width: 2px; stroke: gold; }\nellipse.outline-orangered      { stroke-width: 2px; stroke: orangered; }\nellipse.outline-teal           { stroke-width: 2px; stroke: teal; }\nellipse.outline-maroon         { stroke-width: 2px; stroke: maroon; }\nellipse.outline-black          { stroke-width: 2px; stroke: black; }\n\n/* Capture alternative for outline-black and ellipse.outline-black when in dark mode */\nbody.darkmode .outline-black        { outline: gray solid 2px; }\nbody.darkmode ellipse.outline-black { outline: gray solid 2px; }\n\n</style>\n\n<script type=\"text/javascript\">\n\n// Contains phase names which are expanded by default. Other columns are collapsed.\nlet expandedDefault = [\n    \"start\",\n    \"deadcode\",\n    \"opt\",\n    \"lower\",\n    \"late-deadcode\",\n    \"regalloc\",\n    \"genssa\",\n];\nif (history.state === null) {\n    history.pushState({expandedDefault}, \"\", location.href);\n}\n\n// ordered list of all available highlight colors\nvar highlights = [\n    \"highlight-aquamarine\",\n    \"highlight-coral\",\n    \"highlight-lightpink\",\n    \"highlight-lightsteelblue\",\n    \"highlight-palegreen\",\n    \"highlight-skyblue\",\n    \"highlight-lightgray\",\n    \"highlight-yellow\",\n    \"highlight-lime\",\n    \"highlight-khaki\",\n    \"highlight-aqua\",\n    \"highlight-salmon\"\n];\n\n// state: which value is highlighted this color?\nvar highlighted = {};\nfor (var i = 0; i < highlights.length; i++) {\n    highlighted[highlights[i]] = \"\";\n}\n\n// ordered list of all available outline colors\nvar outlines = [\n    \"outline-blue\",\n    \"outline-red\",\n    \"outline-blueviolet\",\n    \"outline-darkolivegreen\",\n    \"outline-fuchsia\",\n    \"outline-sienna\",\n    \"outline-gold\",\n    \"outline-orangered\",\n    \"outline-teal\",\n    \"outline-maroon\",\n    \"outline-black\"\n];\n\n// state: which value is outlined this color?\nvar outlined = {};\nfor (var i = 0; i < outlines.length; i++) {\n    outlined[outlines[i]] = \"\";\n}\n\nwindow.onload = function() {\n    if (history.state !== null) {\n        expandedDefault = history.state.expandedDefault;\n    }\n    if (window.matchMedia && window.matchMedia(\"(prefers-color-scheme: dark)\").matches) {\n        toggleDarkMode();\n        document.getElementById(\"dark-mode-button\").checked = true;\n    }\n\n    var ssaElemClicked = function(elem, event, selections, selected) {\n        event.stopPropagation();\n\n        // find all values with the same name\n        var c = elem.classList.item(0);\n        var x = document.getElementsByClassName(c);\n\n        // if selected, remove selections from all of them\n        // otherwise, attempt to add\n\n        var remove = \"\";\n        for (var i = 0; i < selections.length; i++) {\n            var color = selections[i];\n            if (selected[color] == c) {\n                remove = color;\n                break;\n            }\n        }\n\n        if (remove != \"\") {\n            for (var i = 0; i < x.length; i++) {\n                x[i].classList.remove(remove);\n            }\n            selected[remove] = \"\";\n            return;\n        }\n\n        // we're adding a selection\n        // find first available color\n        var avail = \"\";\n        for (var i = 0; i < selections.length; i++) {\n            var color = selections[i];\n            if (selected[color] == \"\") {\n                avail = color;\n                break;\n            }\n        }\n        if (avail == \"\") {\n            alert(\"out of selection colors; go add more\");\n            return;\n        }\n\n        // set that as the selection\n        for (var i = 0; i < x.length; i++) {\n            x[i].classList.add(avail);\n        }\n        selected[avail] = c;\n    };\n\n    var ssaValueClicked = function(event) {\n        ssaElemClicked(this, event, highlights, highlighted);\n    };\n\n    var ssaBlockClicked = function(event) {\n        ssaElemClicked(this, event, outlines, outlined);\n    };\n\n    var ssavalues = document.getElementsByClassName(\"ssa-value\");\n    for (var i = 0; i < ssavalues.length; i++) {\n        ssavalues[i].addEventListener('click', ssaValueClicked);\n    }\n\n    var ssalongvalues = document.getElementsByClassName(\"ssa-long-value\");\n    for (var i = 0; i < ssalongvalues.length; i++) {\n        // don't attach listeners to li nodes, just the spans they contain\n        if (ssalongvalues[i].nodeName == \"SPAN\") {\n            ssalongvalues[i].addEventListener('click', ssaValueClicked);\n        }\n    }\n\n    var ssablocks = document.getElementsByClassName(\"ssa-block\");\n    for (var i = 0; i < ssablocks.length; i++) {\n        ssablocks[i].addEventListener('click', ssaBlockClicked);\n    }\n\n    var lines = document.getElementsByClassName(\"line-number\");\n    for (var i = 0; i < lines.length; i++) {\n        lines[i].addEventListener('click', ssaValueClicked);\n    }\n\n\n    function toggler(phase) {\n        return function() {\n            toggle_cell(phase+'-col');\n            toggle_cell(phase+'-exp');\n            const i = expandedDefault.indexOf(phase);\n            if (i !== -1) {\n                expandedDefault.splice(i, 1);\n            } else {\n                expandedDefault.push(phase);\n            }\n            history.pushState({expandedDefault}, \"\", location.href);\n        };\n    }\n\n    function toggle_cell(id) {\n        var e = document.getElementById(id);\n        if (e.style.display == 'table-cell') {\n            e.style.display = 'none';\n        } else {\n            e.style.display = 'table-cell';\n        }\n    }\n\n    // Go through all columns and collapse needed phases.\n    const td = document.getElementsByTagName(\"td\");\n    for (let i = 0; i < td.length; i++) {\n        const id = td[i].id;\n        const phase = id.substr(0, id.length-4);\n        let show = expandedDefault.indexOf(phase) !== -1\n\n        // If show == false, check to see if this is a combined column (multiple phases).\n        // If combined, check each of the phases to see if they are in our expandedDefaults.\n        // If any are found, that entire combined column gets shown.\n        if (!show) {\n            const combined = phase.split('--+--');\n            const len = combined.length;\n            if (len > 1) {\n                for (let i = 0; i < len; i++) {\n                    const num = expandedDefault.indexOf(combined[i]);\n                    if (num !== -1) {\n                        expandedDefault.splice(num, 1);\n                        if (expandedDefault.indexOf(phase) === -1) {\n                            expandedDefault.push(phase);\n                            show = true;\n                        }\n                    }\n                }\n            }\n        }\n        if (id.endsWith(\"-exp\")) {\n            const h2Els = td[i].getElementsByTagName(\"h2\");\n            const len = h2Els.length;\n            if (len > 0) {\n                for (let i = 0; i < len; i++) {\n                    h2Els[i].addEventListener('click', toggler(phase));\n                }\n            }\n        } else {\n            td[i].addEventListener('click', toggler(phase));\n        }\n        if (id.endsWith(\"-col\") && show || id.endsWith(\"-exp\") && !show) {\n            td[i].style.display = 'none';\n            continue;\n        }\n        td[i].style.display = 'table-cell';\n    }\n\n    // find all svg block nodes, add their block classes\n    var nodes = document.querySelectorAll('*[id^=\"graph_node_\"]');\n    for (var i = 0; i < nodes.length; i++) {\n    \tvar node = nodes[i];\n    \tvar name = node.id.toString();\n    \tvar block = name.substring(name.lastIndexOf(\"_\")+1);\n    \tnode.classList.remove(\"node\");\n    \tnode.classList.add(block);\n        node.addEventListener('click', ssaBlockClicked);\n        var ellipse = node.getElementsByTagName('ellipse')[0];\n        ellipse.classList.add(block);\n        ellipse.addEventListener('click', ssaBlockClicked);\n    }\n\n    // make big graphs smaller\n    var targetScale = 0.5;\n    var nodes = document.querySelectorAll('*[id^=\"svg_graph_\"]');\n    // TODO: Implement smarter auto-zoom using the viewBox attribute\n    // and in case of big graphs set the width and height of the svg graph to\n    // maximum allowed.\n    for (var i = 0; i < nodes.length; i++) {\n    \tvar node = nodes[i];\n    \tvar name = node.id.toString();\n    \tvar phase = name.substring(name.lastIndexOf(\"_\")+1);\n    \tvar gNode = document.getElementById(\"g_graph_\"+phase);\n    \tvar scale = gNode.transform.baseVal.getItem(0).matrix.a;\n    \tif (scale > targetScale) {\n    \t\tnode.width.baseVal.value *= targetScale / scale;\n    \t\tnode.height.baseVal.value *= targetScale / scale;\n    \t}\n    }\n};\n\nfunction toggle_visibility(id) {\n    var e = document.getElementById(id);\n    if (e.style.display == 'block') {\n        e.style.display = 'none';\n    } else {\n        e.style.display = 'block';\n    }\n}\n\nfunction hideBlock(el) {\n    var es = el.parentNode.parentNode.getElementsByClassName(\"ssa-value-list\");\n    if (es.length===0)\n        return;\n    var e = es[0];\n    if (e.style.display === 'block' || e.style.display === '') {\n        e.style.display = 'none';\n        el.innerHTML = '+';\n    } else {\n        e.style.display = 'block';\n        el.innerHTML = '-';\n    }\n}\n\n// TODO: scale the graph with the viewBox attribute.\nfunction graphReduce(id) {\n    var node = document.getElementById(id);\n    if (node) {\n    \t\tnode.width.baseVal.value *= 0.9;\n    \t\tnode.height.baseVal.value *= 0.9;\n    }\n    return false;\n}\n\nfunction graphEnlarge(id) {\n    var node = document.getElementById(id);\n    if (node) {\n    \t\tnode.width.baseVal.value *= 1.1;\n    \t\tnode.height.baseVal.value *= 1.1;\n    }\n    return false;\n}\n\nfunction makeDraggable(event) {\n    var svg = event.target;\n    if (window.PointerEvent) {\n        svg.addEventListener('pointerdown', startDrag);\n        svg.addEventListener('pointermove', drag);\n        svg.addEventListener('pointerup', endDrag);\n        svg.addEventListener('pointerleave', endDrag);\n    } else {\n        svg.addEventListener('mousedown', startDrag);\n        svg.addEventListener('mousemove', drag);\n        svg.addEventListener('mouseup', endDrag);\n        svg.addEventListener('mouseleave', endDrag);\n    }\n\n    var point = svg.createSVGPoint();\n    var isPointerDown = false;\n    var pointerOrigin;\n    var viewBox = svg.viewBox.baseVal;\n\n    function getPointFromEvent (event) {\n        point.x = event.clientX;\n        point.y = event.clientY;\n\n        // We get the current transformation matrix of the SVG and we inverse it\n        var invertedSVGMatrix = svg.getScreenCTM().inverse();\n        return point.matrixTransform(invertedSVGMatrix);\n    }\n\n    function startDrag(event) {\n        isPointerDown = true;\n        pointerOrigin = getPointFromEvent(event);\n    }\n\n    function drag(event) {\n        if (!isPointerDown) {\n            return;\n        }\n        event.preventDefault();\n\n        var pointerPosition = getPointFromEvent(event);\n        viewBox.x -= (pointerPosition.x - pointerOrigin.x);\n        viewBox.y -= (pointerPosition.y - pointerOrigin.y);\n    }\n\n    function endDrag(event) {\n        isPointerDown = false;\n    }\n}\n\nfunction toggleDarkMode() {\n    document.body.classList.toggle('darkmode');\n\n    // Collect all of the \"collapsed\" elements and apply dark mode on each collapsed column\n    const collapsedEls = document.getElementsByClassName('collapsed');\n    const len = collapsedEls.length;\n\n    for (let i = 0; i < len; i++) {\n        collapsedEls[i].classList.toggle('darkmode');\n    }\n\n    // Collect and spread the appropriate elements from all of the svgs on the page into one array\n    const svgParts = [\n        ...document.querySelectorAll('path'),\n        ...document.querySelectorAll('ellipse'),\n        ...document.querySelectorAll('polygon'),\n    ];\n\n    // Iterate over the svgParts specifically looking for white and black fill/stroke to be toggled.\n    // The verbose conditional is intentional here so that we do not mutate any svg path, ellipse, or polygon that is of any color other than white or black.\n    svgParts.forEach(el => {\n        if (el.attributes.stroke.value === 'white') {\n            el.attributes.stroke.value = 'black';\n        } else if (el.attributes.stroke.value === 'black') {\n            el.attributes.stroke.value = 'white';\n        }\n        if (el.attributes.fill.value === 'white') {\n            el.attributes.fill.value = 'black';\n        } else if (el.attributes.fill.value === 'black') {\n            el.attributes.fill.value = 'white';\n        }\n    });\n}\n\n</script>\n\n</head>")
    w.write_string("<body>")
    w.write_string("<h1>")
    w.write_string(html::escape_string(w.func.name_abi()))
    w.write_string("</h1>")
    w.write_string("\n<a href=\"#\" onclick=\"toggle_visibility('help');return false;\" id=\"helplink\">help</a>\n<div id=\"help\">\n\n<p>\nClick on a value or block to toggle highlighting of that value/block\nand its uses.  (Values and blocks are highlighted by ID, and IDs of\ndead items may be reused, so not all highlights necessarily correspond\nto the clicked item.)\n</p>\n\n<p>\nFaded out values and blocks are dead code that has not been eliminated.\n</p>\n\n<p>\nValues printed in italics have a dependency cycle.\n</p>\n\n<p>\n<b>CFG</b>: Dashed edge is for unlikely branches. Blue color is for backward edges.\nEdge with a dot means that this edge follows the order in which blocks were laidout.\n</p>\n\n</div>\n<label for=\"dark-mode-button\" style=\"margin-left: 15px; cursor: pointer;\">darkmode</label>\n<input type=\"checkbox\" onclick=\"toggleDarkMode();\" id=\"dark-mode-button\" style=\"cursor: pointer\" />\n")
    w.write_string("<table>")
    w.write_string("<tr>")
}

export function (mutable w: &HTMLWriter).close() {
    if w == nil {
        return
    }
    io::write_string(w.w, "</tr>")
    io::write_string(w.w, "</table>")
    io::write_string(w.w, "</body>")
    io::write_string(w.w, "</html>")
    w.w.close()
    fmt::printf("dumped SSA for %s to %v\n", w.func.name_abi(), w.path)
}

// HTMLWriter.write_phase writes f in a column headed by title.
// phase is used for collapsing columns and should be unique across the table.
export function (mutable w: &HTMLWriter).write_phase(phase: string, title: string) {
    if w == nil {
        return
    }
    let hash = hash_func(w.func)
    w.pending_phases = w.pending_phases.appending(phase)
    w.pending_titles = w.pending_titles.appending(title)
    if not bytes::equal(hash, w.prev_hash) {
        w.flush_phases()
    }
    w.prev_hash = hash
}

// HTMLWriter.flush_phases collects any pending phases and titles, writes them to the html, and resets the pending slices.
function (mutable w: &HTMLWriter).flush_phases() {
    let phase_len = w.pending_phases.length()
    if phase_len == 0 {
        return
    }
    let phases = strings::join(w.pending_phases, "  +  ")
    w.write_multi_title_column(phases, w.pending_titles, fmt::sprintf("hash-%x", w.prev_hash), w.func.html(w.pending_phases[phase_len - 1], w.dot))
    w.pending_phases = w.pending_phases[..<0]
    w.pending_titles = w.pending_titles[..<0]
}

// FuncLines contains source code for a function to be displayed
// in sources column.
export struct FuncLines {
    export filename: string,
    export start_lineno: uint,
    export lines: [string],
}

//go:linkname by_topo_cmp cmd/compile/internal/ssa.ByTopoCmp
// by_topo_cmp sorts topologically: target function is on top,
// followed by inlined functions sorted by filename and line numbers.
export function by_topo_cmp(a: &FuncLines, b: &FuncLines) -> integer {
    {
        let r = strings::compare(a.filename, b.filename)
        if r != 0 {
            return r
        }
    }
    return cmp::compare(a.start_lineno, b.start_lineno)
}

// HTMLWriter.write_sources writes lines as source code in a column headed by title.
// phase is used for collapsing columns and should be unique across the table.
export function (mutable w: &HTMLWriter).write_sources(phase: string, all: [&FuncLines]) {
    if w == nil {
        return
    }
    let mutable buf = strings::Builder {}
    fmt::fprint(&buf, "<div class=\"lines\" style=\"width: 8%\">")
    let mutable filename = ""
    for fl in all {
        fmt::fprint(&buf, "<div>&nbsp;</div>")
        if filename != fl.filename {
            fmt::fprint(&buf, "<div>&nbsp;</div>")
            filename = fl.filename
        }
        for i in 0..<fl.lines.length() {
            let ln = (fl.start_lineno as integer) + i
            fmt::fprintf(&buf, "<div class=\"l%v line-number\">%v</div>", ln, ln)
        }
    }
    fmt::fprint(&buf, "</div><div style=\"width: 92%\"><pre>")
    filename = ""
    for fl in all {
        fmt::fprint(&buf, "<div>&nbsp;</div>")
        if filename != fl.filename {
            fmt::fprintf(&buf, "<div><strong>%v</strong></div>", fl.filename)
            filename = fl.filename
        }
        for (i, line) in fl.lines {
            let ln = (fl.start_lineno as integer) + i
            let mutable escaped: string = ""
            if strings::trim_space(line) == "" {
                escaped = "&nbsp;"
            } else {
                escaped = html::escape_string(line)
            }
            fmt::fprintf(&buf, "<div class=\"l%v line-number\">%v</div>", ln, escaped)
        }
    }
    fmt::fprint(&buf, "</pre></div>")
    w.write_column(phase, phase, "allow-x-scroll", buf.string())
}

export function (mutable w: &HTMLWriter).write_ast(phase: string, mutable buf: &bytes::Buffer) {
    if w == nil {
        return
    }
    let lines = strings::split(buf.string(), "\n")
    let mutable out = strings::Builder {}
    fmt::fprint(&out, "<div>")
    for l in lines {
        l = strings::trim_space(l)
        let mutable escaped: string = ""
        let mutable line_no: string = ""
        if l == "" {
            escaped = "&nbsp;"
        } else {
            if strings::has_prefix(l, "buildssa") {
                escaped = fmt::sprintf("<b>%v</b>", l)
            } else {
                let sl = strings::split(l, ":")
                if sl.length() >= 3 {
                    {
                        let (_, err) = strconv::atoi(sl[sl.length() - 2])
                        if err == nil {
                            line_no = sl[sl.length() - 2]
                        }
                    }
                }
                escaped = html::escape_string(l)
            }
        }
        if line_no != "" {
            fmt::fprintf(&out, "<div class=\"l%v line-number ast\">%v</div>", line_no, escaped)
        } else {
            fmt::fprintf(&out, "<div class=\"ast\">%v</div>", escaped)
        }
    }
    fmt::fprint(&out, "</div>")
    w.write_column(phase, phase, "allow-x-scroll", out.string())
}

// HTMLWriter.write_column writes raw HTML in a column headed by title.
// It is intended for pre- and post-compilation log output.
export function (mutable w: &HTMLWriter).write_column(phase: string, title: string, class_val: string, html: string) {
    w.write_multi_title_column(phase, [title], class_val, html)
}

export function (mutable w: &HTMLWriter).write_multi_title_column(phase: string, titles: [string], class_val: string, html: string) {
    if w == nil {
        return
    }
    let id = strings::replace_all(phase, " ", "-")
    w.printf("<td id=\"%v-col\" class=\"collapsed\"><div>%v</div></td>", id, phase)
    if class_val == "" {
        w.printf("<td id=\"%v-exp\">", id)
    } else {
        w.printf("<td id=\"%v-exp\" class=\"%v\">", id, class_val)
    }
    for title in titles {
        w.write_string("<h2>" + title + "</h2>")
    }
    w.write_string(html)
    w.write_string("</td>\n")
}

export function (mutable w: &HTMLWriter).printf(msg: string, v: [any]...) {
    {
        let (_, err) = fmt::fprintf(w.w, msg, v...)
        if err != nil {
            w.fatalf("%v", err)
        }
    }
}

export function (mutable w: &HTMLWriter).write_string(s: string) {
    {
        let (_, err) = io::write_string(w.w, s)
        if err != nil {
            w.fatalf("%v", err)
        }
    }
}

export function (mutable v: &Value).html() -> string {
    let s = v.string()
    return fmt::sprintf("<span class=\"%s ssa-value\">%s</span>", s, s)
}

export function (mutable v: &Value).long_html() -> string {
    let mutable s = fmt::sprintf("<span class=\"%s ssa-long-value\">", v.string())
    let mutable linenumber = "<span class=\"no-line-number\">(?)</span>"
    if v.pos.is_known() {
        linenumber = fmt::sprintf("<span class=\"l%v line-number\">(%s)</span>", v.pos.line_number(), v.pos.line_number_html())
    }
    s += fmt::sprintf("%s %s = %s", v.html(), linenumber, v.op.string())
    s += " &lt;" + html::escape_string(v.type.string()) + "&gt;"
    s += html::escape_string(v.aux_string())
    for a in v.args {
        s += fmt::sprintf(" %s", a.html())
    }
    let r = v.block.func.reg_alloc
    if v.id as integer < r.length() and r[v.id] != nil {
        s += " : " + html::escape_string(r[v.id].string())
    }
    {
        let mutable reg = v.block.func.temp_regs[v.id]
        if reg != nil {
            s += " tmp=" + reg.string()
        }
    }
    let mutable names: [string] = nil
    for (name, values) in v.block.func.named_values {
        for value in values {
            if value == v {
                names = names.appending(name.string())
                break
            }
        }
    }
    if names.length() != 0 {
        s += " (" + strings::join(names, ", ") + ")"
    }
    s += "</span>"
    return s
}

export function (mutable b: &Block).html() -> string {
    let s = html::escape_string(b.string())
    return fmt::sprintf("<span class=\"%s ssa-block\">%s</span>", s, s)
}

export function (mutable b: &Block).long_html() -> string {
    let mutable s = fmt::sprintf("<span class=\"%s ssa-block\">%s</span>", html::escape_string(b.string()), html::escape_string(b.kind.string()))
    if b.aux != nil {
        s += html::escape_string(fmt::sprintf(" {%v}", b.aux))
    }
    {
        let t = b.aux_int_string()
        if t != "" {
            s += html::escape_string(fmt::sprintf(" [%v]", t))
        }
    }
    for c in b.control_values() {
        s += fmt::sprintf(" %s", c.html())
    }
    if b.succs.length() > 0 {
        s += " &#8594;"
        for e in b.succs {
            let mutable c = e.b
            s += " " + c.html()
        }
    }
    when b.likely is {
        BRANCH_UNLIKELY => {
            s += " (unlikely)"
        }
        BRANCH_LIKELY => {
            s += " (likely)"
        }
    }
    if b.pos.is_known() {
        s += fmt::sprintf(" <span class=\"l%v line-number\">(%s)</span>", b.pos.line_number(), b.pos.line_number_html())
    }
    return s
}

export function (f: &Func).html(phase: string, mutable dot: &DotWriter) -> string {
    let mutable buf = &strings::Builder {}
    if dot != nil {
        dot.write_func_svg(buf, phase, f)
    }
    fmt::fprint(buf, "<code>")
    let p = HtmlFuncPrinter { w: buf }
    fprint_func(p, f)
    fmt::fprint(buf, "</code>")
    return buf.string()
}

function (mutable d: &DotWriter).write_func_svg(w: io::Writer, phase: string, mutable f: &Func) {
    if d.broken {
        return
    }
    {
        let (_, ok) = d.phases[phase]
        if not ok {
            return
        }
    }
    let mutable cmd = exec::command(d.path, "-Tsvg")
    let (pipe, mutable err) = cmd.stdin_pipe()
    if err != nil {
        d.broken = true
        fmt::println(err)
        return
    }
    let buf = &bytes::Buffer {}
    cmd.stdout = buf
    let mutable buf_err = &strings::Builder {}
    cmd.stderr = buf_err
    err = cmd.start()
    if err != nil {
        d.broken = true
        fmt::println(err)
        return
    }
    fmt::fprint(pipe, "digraph \"\" { margin=0; ranksep=.2; ")
    let id = strings::replace_all(phase, " ", "-")
    fmt::fprintf(pipe, "id=\"g_graph_%s\";", id)
    fmt::fprintf(pipe, "node [style=filled,fillcolor=white,fontsize=16,fontname=\"Menlo,Times,serif\",margin=\"0.01,0.03\"];")
    fmt::fprintf(pipe, "edge [fontsize=16,fontname=\"Menlo,Times,serif\"];")
    for (i, b) in f.blocks {
        if b.kind == BLOCK_INVALID {
            continue
        }
        let mutable layout = ""
        if f.laidout {
            layout = fmt::sprintf(" #%d", i)
        }
        fmt::fprintf(pipe, "%v [label=\"%v%s\\n%v\",id=\"graph_node_%v_%v\",tooltip=\"%v\"];", b, b, layout, b.kind.string(), id, b, b.long_string())
    }
    let mutable index_of = ([integer])::with_length(f.num_blocks())
    for (i, b) in f.blocks {
        index_of[b.id] = i
    }
    let mutable layout_drawn = ([boolean])::with_length(f.num_blocks())
    let ponums = ([int32])::with_length(f.num_blocks())
    _ = postorder_with_numbering(f, ponums)
    let is_back_edge = function(from: ID, to: ID) -> boolean {
        return ponums[from] <= ponums[to]
    }
    for b in f.blocks {
        for (i, s) in b.succs {
            let mutable style = "solid"
            let mutable color = "black"
            let mutable arrow = "vee"
            if b.unlikely_index() == i {
                style = "dashed"
            }
            if f.laidout and index_of[s.b.id] == index_of[b.id] + 1 {
                arrow = "dotvee"
                layout_drawn[s.b.id] = true
            } else if is_back_edge(b.id, s.b.id) {
                color = "#2893ff"
            }
            fmt::fprintf(pipe, "%v -> %v [label=\" %d \",style=\"%s\",color=\"%s\",arrowhead=\"%s\"];", b, s.b, i, style, color, arrow)
        }
    }
    if f.laidout {
        fmt::fprintln(pipe, "edge[constraint=false,color=gray,style=solid,arrowhead=dot];")
        let colors = ([string; 5]) { "#eea24f", "#f38385", "#f4d164", "#ca89fc", "gray" }
        let mutable ci = 0
        {
            let mutable i = 1
            while i < f.blocks.length() {
                if layout_drawn[f.blocks[i].id] {
                    i += 1
                    continue
                }
                fmt::fprintf(pipe, "%s -> %s [color=\"%s\"];", f.blocks[i - 1], f.blocks[i], colors[ci])
                ci = (ci + 1) % colors.length()
                i += 1
            }
        }
    }
    fmt::fprint(pipe, "}")
    pipe.close()
    err = cmd.wait()
    if err != nil {
        d.broken = true
        fmt::printf("dot: %v\n%v\n", err, buf_err.string())
        return
    }
    let svg_id = "svg_graph_" + id
    fmt::fprintf(w, "<div class=\"zoom\"><button onclick=\"return graphReduce('%s');\">-</button> <button onclick=\"return graphEnlarge('%s');\">+</button></div>", svg_id, svg_id)
    err = d.copy_until(w, buf, "<svg ")
    if err != nil {
        fmt::printf("injecting attributes: %v\n", err)
        return
    }
    fmt::fprintf(w, " id=\"%s\" onload=\"makeDraggable(evt)\" ", svg_id)
    io::copy(w, buf)
}

function (b: &Block).unlikely_index() -> integer {
    when b.likely is {
        BRANCH_LIKELY => {
            return 1
        }
        BRANCH_UNLIKELY => {
            return 0
        }
    }
    return -1
}

function (d: &DotWriter).copy_until(w: io::Writer, mutable buf: &bytes::Buffer, sep: string) -> Error {
    let i = bytes::index(buf.bytes(), sep as [byte])
    if i == -1 {
        return fmt::errorf("couldn't find dot sep %q", sep)
    }
    let (_, err) = io::copy_n(w, buf, (i + sep.length()) as int64)
    return err
}

struct HtmlFuncPrinter {
    w: io::Writer,
}

function (p: HtmlFuncPrinter).header(f: &Func) {
}

function (p: HtmlFuncPrinter).start_block(mutable b: &Block, reachable: boolean) {
    let mutable dead: string = ""
    if not reachable {
        dead = "dead-block"
    }
    fmt::fprintf(p.w, "<ul class=\"%s ssa-print-func %s\">", b, dead)
    fmt::fprintf(p.w, "<li class=\"ssa-start-block\">%s:", b.html())
    if b.preds.length() > 0 {
        io::write_string(p.w, " &#8592;")
        for e in b.preds {
            let mutable pred = e.b
            fmt::fprintf(p.w, " %s", pred.html())
        }
    }
    if b.values.length() > 0 {
        io::write_string(p.w, "<button onclick=\"hideBlock(this)\">-</button>")
    }
    io::write_string(p.w, "</li>")
    if b.values.length() > 0 {
        io::write_string(p.w, "<li class=\"ssa-value-list\">")
        io::write_string(p.w, "<ul>")
    }
}

function (p: HtmlFuncPrinter).end_block(mutable b: &Block, reachable: boolean) {
    if b.values.length() > 0 {
        io::write_string(p.w, "</ul>")
        io::write_string(p.w, "</li>")
    }
    io::write_string(p.w, "<li class=\"ssa-end-block\">")
    fmt::fprint(p.w, b.long_html())
    io::write_string(p.w, "</li>")
    io::write_string(p.w, "</ul>")
}

function (p: HtmlFuncPrinter).value(mutable v: &Value, live: boolean) {
    let mutable dead: string = ""
    if not live {
        dead = "dead-value"
    }
    fmt::fprintf(p.w, "<li class=\"ssa-long-value %s\">", dead)
    fmt::fprint(p.w, v.long_html())
    io::write_string(p.w, "</li>")
}

function (p: HtmlFuncPrinter).start_dep_cycle() {
    fmt::fprintln(p.w, "<span class=\"depcycle\">")
}

function (p: HtmlFuncPrinter).end_dep_cycle() {
    fmt::fprintln(p.w, "</span>")
}

function (p: HtmlFuncPrinter).named(n: LocalSlot, vals: [&Value]) {
    fmt::fprintf(p.w, "<li>name %s: ", n)
    for val in vals {
        fmt::fprintf(p.w, "%s ", val.html())
    }
    fmt::fprintf(p.w, "</li>")
}

struct DotWriter {
    path: string,
    broken: boolean,
    phases: {string: boolean},
}

//go:linkname new_dot_writer cmd/compile/internal/ssa.newDotWriter
// new_dot_writer returns non-nil value when mask is valid.
// dotWriter will generate SVGs only for the phases specified in the mask.
// mask can contain following patterns and combinations of them:
// *   - all of them;
// x-y - x through y, inclusive;
// x,y - x and y, but not the passes between.
function new_dot_writer(mutable mask: string) -> &DotWriter {
    if mask == "" {
        return nil
    }
    mask = strings::replace_all(mask, "_", " ")
    let mutable ph = ({string: boolean})::new()
    let ranges = strings::split(mask, ",")
    for r in ranges {
        let spl = strings::split(r, "-")
        if spl.length() > 2 {
            fmt::printf("range is not valid: %v\n", mask)
            return nil
        }
        let mutable first: integer = 0
        let mutable last: integer = 0
        if mask == "*" {
            first = 0
            last = passes.length() - 1
        } else {
            first = pass_idx_by_name(spl[0])
            last = pass_idx_by_name(spl[spl.length() - 1])
        }
        if first < 0 or last < 0 or first > last {
            fmt::printf("range is not valid: %v\n", r)
            return nil
        }
        {
            let mutable p = first
            while p <= last {
                ph[passes[p].name] = true
                p += 1
            }
        }
    }
    let (path, err) = exec::look_path("dot")
    if err != nil {
        fmt::println(err)
        return nil
    }
    return &DotWriter { path: path, phases: ph }
}

//go:linkname pass_idx_by_name cmd/compile/internal/ssa.passIdxByName
function pass_idx_by_name(name: string) -> integer {
    for (i, p) in passes {
        if p.name == name {
            return i
        }
    }
    return -1
}
