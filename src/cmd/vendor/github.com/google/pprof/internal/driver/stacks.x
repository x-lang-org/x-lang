// Copyright 2022 Google Inc. All Rights Reserved.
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

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/driver/stacks.go
module driver

import encoding.json
import html.template
import net.http
import "github.com/google/pprof/internal/measurement"

// WebInterface.stack_view generates the flamegraph view.
function (mutable ui: &WebInterface).stack_view(w: http::ResponseWriter, req: &http::Request) {
    let (mutable rpt, err_list) = ui.make_report(w, req, ["svg"], function(mutable cfg: &Config) {
        cfg.call_tree = true
        cfg.trim = false
        if cfg.granularity == "" {
            cfg.granularity = "filefunctions"
        }
    })
    if rpt == nil {
        return
    }
    let mutable stacks = rpt.stacks()
    let (b, err) = json::marshal(stacks)
    if err != nil {
        http::error_val(w, "error serializing stacks for flame graph", http::STATUS_INTERNAL_SERVER_ERROR)
        ui.options.ui.print_err(err)
        return
    }
    let mutable nodes = ([string])::with_length(stacks.sources.length())
    for (i, src) in stacks.sources {
        nodes[i] = src.full_name
    }
    nodes[0] = ""
    ui.render(w, req, "stacks", rpt, err_list, stacks.legend(), WebArgs { stacks: b as template::JS, nodes: nodes, unit_defs: measurement::unit_types })
}
