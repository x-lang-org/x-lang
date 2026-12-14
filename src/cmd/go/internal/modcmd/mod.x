// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package modcmd implements the “go mod” command.

// Translated from go1.27.5 src/cmd/go/internal/modcmd/mod.go
module modcmd

import cmd.go.internal.base

export let cmd_mod = &base::Command {
    usage_line: "go mod",
    short: "module maintenance",
    long: "Go mod provides access to operations on modules.\n\nNote that support for modules is built into all the go commands,\nnot just 'go mod'. For example, day-to-day adding, removing, upgrading,\nand downgrading of dependencies should be done using 'go get'.\nSee 'go help modules' for an overview of module functionality.\n\t",
    commands: [cmd_download, cmd_edit, cmd_graph, cmd_init, cmd_tidy, cmd_vendor, cmd_verify, cmd_why],
}
