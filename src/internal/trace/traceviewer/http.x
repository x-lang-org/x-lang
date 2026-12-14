// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/traceviewer/http.go
module traceviewer

import embed
import fmt
import html.template
import net.http
import strings

export function main_handler(views: [View]) -> http::Handler {
    return function(w: http::ResponseWriter, _: &http::Request) {
        {
            let err = templ_main.execute(w, views)
            if err != nil {
                http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
        }
    } as http::HandlerFunc
}

export const COMMON_STYLE = "\n/* See https://github.com/golang/pkgsite/blob/master/static/shared/typography/typography.css */\nbody {\n  font-family:\t-apple-system, BlinkMacSystemFont, 'Segoe UI', Helvetica, Arial, sans-serif, 'Apple Color Emoji', 'Segoe UI Emoji';\n  font-size:\t1rem;\n  line-height:\tnormal;\n  max-width:\t9in;\n  margin:\t1em;\n}\nh1 { font-size: 1.5rem; }\nh2 { font-size: 1.375rem; }\nh1,h2 {\n  font-weight: 600;\n  line-height: 1.25em;\n  word-break: break-word;\n}\np  { color: grey85; font-size:85%; }\ncode,\npre,\ntextarea.code {\n  font-family: SFMono-Regular, Consolas, 'Liberation Mono', Menlo, monospace;\n  font-size: 0.875rem;\n  line-height: 1.5em;\n}\n\npre,\ntextarea.code {\n  background-color: var(--color-background-accented);\n  border: var(--border);\n  border-radius: var(--border-radius);\n  color: var(--color-text);\n  overflow-x: auto;\n  padding: 0.625rem;\n  tab-size: 4;\n  white-space: pre;\n}\n"

let mutable templ_main = template::must(template::new("").parse("\n<html>\n<style>" + COMMON_STYLE + "</style>\n<body>\n<h1>cmd/trace: the Go trace event viewer</h1>\n<p>\n  This web server provides various visualizations of an event log gathered during\n  the execution of a Go program that uses the <a href='https://pkg.go.dev/runtime/trace'>runtime/trace</a> package.\n</p>\n\n<h2>Event timelines for running goroutines</h2>\n{{range $i, $view := $}}\n{{if $view.Ranges}}\n{{if eq $i 0}}\n<p>\n  Large traces are split into multiple sections of equal data size\n  (not duration) to avoid overwhelming the visualizer.\n</p>\n{{end}}\n<ul>\n\t{{range $index, $e := $view.Ranges}}\n\t\t<li><a href=\"{{$view.URL $index}}\">View trace by {{$view.Type}} ({{$e.Name}})</a></li>\n\t{{end}}\n</ul>\n{{else}}\n<ul>\n\t<li><a href=\"{{$view.URL -1}}\">View trace by {{$view.Type}}</a></li>\n</ul>\n{{end}}\n{{end}}\n<p>\n  This view displays a series of timelines for a type of resource.\n  The \"by proc\" view consists of a timeline for each of the GOMAXPROCS\n  logical processors, showing which goroutine (if any) was running on that\n  logical processor at each moment.\n  The \"by thread\" view (if available) consists of a similar timeline for each\n  OS thread.\n\n  Each goroutine has an identifying number (e.g. G123), main function,\n  and color.\n\n  A colored bar represents an uninterrupted span of execution.\n\n  Execution of a goroutine may migrate from one logical processor to another,\n  causing a single colored bar to be horizontally continuous but\n  vertically displaced.\n</p>\n<p>\n  Clicking on a span reveals information about it, such as its\n  duration, its causal predecessors and successors, and the stack trace\n  at the final moment when it yielded the logical processor, for example\n  because it made a system call or tried to acquire a mutex.\n\n  Directly underneath each bar, a smaller bar or more commonly a fine\n  vertical line indicates an event occurring during its execution.\n  Some of these are related to garbage collection; most indicate that\n  a goroutine yielded its logical processor but then immediately resumed execution\n  on the same logical processor. Clicking on the event displays the stack trace\n  at the moment it occurred.\n</p>\n<p>\n  The causal relationships between spans of goroutine execution\n  can be displayed by clicking the Flow Events button at the top.\n</p>\n<p>\n  At the top (\"STATS\"), there are three additional timelines that\n  display statistical information.\n\n  \"Goroutines\" is a time series of the count of existing goroutines;\n  clicking on it displays their breakdown by state at that moment:\n  running, runnable, or waiting.\n\n  \"Heap\" is a time series of the amount of heap memory allocated (in orange)\n  and (in green) the allocation limit at which the next GC cycle will begin.\n\n  \"Threads\" shows the number of kernel threads in existence: there is\n  always one kernel thread per logical processor, and additional threads\n  are created for calls to non-Go code such as a system call or a\n  function written in C.\n</p>\n<p>\n  Above the event trace for the first logical processor are\n  traces for various runtime-internal events.\n\n  The \"GC\" bar shows when the garbage collector is running, and in which stage.\n  Garbage collection may temporarily affect all the logical processors\n  and the other metrics.\n\n  The \"Network\", \"Timers\", and \"Syscalls\" traces indicate events in\n  the runtime that cause goroutines to wake up.\n</p>\n<p>\n  The visualization allows you to navigate events at scales ranging from several\n  seconds to a handful of nanoseconds.\n\n  Consult the documentation for the Chromium <a href='https://www.chromium.org/developers/how-tos/trace-event-profiling-tool/'>Trace Event Profiling Tool<a/>\n  for help navigating the view.\n</p>\n\n<ul>\n<li><a href=\"/goroutines\">Goroutine analysis</a></li>\n</ul>\n<p>\n  This view displays information about each set of goroutines that\n  shares the same main function.\n\n  Clicking on a main function shows links to the four types of\n  blocking profile (see below) applied to that subset of goroutines.\n\n  It also shows a table of specific goroutine instances, with various\n  execution statistics and a link to the event timeline for each one.\n\n  The timeline displays only the selected goroutine and any others it\n  interacts with via block/unblock events. (The timeline is\n  goroutine-oriented rather than logical processor-oriented.)\n</p>\n\n<h2>Profiles</h2>\n<p>\n  Each link below displays a global profile in zoomable graph form as\n  produced by <a href='https://go.dev/blog/pprof'>pprof</a>'s \"web\" command.\n\n  In addition there is a link to download the profile for offline\n  analysis with pprof.\n\n  All four profiles represent causes of delay that prevent a goroutine\n  from running on a logical processor: because it was waiting for the network,\n  for a synchronization operation on a mutex or channel, for a system call,\n  or for a logical processor to become available.\n</p>\n<ul>\n<li><a href=\"/io\">Network blocking profile</a> (<a href=\"/io?raw=1\" download=\"io.profile\">⬇</a>)</li>\n<li><a href=\"/block\">Synchronization blocking profile</a> (<a href=\"/block?raw=1\" download=\"block.profile\">⬇</a>)</li>\n<li><a href=\"/syscall\">Syscall profile</a> (<a href=\"/syscall?raw=1\" download=\"syscall.profile\">⬇</a>)</li>\n<li><a href=\"/sched\">Scheduler latency profile</a> (<a href=\"/sched?raw=1\" download=\"sched.profile\">⬇</a>)</li>\n</ul>\n\n<h2>User-defined tasks and regions</h2>\n<p>\n  The trace API allows a target program to annotate a <a\n  href='https://pkg.go.dev/runtime/trace#Region'>region</a> of code\n  within a goroutine, such as a key function, so that its performance\n  can be analyzed.\n\n  <a href='https://pkg.go.dev/runtime/trace#Log'>Log events</a> may be\n  associated with a region to record progress and relevant values.\n\n  The API also allows annotation of higher-level\n  <a href='https://pkg.go.dev/runtime/trace#Task'>tasks</a>,\n  which may involve work across many goroutines.\n</p>\n<p>\n  The links below display, for each region and task, a histogram of its execution times.\n\n  Each histogram bucket contains a sample trace that records the\n  sequence of events such as goroutine creations, log events, and\n  subregion start/end times.\n\n  For each task, you can click through to a logical-processor or\n  goroutine-oriented view showing the tasks and regions on the\n  timeline.\n\n  Such information may help uncover which steps in a region are\n  unexpectedly slow, or reveal relationships between the data values\n  logged in a request and its running time.\n</p>\n<ul>\n<li><a href=\"/usertasks\">User-defined tasks</a></li>\n<li><a href=\"/userregions\">User-defined regions</a></li>\n</ul>\n\n<h2>Garbage collection metrics</h2>\n<ul>\n<li><a href=\"/mmu\">Minimum mutator utilization</a></li>\n</ul>\n<p>\n  This chart indicates the maximum GC pause time (the largest x value\n  for which y is zero), and more generally, the fraction of time that\n  the processors are available to application goroutines (\"mutators\"),\n  for any time window of a specified size, in the worst case.\n</p>\n</body>\n</html>\n"))

export struct View {
    export type: ViewType,
    export ranges: [Range],
}

export type ViewType = string

export const VIEW_PROC: ViewType = "proc"

export const VIEW_THREAD: ViewType = "thread"

export function (v: View).url(range_idx: integer) -> string {
    if range_idx < 0 {
        return fmt::sprintf("/trace?view=%s", v.type)
    }
    return v.ranges[range_idx].url(v.type)
}

export struct Range {
    export name: string,
    export start: integer,
    export end: integer,
    export start_time: int64,
    export end_time: int64,
}

export function (r: Range).url(view_type: ViewType) -> string {
    return fmt::sprintf("/trace?view=%s&start=%d&end=%d", view_type, r.start, r.end)
}

export function trace_handler() -> http::Handler {
    return function(w: http::ResponseWriter, mutable r: &http::Request) {
        {
            let err = r.parse_form()
            if err != nil {
                http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
        }
        let html = strings::replace_all(templ_trace, "{{PARAMS}}", r.form.encode())
        w.write(html as [byte])
    } as http::HandlerFunc
}

// https://chromium.googlesource.com/catapult/+/9508452e18f130c98499cb4c4f1e1efaedee8962/tracing/docs/embedding-trace-viewer.md
// This is almost verbatim copy of https://chromium-review.googlesource.com/c/catapult/+/2062938/2/tracing/bin/index.html
let templ_trace = "\n<html>\n<head>\n<script src=\"/static/webcomponents.min.js\"></script>\n<script>\n'use strict';\n\nfunction onTraceViewerImportFail() {\n  document.addEventListener('DOMContentLoaded', function() {\n    document.body.textContent =\n    '/static/trace_viewer_full.html is missing. File a bug in https://golang.org/issue';\n  });\n}\n</script>\n\n<link rel=\"import\" href=\"/static/trace_viewer_full.html\"\n      onerror=\"onTraceViewerImportFail(event)\">\n\n<style type=\"text/css\">\n  html, body {\n    box-sizing: border-box;\n    overflow: hidden;\n    margin: 0px;\n    padding: 0;\n    width: 100%;\n    height: 100%;\n  }\n  #trace-viewer {\n    width: 100%;\n    height: 100%;\n  }\n  #trace-viewer:focus {\n    outline: none;\n  }\n</style>\n<script>\n'use strict';\n(function() {\n  var viewer;\n  var url;\n  var model;\n\n  function load() {\n    var req = new XMLHttpRequest();\n    var isBinary = /[.]gz$/.test(url) || /[.]zip$/.test(url);\n    req.overrideMimeType('text/plain; charset=x-user-defined');\n    req.open('GET', url, true);\n    if (isBinary)\n      req.responseType = 'arraybuffer';\n\n    req.onreadystatechange = function(event) {\n      if (req.readyState !== 4)\n        return;\n\n      window.setTimeout(function() {\n        if (req.status === 200)\n          onResult(isBinary ? req.response : req.responseText);\n        else\n          onResultFail(req.status);\n      }, 0);\n    };\n    req.send(null);\n  }\n\n  function onResultFail(err) {\n    var overlay = new tr.ui.b.Overlay();\n    overlay.textContent = err + ': ' + url + ' could not be loaded';\n    overlay.title = 'Failed to fetch data';\n    overlay.visible = true;\n  }\n\n  function onResult(result) {\n    model = new tr.Model();\n    var opts = new tr.importer.ImportOptions();\n    opts.shiftWorldToZero = false;\n    var i = new tr.importer.Import(model, opts);\n    var p = i.importTracesWithProgressDialog([result]);\n    p.then(onModelLoaded, onImportFail);\n  }\n\n  function onModelLoaded() {\n    viewer.model = model;\n    viewer.viewTitle = \"trace\";\n\n    if (!model || model.bounds.isEmpty)\n      return;\n    var sel = window.location.hash.substr(1);\n    if (sel === '')\n      return;\n    var parts = sel.split(':');\n    var range = new (tr.b.Range || tr.b.math.Range)();\n    range.addValue(parseFloat(parts[0]));\n    range.addValue(parseFloat(parts[1]));\n    viewer.trackView.viewport.interestRange.set(range);\n  }\n\n  function onImportFail(err) {\n    var overlay = new tr.ui.b.Overlay();\n    overlay.textContent = tr.b.normalizeException(err).message;\n    overlay.title = 'Import error';\n    overlay.visible = true;\n  }\n\n  document.addEventListener('WebComponentsReady', function() {\n    var container = document.createElement('track-view-container');\n    container.id = 'track_view_container';\n\n    viewer = document.createElement('tr-ui-timeline-view');\n    viewer.track_view_container = container;\n    Polymer.dom(viewer).appendChild(container);\n\n    viewer.id = 'trace-viewer';\n    viewer.globalMode = true;\n    Polymer.dom(document.body).appendChild(viewer);\n\n    url = '/jsontrace?{{PARAMS}}';\n    load();\n  });\n}());\n</script>\n</head>\n<body>\n</body>\n</html>\n"

//go:embed static/trace_viewer_full.html static/webcomponents.min.js
let mutable static_content: embed::FS

export function static_handler() -> http::Handler {
    return http::file_server(http::fs(static_content))
}
