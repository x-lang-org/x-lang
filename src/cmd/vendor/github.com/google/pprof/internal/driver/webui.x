// Copyright 2017 Google Inc. All Rights Reserved.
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

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/driver/webui.go
module driver

import bytes
import fmt
import html.template
import io
import maps
import net
import net.http
import net.url as gourl
import os
import os.exec
import slices
import strconv
import strings
import time
import "github.com/google/pprof/internal/graph"
import "github.com/google/pprof/internal/measurement"
import "github.com/google/pprof/internal/plugin"
import "github.com/google/pprof/internal/report"
import "github.com/google/pprof/profile"

// WebInterface holds the state needed for serving a browser based interface.
struct WebInterface {
    prof: &profile::Profile,
    copier: ProfileCopier,
    options: &plugin::Options,
    help: {string: string},
    settings_file: string,
}

function make_web_interface(p: &profile::Profile, copier: ProfileCopier, opt: &plugin::Options) -> (&WebInterface, Error) {
    let (settings_file, err) = settings_file_name()
    if err != nil {
        return (nil, err)
    }
    return (&WebInterface { prof: p, copier: copier, options: opt, help: ({string: string})::new(), settings_file: settings_file }, nil)
}

// MAX_ENTRIES is the maximum number of entries to print for text interfaces.
const MAX_ENTRIES = 50

// ErrorCatcher is a UI that captures errors for reporting to the browser.
struct ErrorCatcher {
    export ui: plugin::UI,
    errors: [string],
}

export function (self_recv: ErrorCatcher).is_terminal() -> boolean {
    return self_recv.ui.is_terminal()
}

export function (self_recv: ErrorCatcher).print(p_0: any...) {
    self_recv.ui.print(p_0...)
}

export function (self_recv: ErrorCatcher).read_line(prompt: string) -> (string, Error) {
    return self_recv.ui.read_line(prompt)
}

export function (self_recv: ErrorCatcher).set_auto_complete(complete: (string) -> string) {
    self_recv.ui.set_auto_complete(complete)
}

export function (self_recv: ErrorCatcher).want_browser() -> boolean {
    return self_recv.ui.want_browser()
}

export function (mutable ec: &ErrorCatcher).print_err(args: [any]...) {
    ec.errors = ec.errors.appending(strings::trim_suffix(fmt::sprintln(args...), "\n"))
    ec.ui.print_err(args...)
}

// WebArgs contains arguments passed to templates in webhtml.go.
struct WebArgs {
    export title: string,
    export errors: [string],
    export total: int64,
    export sample_types: [string],
    export legend: [string],
    export doc_url: string,
    export standalone: boolean,
    export help: {string: string},
    export nodes: [string],
    export html_body: template::HTML,
    export text_body: string,
    export top: [report::TextItem],
    export listing: report::WebListData,
    export flame_graph: template::JS,
    export stacks: template::JS,
    export configs: [ConfigMenuEntry],
    export unit_defs: [measurement::UnitType_inner],
}

function serve_web_interface(hostport: string, mutable p: &profile::Profile, o: &plugin::Options, disable_browser: boolean) -> Error {
    let (host, port, mutable err) = get_host_and_port(hostport)
    if err != nil {
        return err
    }
    interactive_mode = true
    let copier = make_profile_copier(p)
    let mutable ui: &WebInterface = nil
    (ui, err) = make_web_interface(p, copier, o)
    if err != nil {
        return err
    }
    for (n, c) in pprof_commands {
        ui.help[n] = c.description
    }
    maps::copy(ui.help, config_help)
    ui.help["details"] = "Show information about the profile and this view"
    ui.help["graph"] = "Display profile as a directed graph"
    ui.help["flamegraph"] = "Display profile as a flame graph"
    ui.help["reset"] = "Show the entire profile"
    ui.help["save_config"] = "Save current settings"
    let mutable server = o.http_server
    if server == nil {
        server = default_web_server
    }
    let args = &plugin::HTTPServerArgs {
        hostport: net::join_host_port(host, strconv::itoa(port)),
        host: host,
        port: port,
        handlers: {
            "/": redirect_with_query("flamegraph", http::STATUS_MOVED_PERMANENTLY),
            "/graph": ui.dot as http::HandlerFunc,
            "/top": ui.top as http::HandlerFunc,
            "/disasm": ui.disasm as http::HandlerFunc,
            "/source": ui.source as http::HandlerFunc,
            "/peek": ui.peek as http::HandlerFunc,
            "/flamegraph": ui.stack_view as http::HandlerFunc,
            "/saveconfig": ui.save_config as http::HandlerFunc,
            "/deleteconfig": ui.delete_config as http::HandlerFunc,
            "/download": function(w: http::ResponseWriter, req: &http::Request) {
                w.header().set("Content-Type", "application/vnd.google.protobuf+gzip")
                w.header().set("Content-Disposition", "attachment;filename=profile.pb.gz")
                p.write(w)
            } as http::HandlerFunc,
            "/flamegraph2": redirect_with_query("flamegraph", http::STATUS_MOVED_PERMANENTLY),
            "/flamegraphold": redirect_with_query("flamegraph", http::STATUS_MOVED_PERMANENTLY),
        },
    }
    let url = "http://" + args.hostport
    o.ui.print("Serving web UI on ", url)
    if o.ui.want_browser() and not disable_browser {
        concurrently { open_browser(url, o) }
    }
    return server(args)
}

function get_host_and_port(hostport: string) -> (string, integer, Error) {
    let (mutable host, port_str, mutable err) = net::split_host_port(hostport)
    if err != nil {
        return ("", 0, fmt::errorf("could not split http address: %v", err))
    }
    if host == "" {
        host = "localhost"
    }
    let mutable port: integer = 0
    if port_str == "" {
        let (ln, mutable err) = net::listen("tcp", net::join_host_port(host, "0"))
        if err != nil {
            return ("", 0, fmt::errorf("could not generate random port: %v", err))
        }
        port = (assert_as<&net::TCPAddr>(ln.addr())).port
        err = ln.close()
        if err != nil {
            return ("", 0, fmt::errorf("could not generate random port: %v", err))
        }
    } else {
        (port, err) = strconv::atoi(port_str)
        if err != nil {
            return ("", 0, fmt::errorf("invalid port number: %v", err))
        }
    }
    return (host, port, nil)
}

function default_web_server(args: &plugin::HTTPServerArgs) -> Error {
    let (ln, err) = net::listen("tcp", args.hostport)
    if err != nil {
        return err
    }
    let is_local = is_localhost(args.host)
    let handler = function(w: http::ResponseWriter, req: &http::Request) {
        if is_local {
            let (host, _, err) = net::split_host_port(req.remote_addr)
            if err != nil or not is_localhost(host) {
                http::error_val(w, "permission denied", http::STATUS_FORBIDDEN)
                return
            }
        }
        let mutable h = args.handlers[req.url.path]
        if h == nil {
            h = http::default_serve_mux
        }
        h.serve_http(w, req)
    } as http::HandlerFunc
    let mutable mux = http::new_serve_mux()
    mux.handle("/ui/", http::strip_prefix("/ui", handler))
    mux.handle("/", redirect_with_query("/ui", http::STATUS_TEMPORARY_REDIRECT))
    let mutable s = &http::Server { handler: mux }
    return s.serve(ln)
}

// redirect_with_query responds with a given redirect code, preserving query
// parameters in the redirect URL. It does not convert relative paths to
// absolute paths like http.Redirect does, so that HTTPServerArgs.Handlers can
// generate relative redirects that work with the external prefixing.
function redirect_with_query(path: string, code: integer) -> http::HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) {
        let mutable path_with_query = &gourl::URL { path: path, raw_query: r.url.raw_query }
        w.header().set("Location", path_with_query.string())
        w.write_header(code)
    }
}

function is_localhost(host: string) -> boolean {
    return slices::contains(["localhost", "127.0.0.1", "[::1]", "::1"], host)
}

function open_browser(url: string, o: &plugin::Options) {
    let (base_url, _) = gourl::parse(url)
    let mutable current = current_config()
    let (mutable u, _) = current.make_url(*base_url)
    time::sleep(time::MILLISECOND * 500)
    for b in browsers() {
        let args = strings::split(b, " ")
        if args.length() == 0 {
            continue
        }
        let mutable viewer = exec::command(args[0], args[1..].appending(u.string())...)
        viewer.stderr = os::stderr
        {
            let err = viewer.start()
            if err == nil {
                return
            }
        }
    }
    o.ui.print_err(u.string())
}

// WebInterface.make_report generates a report for the specified command.
// If configEditor is not null, it is used to edit the config used for the report.
function (ui: &WebInterface).make_report(w: http::ResponseWriter, mutable req: &http::Request, cmd: [string], config_editor: (&Config) -> unit) -> (&report::Report, [string]) {
    let mutable cfg = current_config()
    {
        let err = cfg.apply_url(req.url.query())
        if err != nil {
            http::error_val(w, err.error(), http::STATUS_BAD_REQUEST)
            ui.options.ui.print_err(err)
            return (nil, nil)
        }
    }
    if config_editor != nil {
        config_editor(&cfg)
    }
    let catcher = &ErrorCatcher { ui: ui.options.ui }
    let mutable options = *ui.options
    options.ui = catcher
    let (_, rpt, err) = generate_raw_report(ui.copier.new_copy(), cmd, cfg, &options)
    if err != nil {
        http::error_val(w, err.error(), http::STATUS_BAD_REQUEST)
        ui.options.ui.print_err(err)
        return (nil, nil)
    }
    return (rpt, catcher.errors)
}

// render_html generates html using the named template based on the contents of data.
function render_html(dst: io::Writer, tmpl: string, mutable rpt: &report::Report, err_list: [string], legend: [string], mutable data: WebArgs) -> Error {
    let file = get_from_legend(legend, "File: ", "unknown")
    let profile = get_from_legend(legend, "Type: ", "unknown")
    data.title = file + " " + profile
    data.errors = err_list
    data.total = rpt.total()
    data.doc_url = rpt.doc_url()
    data.legend = legend
    return get_html_templates().execute_template(dst, tmpl, data)
}

// WebInterface.render responds with html generated by passing data to the named template.
function (ui: &WebInterface).render(w: http::ResponseWriter, req: &http::Request, tmpl: string, rpt: &report::Report, err_list: [string], legend: [string], mutable data: WebArgs) {
    data.sample_types = sample_types(ui.prof)
    data.help = ui.help
    data.configs = config_menu(ui.settings_file, *req.url)
    let mutable html = &bytes::Buffer {}
    {
        let err = render_html(html, tmpl, rpt, err_list, legend, data)
        if err != nil {
            http::error_val(w, "internal template error", http::STATUS_INTERNAL_SERVER_ERROR)
            ui.options.ui.print_err(err)
            return
        }
    }
    w.header().set("Content-Type", "text/html")
    w.write(html.bytes())
}

// WebInterface.dot generates a web page containing an svg diagram.
function (mutable ui: &WebInterface).dot(w: http::ResponseWriter, req: &http::Request) {
    let (rpt, err_list) = ui.make_report(w, req, ["svg"], nil)
    if rpt == nil {
        return
    }
    let (g, mutable config) = report::get_dot(rpt)
    let legend = config.labels
    config.labels = nil
    let mutable dot = &bytes::Buffer {}
    graph::compose_dot(dot, g, &graph::DotAttributes {}, config)
    let (svg, err) = dot_to_svg(dot.bytes())
    if err != nil {
        http::error_val(w, "Could not execute dot; may need to install graphviz.", http::STATUS_NOT_IMPLEMENTED)
        ui.options.ui.print_err("Failed to execute dot. Is Graphviz installed?\n", err)
        return
    }
    let mutable nodes = [""]
    for n in g.nodes {
        nodes = nodes.appending(n.info.name)
    }
    ui.render(w, req, "graph", rpt, err_list, legend, WebArgs { html_body: svg as string as template::HTML, nodes: nodes })
}

function dot_to_svg(dot: [byte]) -> ([byte], Error) {
    let mutable cmd = exec::command("dot", "-Tsvg")
    let mutable out = &bytes::Buffer {}
    (cmd.stdin, cmd.stdout, cmd.stderr) = (bytes::new_buffer(dot), out, os::stderr)
    {
        let err = cmd.run()
        if err != nil {
            return (nil, err)
        }
    }
    let mutable svg = bytes::replace_all(out.bytes(), "&;" as [byte], "&amp;;" as [byte])
    {
        let pos = bytes::index(svg, "<svg" as [byte])
        if pos >= 0 {
            svg = svg[pos..]
        }
    }
    return (svg, nil)
}

function (mutable ui: &WebInterface).top(w: http::ResponseWriter, req: &http::Request) {
    let (rpt, err_list) = ui.make_report(w, req, ["top"], function(mutable cfg: &Config) {
        cfg.node_count = 500
    })
    if rpt == nil {
        return
    }
    let (top, legend) = report::text_items(rpt)
    let mutable nodes: [string] = nil
    for item in top {
        nodes = nodes.appending(item.name)
    }
    ui.render(w, req, "top", rpt, err_list, legend, WebArgs { top: top, nodes: nodes })
}

// WebInterface.disasm generates a web page containing disassembly.
function (mutable ui: &WebInterface).disasm(w: http::ResponseWriter, mutable req: &http::Request) {
    let args = ["disasm", req.url.query().get("f")]
    let (rpt, err_list) = ui.make_report(w, req, args, nil)
    if rpt == nil {
        return
    }
    let mutable out = &bytes::Buffer {}
    {
        let err = report::print_assembly(out, rpt, ui.options.obj, MAX_ENTRIES)
        if err != nil {
            http::error_val(w, err.error(), http::STATUS_BAD_REQUEST)
            ui.options.ui.print_err(err)
            return
        }
    }
    let legend = report::profile_labels(rpt)
    ui.render(w, req, "plaintext", rpt, err_list, legend, WebArgs { text_body: out.string() })
}

// WebInterface.source generates a web page containing source code annotated with profile
// data.
function (mutable ui: &WebInterface).source(w: http::ResponseWriter, mutable req: &http::Request) {
    let args = ["weblist", req.url.query().get("f")]
    let (rpt, err_list) = ui.make_report(w, req, args, nil)
    if rpt == nil {
        return
    }
    let (listing, err) = report::make_web_list(rpt, ui.options.obj, MAX_ENTRIES)
    if err != nil {
        http::error_val(w, err.error(), http::STATUS_BAD_REQUEST)
        ui.options.ui.print_err(err)
        return
    }
    let legend = report::profile_labels(rpt)
    ui.render(w, req, "sourcelisting", rpt, err_list, legend, WebArgs { listing: listing })
}

// WebInterface.peek generates a web page listing callers/callers.
function (mutable ui: &WebInterface).peek(w: http::ResponseWriter, mutable req: &http::Request) {
    let args = ["peek", req.url.query().get("f")]
    let (rpt, err_list) = ui.make_report(w, req, args, function(mutable cfg: &Config) {
        cfg.granularity = "lines"
    })
    if rpt == nil {
        return
    }
    let mutable out = &bytes::Buffer {}
    {
        let err = report::generate(out, rpt, ui.options.obj)
        if err != nil {
            http::error_val(w, err.error(), http::STATUS_BAD_REQUEST)
            ui.options.ui.print_err(err)
            return
        }
    }
    let legend = report::profile_labels(rpt)
    ui.render(w, req, "plaintext", rpt, err_list, legend, WebArgs { text_body: out.string() })
}

// WebInterface.save_config saves URL configuration.
function (ui: &WebInterface).save_config(w: http::ResponseWriter, req: &http::Request) {
    {
        let err = set_config(ui.settings_file, *req.url)
        if err != nil {
            http::error_val(w, err.error(), http::STATUS_BAD_REQUEST)
            ui.options.ui.print_err(err)
            return
        }
    }
}

// WebInterface.delete_config deletes a configuration.
function (ui: &WebInterface).delete_config(w: http::ResponseWriter, mutable req: &http::Request) {
    let name = req.url.query().get("config")
    {
        let err = remove_config(ui.settings_file, name)
        if err != nil {
            http::error_val(w, err.error(), http::STATUS_BAD_REQUEST)
            ui.options.ui.print_err(err)
            return
        }
    }
}

// get_from_legend returns the suffix of an entry in legend that starts
// with param.  It returns def if no such entry is found.
function get_from_legend(legend: [string], param: string, def: string) -> string {
    for s in legend {
        if strings::has_prefix(s, param) {
            return s[param.length()..]
        }
    }
    return def
}
