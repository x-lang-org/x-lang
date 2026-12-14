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

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/driver/svg.go
module driver

import regexp
import strings
import "github.com/google/pprof/third_party/svgpan"

let mutable view_box = regexp::must_compile("<svg\\s*width=\"[^\"]+\"\\s*height=\"[^\"]+\"\\s*viewBox=\"[^\"]+\"")

let mutable graph_id = regexp::must_compile("<g id=\"graph\\d\"")

let mutable svg_close = regexp::must_compile("</svg>")

// massage_svg enhances the SVG output from DOT to provide better
// panning inside a web browser. It uses the svgpan library, which is
// embedded into the svgpan.JSSource variable.
function massage_svg(mutable svg: string) -> string {
    svg = strings::replace_all(svg, "&;", "&amp;;")
    {
        let loc = view_box.find_string_index(svg)
        if loc != nil {
            svg = svg[..<loc[0]] + "<svg width=\"100%\" height=\"100%\"" + svg[loc[1]..]
        }
    }
    {
        let loc = graph_id.find_string_index(svg)
        if loc != nil {
            svg = svg[..<loc[0]] + "<script type=\"text/ecmascript\"><![CDATA[" + svgpan::js_source + "]]></script>" + "<g id=\"viewport\" transform=\"scale(0.5,0.5) translate(0,0)\">" + svg[loc[0]..]
        }
    }
    {
        let loc = svg_close.find_string_index(svg)
        if loc != nil {
            svg = svg[..<loc[0]] + "</g>" + svg[loc[0]..]
        }
    }
    return svg
}
