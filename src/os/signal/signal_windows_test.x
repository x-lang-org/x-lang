// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/os/signal/signal_windows_test.x
module signal

import bufio
import fmt
import internal.testenv
import os
import path.filepath
import strings
import syscall
import testing
import unsafe as _

//x:linkname send_ctrl_break os/signal.sendCtrlBreak
function send_ctrl_break(pid: integer) -> Error {
    let (mutable d, mutable e) = syscall::load_dll("kernel32.dll")
    if e != nil {
        return fmt::errorf("LoadDLL: %v\n", e)
    }
    let (mutable p, _re_0_1) = d.find_proc("GenerateConsoleCtrlEvent")
    e = _re_0_1
    if e != nil {
        return fmt::errorf("FindProc: %v\n", e)
    }
    let (r, _, _re_1_2) = p.call(syscall::CTRL_BREAK_EVENT, pid as uintptr)
    e = _re_1_2
    if r == 0 {
        return fmt::errorf("GenerateConsoleCtrlEvent: %v\n", e)
    }
    return nil
}

//x:linkname test_ctrl_break os/signal.TestCtrlBreak
export function test_ctrl_break(mutable t: &testing::T) {
    // create source file
    const SOURCE = "module main\n\nimport fmt\nimport log\nimport os\nimport os.signal\nimport time\n\nfunction main() {\n    let c = Channel<os::Signal>::new(10)\n    signal::notify(c)\n    fmt::println(\"ready\")\n    wait race {\n        let s = c.receive() => {\n            if s != os::interrupt {\n                log::fatalf(\"Wrong signal received: got %q, want %q\\n\", s, os::interrupt)\n            }\n        }\n        time::after(3 * time::SECOND).receive() => {\n            log::fatalf(\"Timeout waiting for Ctrl+Break\\n\")\n        }\n    }\n}\n"
    let tmp = t.temp_dir()
    let name = filepath::join(tmp, "ctrlbreak")
    let src = name + ".x"
    let (mutable f, mutable err) = os::create(src)
    if err != nil {
        t.fatalf("Failed to create %v: %v", src, err)
    }
    defer f.close()
    f.write(SOURCE as [byte])
    let exe = name + ".exe"
    defer os::remove(exe)
    let (o, _re_2_1) = testenv::command(t, testenv::go_tool_path(t), "build", "-o", exe, src).combined_output()
    err = _re_2_1
    if err != nil {
        t.fatalf("Failed to compile: %v\n%v", err, o as string)
    }
    let mutable cmd = testenv::command(t, exe)
    let mutable buf = strings::Builder {}
    cmd.stderr = &buf
    let (stdout, _re_3_1) = cmd.stdout_pipe()
    err = _re_3_1
    if err != nil {
        t.fatalf("StdoutPipe failed: %v", err)
    }
    cmd.sys_proc_attr = &syscall::SysProcAttr { creation_flags: syscall::CREATE_NEW_PROCESS_GROUP }
    err = cmd.start()
    if err != nil {
        t.fatalf("Start failed: %v", err)
    }
    let mutable out_reader = bufio::new_reader(stdout)
    let err_ch = Channel<Error>::new(1)
    concurrently { function() {
        {
            let (line, err) = out_reader.read_string('\n')
            if err != nil {
                err_ch.send(fmt::errorf("could not read stdout: %v", err))
            } else if strings::trim_space(line) != "ready" {
                err_ch.send(fmt::errorf("unexpected message: %v", line))
            } else {
                err_ch.send(send_ctrl_break(cmd.process.pid))
            }
        }
    }() }
    {
        let err = err_ch.receive()
        if err != nil {
            t.fatal(err)
        }
    }
    err = cmd.wait()
    if err != nil {
        t.fatalf("Program exited with error: %v\n%v", err, buf.string())
    }
}
