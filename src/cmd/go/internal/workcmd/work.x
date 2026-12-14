// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package workcmd implements the “go work” command.

// Translated from go1.27.5 src/cmd/go/internal/workcmd/work.go
module workcmd

import cmd.go.internal.base

export let cmd_work = &base::Command {
    usage_line: "go work",
    short: "workspace maintenance",
    long: "Work provides access to operations on workspaces.\n\nNote that support for workspaces is built into many other commands, not\njust 'go work'.\n\nSee 'go help modules' for information about Go's module system of which\nworkspaces are a part.\n\nSee https://go.dev/ref/mod#workspaces for an in-depth reference on\nworkspaces.\n\nSee https://go.dev/doc/tutorial/workspaces for an introductory\ntutorial on workspaces.\n\nA workspace is specified by a go.work file that specifies a set of\nmodule directories with the \"use\" directive. These modules are used as\nroot modules by the go command for builds and related operations.  A\nworkspace that does not specify modules to be used cannot be used to do\nbuilds from local modules.\n\ngo.work files are line-oriented. Each line holds a single directive,\nmade up of a keyword followed by arguments. For example:\n\n\tgo 1.18\n\n\tuse ../foo/bar\n\tuse ./baz\n\n\treplace example.com/foo v1.2.3 => example.com/bar v1.4.5\n\nThe leading keyword can be factored out of adjacent lines to create a block,\nlike in Go imports.\n\n\tuse (\n\t  ../foo/bar\n\t  ./baz\n\t)\n\nThe use directive specifies a module to be included in the workspace's\nset of main modules. The argument to the use directive is the directory\ncontaining the module's go.mod file. The go command does not resolve\nsymbolic links when matching use paths to module directories, so a\nsymlink to a directory is not interchangeable with its target.\n\nThe go directive specifies the version of Go the file was written at. It\nis possible there may be future changes in the semantics of workspaces\nthat could be controlled by this version, but for now the version\nspecified has no effect.\n\nThe replace directive has the same syntax as the replace directive in a\ngo.mod file and takes precedence over replaces in go.mod files.  It is\nprimarily intended to override conflicting replaces in different workspace\nmodules.\n\nTo determine whether the go command is operating in workspace mode, use\nthe \"go env GOWORK\" command. This will specify the workspace file being\nused.\n",
    commands: [cmd_edit, cmd_init, cmd_sync, cmd_use, cmd_vendor],
}
