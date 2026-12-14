// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/runtime-lldb_test.go
module runtime_test

import internal.testenv
import os
import os.exec
import path.filepath
import runtime
import strings
import testing
import unsafe as _

//go:linkname lldb_path runtime.lldbPath
let mutable lldb_path: string

//go:linkname check_lldb_python runtime.checkLldbPython
function check_lldb_python(mutable t: &testing::T) {
    let mutable cmd = exec::command("lldb", "-P")
    let (mutable out, mutable err) = cmd.combined_output()
    if err != nil {
        t.skipf("skipping due to issue running lldb: %v\n%s", err, out)
    }
    lldb_path = strings::trim_space(out as string)
    cmd = exec::command("/usr/bin/python2.7", "-c", "import sys;sys.path.append(sys.argv[1]);import lldb; print('go lldb python support')", lldb_path)
    (out, err) = cmd.combined_output()
    if err != nil {
        t.skipf("skipping due to issue running python: %v\n%s", err, out)
    }
    if out as string != "go lldb python support\n" {
        t.skipf("skipping due to lack of python lldb support: %s", out)
    }
    if runtime::GOOS == "darwin" {
        cmd = exec::command("/usr/sbin/DevToolsSecurity", "-status")
        (out, err) = cmd.combined_output()
        if err != nil {
            t.skipf("DevToolsSecurity failed: %v", err)
        } else if not strings::contains(out as string, "enabled") {
            t.skip(out as string)
        }
        cmd = exec::command("/usr/bin/groups")
        (out, err) = cmd.combined_output()
        if err != nil {
            t.skipf("groups failed: %v", err)
        } else if not strings::contains(out as string, "_developer") {
            t.skip("Not in _developer group")
        }
    }
}

const LLDB_HELLO_SOURCE = "\npackage main\nimport \"fmt\"\nfunc main() {\n\tmapvar := make(map[string]string,5)\n\tmapvar[\"abc\"] = \"def\"\n\tmapvar[\"ghi\"] = \"jkl\"\n\tintvar := 42\n\tptrvar := &intvar\n\tfmt.Println(\"hi\") // line 10\n\t_ = ptrvar\n}\n"

const LLDB_SCRIPT_SOURCE = "\nimport sys\nsys.path.append(sys.argv[1])\nimport lldb\nimport os\n\nTIMEOUT_SECS = 5\n\ndebugger = lldb.SBDebugger.Create()\ndebugger.SetAsync(True)\ntarget = debugger.CreateTargetWithFileAndArch(\"a.exe\", None)\nif target:\n  print \"Created target\"\n  main_bp = target.BreakpointCreateByLocation(\"main.go\", 10)\n  if main_bp:\n    print \"Created breakpoint\"\n  process = target.LaunchSimple(None, None, os.getcwd())\n  if process:\n    print \"Process launched\"\n    listener = debugger.GetListener()\n    process.broadcaster.AddListener(listener, lldb.SBProcess.eBroadcastBitStateChanged)\n    while True:\n      event = lldb.SBEvent()\n      if listener.WaitForEvent(TIMEOUT_SECS, event):\n        if lldb.SBProcess.GetRestartedFromEvent(event):\n          continue\n        state = process.GetState()\n        if state in [lldb.eStateUnloaded, lldb.eStateLaunching, lldb.eStateRunning]:\n          continue\n      else:\n        print \"Timeout launching\"\n      break\n    if state == lldb.eStateStopped:\n      for t in process.threads:\n        if t.GetStopReason() == lldb.eStopReasonBreakpoint:\n          print \"Hit breakpoint\"\n          frame = t.GetFrameAtIndex(0)\n          if frame:\n            if frame.line_entry:\n              print \"Stopped at %s:%d\" % (frame.line_entry.file.basename, frame.line_entry.line)\n            if frame.function:\n              print \"Stopped in %s\" % (frame.function.name,)\n            var = frame.FindVariable('intvar')\n            if var:\n              print \"intvar = %s\" % (var.GetValue(),)\n            else:\n              print \"no intvar\"\n    else:\n      print \"Process state\", state\n    process.Destroy()\nelse:\n  print \"Failed to create target a.exe\"\n\nlldb.SBDebugger.Destroy(debugger)\nsys.exit()\n"

const EXPECTED_LLDB_OUTPUT = "Created target\nCreated breakpoint\nProcess launched\nHit breakpoint\nStopped at main.go:10\nStopped in main.main\nintvar = 42\n"

//go:linkname test_lldb_python runtime.TestLldbPython
export function test_lldb_python(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::skip_flaky(t, 31188)
    check_lldb_python(t)
    let dir = t.temp_dir()
    let mutable src = filepath::join(dir, "main.go")
    let mutable err = os::write_file(src, LLDB_HELLO_SOURCE as [byte], 0o644)
    if err != nil {
        t.fatalf("failed to create src file: %v", err)
    }
    let mod = filepath::join(dir, "go.mod")
    err = os::write_file(mod, "module lldbtest" as [byte], 0o644)
    if err != nil {
        t.fatalf("failed to create mod file: %v", err)
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-gcflags=all=-N -l", "-ldflags=-compressdwarf=false", "-o", "a.exe")
    cmd.dir = dir
    cmd.env = os::environ().appending("GOPATH=")
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        t.fatalf("building source %v\n%s", err, out)
    }
    src = filepath::join(dir, "script.py")
    err = os::write_file(src, LLDB_SCRIPT_SOURCE as [byte], 0o755)
    if err != nil {
        t.fatalf("failed to create script: %v", err)
    }
    cmd = exec::command("/usr/bin/python2.7", "script.py", lldb_path)
    cmd.dir = dir
    let (got, _) = cmd.combined_output()
    if got as string != EXPECTED_LLDB_OUTPUT {
        if strings::contains(got as string, "Timeout launching") {
            t.skip("Timeout launching")
        }
        t.fatalf("Unexpected lldb output:\n%s", got)
    }
}
