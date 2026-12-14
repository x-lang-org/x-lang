// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !cmd_go_bootstrap

// Translated from go1.27.5 src/cmd/go/internal/telemetrystats/telemetrystats.go
module telemetrystats

import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.modload
import cmd.internal.telemetry.counter
import strings

export function increment() {
    increment_config()
    increment_version_counters()
}

// increment_config increments counters for the configuration
// the command is running in.
function increment_config() {
    let mutable s = modload::new_loader()
    if not s.will_be_enabled() {
        counter::inc("go/mode:gopath")
    } else {
        {
            let workfile = s.find_go_work(base::cwd())
            if workfile != "" {
                counter::inc("go/mode:workspace")
            } else {
                counter::inc("go/mode:module")
            }
        }
    }
    if cfg::build_context.cgo_enabled {
        counter::inc("go/cgo:enabled")
    } else {
        counter::inc("go/cgo:disabled")
    }
    counter::inc("go/platform/target/goos:" + cfg::goos)
    counter::inc("go/platform/target/goarch:" + cfg::goarch)
    counter::inc("go/platform/target/port:" + cfg::goos + "-" + cfg::goarch)
    when cfg::goarch is {
        "386" => {
            counter::inc("go/platform/target/go386:" + cfg::go386)
        }
        "amd64" => {
            counter::inc("go/platform/target/goamd64:" + cfg::goamd64)
        }
        "arm" => {
            counter::inc("go/platform/target/goarm:" + cfg::goarm)
        }
        "arm64" => {
            counter::inc("go/platform/target/goarm64:" + cfg::goarm64)
        }
        "mips" => {
            counter::inc("go/platform/target/gomips:" + cfg::gomips)
        }
        "ppc64" => {
            counter::inc("go/platform/target/goppc64:" + cfg::goppc64)
        }
        "riscv64" => {
            counter::inc("go/platform/target/goriscv64:" + cfg::goriscv64)
        }
        "wasm" => {
            counter::inc("go/platform/target/gowasm:" + cfg::gowasm)
        }
    }
    if cfg::experiment != nil {
        for exp in strings::split_seq(cfg::experiment.string(), ",") {
            if exp == "" {
                continue
            }
            counter::inc("go/goexperiment:" + exp)
        }
    }
}
