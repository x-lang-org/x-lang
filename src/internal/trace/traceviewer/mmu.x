// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Minimum mutator utilization (MMU) graphing.
// TODO:
//
// In worst window list, show break-down of GC utilization sources
// (STW, assist, etc). Probably requires a different MutatorUtil
// representation.
//
// When a window size is selected, show a second plot of the mutator
// utilization distribution for that window size.
//
// Render plot progressively so rough outline is visible quickly even
// for very complex MUTs. Start by computing just a few window sizes
// and then add more window sizes.
//
// Consider using sampling to compute an approximate MUT. This would
// work by sampling the mutator utilization at randomly selected
// points in time in the trace to build an empirical distribution. We
// could potentially put confidence intervals on these estimates and
// render this progressively as we refine the distributions.

// X 0.0.2 — src/internal/trace/traceviewer/mmu.x
module traceviewer

import encoding.json
import fmt
import internal.trace
import log
import math
import net.http
import strconv
import strings
import sync
import time

export type MutatorUtilFunc = (trace::UtilFlags) -> ([[trace::MutatorUtil]], Error)

export function mmu_handler_func(ranges: [Range], f: MutatorUtilFunc) -> http::HandlerFunc {
    let mutable mmu = &Mmu { cache: ({trace::UtilFlags: &MmuCacheEntry})::new(), f: f, ranges: ranges }
    return function(w: http::ResponseWriter, mutable r: &http::Request) {
        when r.form_value("mode") is {
            "plot" => {
                mmu.handle_plot(w, r)
                return
            }
            "details" => {
                mmu.handle_details(w, r)
                return
            }
        }
        http::serve_content(w, r, "", time::Time {}, strings::new_reader(templ_mmu))
    }
}

let util_flag_names: {string: trace::UtilFlags} = {
    "perProc": trace::UTIL_PER_PROC,
    "stw": trace::UTIL_STW,
    "background": trace::UTIL_BACKGROUND,
    "assist": trace::UTIL_ASSIST,
    "sweep": trace::UTIL_SWEEP,
}

function request_util_flags(mutable r: &http::Request) -> trace::UtilFlags {
    let mutable flags: trace::UtilFlags = 0
    for flag_str in strings::split_seq(r.form_value("flags"), "|") {
        flags |= util_flag_names[flag_str]
    }
    return flags
}

struct MmuCacheEntry {
    init: sync::Once,
    util: [[trace::MutatorUtil]],
    mmu_curve: &trace::MMUCurve,
    err: Error,
}

struct Mmu {
    mu: sync::Mutex,
    cache: {trace::UtilFlags: &MmuCacheEntry},
    f: MutatorUtilFunc,
    ranges: [Range],
}

function (mutable m: &Mmu).get(flags: trace::UtilFlags) -> ([[trace::MutatorUtil]], &trace::MMUCurve, Error) {
    m.mu.lock()
    let mutable entry = m.cache[flags]
    if entry == nil {
        entry = &MmuCacheEntry {}
        m.cache[flags] = entry
    }
    m.mu.unlock()
    entry.init.do(function() {
        let (util, err) = m.f(flags)
        if err != nil {
            entry.err = err
        } else {
            entry.util = util
            entry.mmu_curve = trace::new_mmu_curve(util)
        }
    })
    return (entry.util, entry.mmu_curve, entry.err)
}

// Mmu.handle_plot serves the JSON data for the MMU plot.
export function (mutable m: &Mmu).handle_plot(w: http::ResponseWriter, mutable r: &http::Request) {
    let (mu, mutable mmu_curve, mutable err) = m.get(request_util_flags(r))
    if err != nil {
        http::error_val(w, fmt::sprintf("failed to produce MMU data: %v", err), http::STATUS_INTERNAL_SERVER_ERROR)
        return
    }
    let mutable quantiles: [float] = nil
    for flag_str in strings::split_seq(r.form_value("flags"), "|") {
        if flag_str == "mut" {
            quantiles = ([float]) { 0, 1 - .999, 1 - .99, 1 - .95 }
            break
        }
    }
    let mutable x_min = time::SECOND
    while x_min > 1 {
        {
            let mmu = mmu_curve.mmu(x_min)
            if mmu < 0.0001 {
                break
            }
        }
        x_min /= 1000
    }
    let mutable x_max = x_min * 1e6
    let mutable min_event = mu[0][0].time
    let mutable max_event = mu[0][mu[0].length() - 1].time
    for mu1 in mu[1..] {
        if mu1[0].time < min_event {
            min_event = mu1[0].time
        }
        if mu1[mu1.length() - 1].time > max_event {
            max_event = mu1[mu1.length() - 1].time
        }
    }
    {
        let max_max = (max_event - min_event) as time::Duration
        if x_max > max_max {
            x_max = max_max
        }
    }
    let log_min = math::log(x_min as float)
    let log_max = math::log(x_max as float)
    const SAMPLES = 100
    let mutable plot = ([[float]])::with_length(SAMPLES)
    {
        let mutable i = 0
        while i < SAMPLES {
            let window = math::exp((i as float) / (SAMPLES - 1) * (log_max - log_min) + log_min) as time::Duration
            if quantiles == nil {
                plot[i] = ([float])::with_length(2)
                plot[i][1] = mmu_curve.mmu(window)
            } else {
                plot[i] = ([float])::with_length(1 + quantiles.length())
                plot[i][1..].copy_from(mmu_curve.mud(window, quantiles))
            }
            plot[i][0] = window as float
            i += 1
        }
    }
    err = json::new_encoder(w).encode(({string: any}) {
        "xMin": x_min as int64,
        "xMax": x_max as int64,
        "quantiles": quantiles,
        "curve": plot,
    })
    if err != nil {
        log::printf("failed to serialize response: %v", err)
        return
    }
}

let templ_mmu = "<!doctype html>\n<html>\n  <head>\n    <meta charset=\"utf-8\">\n    <script type=\"text/javascript\" src=\"https://www.gstatic.com/charts/loader.js\"></script>\n    <script type=\"text/javascript\" src=\"https://ajax.googleapis.com/ajax/libs/jquery/3.2.1/jquery.min.js\"></script>\n    <script type=\"text/javascript\">\n      google.charts.load('current', {'packages':['corechart']});\n      var chartsReady = false;\n      google.charts.setOnLoadCallback(function() { chartsReady = true; refreshChart(); });\n\n      var chart;\n      var curve;\n\n      function niceDuration(ns) {\n          if (ns < 1e3) { return ns + 'ns'; }\n          else if (ns < 1e6) { return ns / 1e3 + 'µs'; }\n          else if (ns < 1e9) { return ns / 1e6 + 'ms'; }\n          else { return ns / 1e9 + 's'; }\n      }\n\n      function niceQuantile(q) {\n        return 'p' + q*100;\n      }\n\n      function mmuFlags() {\n        var flags = \"\";\n        $(\"#options input\").each(function(i, elt) {\n          if (elt.checked)\n            flags += \"|\" + elt.id;\n        });\n        return flags.substr(1);\n      }\n\n      function refreshChart() {\n        if (!chartsReady) return;\n        var container = $('#mmu_chart');\n        container.css('opacity', '.5');\n        refreshChart.count++;\n        var seq = refreshChart.count;\n        $.getJSON('?mode=plot&flags=' + mmuFlags())\n         .fail(function(xhr, status, error) {\n           alert('failed to load plot: ' + status);\n         })\n         .done(function(result) {\n           if (refreshChart.count === seq)\n             drawChart(result);\n         });\n      }\n      refreshChart.count = 0;\n\n      function drawChart(plotData) {\n        curve = plotData.curve;\n        var data = new google.visualization.DataTable();\n        data.addColumn('number', 'Window duration');\n        data.addColumn('number', 'Minimum mutator utilization');\n        if (plotData.quantiles) {\n          for (var i = 1; i < plotData.quantiles.length; i++) {\n            data.addColumn('number', niceQuantile(1 - plotData.quantiles[i]) + ' MU');\n          }\n        }\n        data.addRows(curve);\n        for (var i = 0; i < curve.length; i++) {\n          data.setFormattedValue(i, 0, niceDuration(curve[i][0]));\n        }\n\n        var options = {\n          chart: {\n            title: 'Minimum mutator utilization',\n          },\n          hAxis: {\n            title: 'Window duration',\n            scaleType: 'log',\n            ticks: [],\n          },\n          vAxis: {\n            title: 'Minimum mutator utilization',\n            minValue: 0.0,\n            maxValue: 1.0,\n          },\n          legend: { position: 'none' },\n          focusTarget: 'category',\n          width: 900,\n          height: 500,\n          chartArea: { width: '80%', height: '80%' },\n        };\n        for (var v = plotData.xMin; v <= plotData.xMax; v *= 10) {\n          options.hAxis.ticks.push({v:v, f:niceDuration(v)});\n        }\n        if (plotData.quantiles) {\n          options.vAxis.title = 'Mutator utilization';\n          options.legend.position = 'in';\n        }\n\n        var container = $('#mmu_chart');\n        container.empty();\n        container.css('opacity', '');\n        chart = new google.visualization.LineChart(container[0]);\n        chart = new google.visualization.LineChart(document.getElementById('mmu_chart'));\n        chart.draw(data, options);\n\n        google.visualization.events.addListener(chart, 'select', selectHandler);\n        $('#details').empty();\n      }\n\n      function selectHandler() {\n        var items = chart.getSelection();\n        if (items.length === 0) {\n          return;\n        }\n        var details = $('#details');\n        details.empty();\n        var windowNS = curve[items[0].row][0];\n        var url = '?mode=details&window=' + windowNS + '&flags=' + mmuFlags();\n        $.getJSON(url)\n         .fail(function(xhr, status, error) {\n            details.text(status + ': ' + url + ' could not be loaded');\n         })\n         .done(function(worst) {\n            details.text('Lowest mutator utilization in ' + niceDuration(windowNS) + ' windows:');\n            for (var i = 0; i < worst.length; i++) {\n              details.append($('<br>'));\n              var text = worst[i].MutatorUtil.toFixed(3) + ' at time ' + niceDuration(worst[i].Time);\n              details.append($('<a/>').text(text).attr('href', worst[i].URL));\n            }\n         });\n      }\n\n      $.when($.ready).then(function() {\n        $(\"#options input\").click(refreshChart);\n      });\n    </script>\n    <style>\n      .help {\n        display: inline-block;\n        position: relative;\n        width: 1em;\n        height: 1em;\n        border-radius: 50%;\n        color: #fff;\n        background: #555;\n        text-align: center;\n        cursor: help;\n      }\n      .help > span {\n        display: none;\n      }\n      .help:hover > span {\n        display: block;\n        position: absolute;\n        left: 1.1em;\n        top: 1.1em;\n        background: #555;\n        text-align: left;\n        width: 20em;\n        padding: 0.5em;\n        border-radius: 0.5em;\n        z-index: 5;\n      }\n    </style>\n  </head>\n  <body>\n    <div style=\"position: relative\">\n      <div id=\"mmu_chart\" style=\"width: 900px; height: 500px; display: inline-block; vertical-align: top\">Loading plot...</div>\n      <div id=\"options\" style=\"display: inline-block; vertical-align: top\">\n        <p>\n          <b>View</b><br>\n          <input type=\"radio\" name=\"view\" id=\"system\" checked><label for=\"system\">System</label>\n          <span class=\"help\">?<span>Consider whole system utilization. For example, if one of four procs is available to the mutator, mutator utilization will be 0.25. This is the standard definition of an MMU.</span></span><br>\n          <input type=\"radio\" name=\"view\" id=\"perProc\"><label for=\"perProc\">Per-goroutine</label>\n          <span class=\"help\">?<span>Consider per-goroutine utilization. When even one goroutine is interrupted by GC, mutator utilization is 0.</span></span><br>\n        </p>\n        <p>\n          <b>Include</b><br>\n          <input type=\"checkbox\" id=\"stw\" checked><label for=\"stw\">STW</label>\n          <span class=\"help\">?<span>Stop-the-world stops all goroutines simultaneously.</span></span><br>\n          <input type=\"checkbox\" id=\"background\" checked><label for=\"background\">Background workers</label>\n          <span class=\"help\">?<span>Background workers are GC-specific goroutines. 25% of the CPU is dedicated to background workers during GC.</span></span><br>\n          <input type=\"checkbox\" id=\"assist\" checked><label for=\"assist\">Mark assist</label>\n          <span class=\"help\">?<span>Mark assists are performed by allocation to prevent the mutator from outpacing GC.</span></span><br>\n          <input type=\"checkbox\" id=\"sweep\"><label for=\"sweep\">Sweep</label>\n          <span class=\"help\">?<span>Sweep reclaims unused memory between GCs. (Enabling this may be very slow.).</span></span><br>\n        </p>\n        <p>\n          <b>Display</b><br>\n          <input type=\"checkbox\" id=\"mut\"><label for=\"mut\">Show percentiles</label>\n          <span class=\"help\">?<span>Display percentile mutator utilization in addition to minimum. E.g., p99 MU drops the worst 1% of windows.</span></span><br>\n        </p>\n      </div>\n    </div>\n    <div id=\"details\">Select a point for details.</div>\n  </body>\n</html>\n"

// Mmu.handle_details serves details of an MMU graph at a particular window.
export function (mutable m: &Mmu).handle_details(w: http::ResponseWriter, mutable r: &http::Request) {
    let (_, mutable mmu_curve, mutable err) = m.get(request_util_flags(r))
    if err != nil {
        http::error_val(w, fmt::sprintf("failed to produce MMU data: %v", err), http::STATUS_INTERNAL_SERVER_ERROR)
        return
    }
    let window_str = r.form_value("window")
    let (window, _re_0_1) = strconv::parse_uint(window_str, 10, 64)
    err = _re_0_1
    if err != nil {
        http::error_val(w, fmt::sprintf("failed to parse window parameter %q: %v", window_str, err), http::STATUS_BAD_REQUEST)
        return
    }
    let worst = mmu_curve.examples(window as time::Duration, 10)
    let mutable links: [LinkedUtilWindow] = nil
    for ui in worst {
        links = links.appending(m.new_linked_util_window(ui, window as time::Duration))
    }
    err = json::new_encoder(w).encode(links)
    if err != nil {
        log::printf("failed to serialize trace: %v", err)
        return
    }
}

struct LinkedUtilWindow {
    export util_window: trace::UtilWindow,
    export url: string,
}

function (m: &Mmu).new_linked_util_window(ui: trace::UtilWindow, window: time::Duration) -> LinkedUtilWindow {
    let mutable r = Range {}
    for _range_v in m.ranges {
        r = _range_v
        if r.end_time > ui.time {
            break
        }
    }
    return LinkedUtilWindow { util_window: ui, url: fmt::sprintf("%s#%v:%v", r.url(VIEW_PROC), (ui.time as float) / 1e6, ((ui.time + (window as int64)) as float) / 1e6) }
}
