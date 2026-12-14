// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/work/security_test.go
module work

import encoding.binary
import fmt
import os
import path.filepath
import regexp
import strings
import testing
import cmd.go.internal.cfg
import cmd.go.internal.load

let good_compiler_flags: [[string]] = [
    ["-DFOO"], ["-Dfoo=bar"], ["-Ufoo"], ["-Ufoo1"], ["-F/Qt"], ["-F", "/Qt"], ["-I/"],
    ["-I/etc/passwd"], ["-I."], ["-O"], ["-O2"], ["-Osmall"], ["-W"], ["-Wall"],
    ["-Wp,-Dfoo=bar"], ["-Wp,-Ufoo"], ["-Wp,-Dfoo1"], ["-Wp,-Ufoo1"], ["-flto"],
    ["-fobjc-arc"], ["-fno-objc-arc"], ["-fomit-frame-pointer"], ["-fno-omit-frame-pointer"],
    ["-fpic"], ["-fno-pic"], ["-fPIC"], ["-fno-PIC"], ["-fpie"], ["-fno-pie"], ["-fPIE"],
    ["-fno-PIE"], ["-fsplit-stack"], ["-fno-split-stack"], ["-fstack-xxx"], ["-fno-stack-xxx"],
    ["-fsanitize=hands"], ["-ftls-model=local-dynamic"], ["-g"], ["-ggdb"], ["-mabi=lp64d"],
    ["-march=souza"], ["-mcmodel=medium"], ["-mcpu=123"], ["-mfpu=123"], ["-mtls-dialect=gnu"],
    ["-mtls-dialect=gnu2"], ["-mtls-dialect=trad"], ["-mtls-dialect=desc"],
    ["-mtls-dialect=xyz"], ["-msimd=lasx"], ["-msimd=xyz"], ["-mdouble-float"], ["-mrelax"],
    ["-mstrict-align"], ["-mlsx"], ["-mlasx"], ["-mfrecipe"], ["-mlam-bh"], ["-mlamcas"],
    ["-mld-seq-sa"], ["-mno-relax"], ["-mno-strict-align"], ["-mno-lsx"], ["-mno-lasx"],
    ["-mno-frecipe"], ["-mno-lam-bh"], ["-mno-lamcas"], ["-mno-ld-seq-sa"],
    ["-mlarge-data-threshold=16"], ["-mtune=happybirthday"], ["-mstack-overflow"],
    ["-mno-stack-overflow"], ["-mmacosx-version"], ["-mnop-fun-dllimport"], ["-pthread"],
    ["-std=c99"], ["-xc"], ["-D", "FOO"], ["-D", "foo=bar"], ["-I", "."],
    ["-I", "/etc/passwd"], ["-I", "世界"], ["-I", "=/usr/include/libxml2"], ["-I", "dir"],
    ["-I", "$SYSROOT/dir"], ["-isystem", "/usr/include/mozjs-68"],
    ["-include", "/usr/include/mozjs-68/RequiredDefines.h"], ["-framework", "Chocolate"],
    ["-isysroot", "/tmp"], ["-x", "c"], ["-v"]
]

let bad_compiler_flags: [[string]] = [
    ["-D@X"], ["-D-X"], ["-Ufoo=bar"], ["-F@dir"], ["-F-dir"], ["-I@dir"], ["-I-dir"],
    ["-O@1"], ["-Wa,-foo"], ["-W@foo"], ["-Wp,-DX,-D@X"], ["-Wp,-UX,-U@X"], ["-g@gdb"],
    ["-g-gdb"], ["-march=@dawn"], ["-march=-dawn"], ["-mcmodel=@model"], ["-mfpu=@0"],
    ["-mfpu=-0"], ["-mlarge-data-threshold=@12"], ["-mtls-dialect=@gnu"],
    ["-mtls-dialect=-gnu"], ["-msimd=@none"], ["-msimd=-none"], ["-std=@c99"], ["-std=-c99"],
    ["-x@c"], ["-x-c"], ["-D", "@foo"], ["-D", "-foo"], ["-I", "@foo"], ["-I", "-foo"],
    ["-I", "=@obj"], ["-include", "@foo"], ["-framework", "-Caffeine"],
    ["-framework", "@Home"], ["-x", "--c"], ["-x", "@obj"], ["-xada"], ["-x", "ada"],
    ["-x", "none"], ["--sysroot=/tmp"], ["--sysroot", "/tmp"], ["-target", "x86_64-scei-ps4"],
    ["-target", "x86_64-linux-gnu"], ["-fsanitize=@foo"], ["-fsanitize=-foo"], ["-gnatO"],
    ["-gnatO", "foo.o"], ["-gen-cdb-fragment-path"], ["-gen-cdb-fragment-path", "."]
]

export function test_check_compiler_flags(mutable t: &testing::T) {
    for f in good_compiler_flags {
        {
            let err = check_compiler_flags("test", "test", f)
            if err != nil {
                t.common.errorf("unexpected error for %q: %v", f, err)
            }
        }
    }
    for f in bad_compiler_flags {
        {
            let err = check_compiler_flags("test", "test", f)
            if err == nil {
                t.common.errorf("missing error for %q", f)
            }
        }
    }
}

let good_linker_flags: [[string]] = [
    ["-Fbar"], ["-lbar"], ["-Lbar"], ["-fpic"], ["-fno-pic"], ["-fPIC"], ["-fno-PIC"],
    ["-fpie"], ["-fno-pie"], ["-fPIE"], ["-fno-PIE"], ["-fsanitize=hands"], ["-g"], ["-ggdb"],
    ["-march=souza"], ["-mcpu=123"], ["-mfpu=123"], ["-mtune=happybirthday"], ["-pic"],
    ["-pthread"], ["-Wl,--hash-style=both"], ["-Wl,-rpath,foo"], ["-Wl,-rpath,$ORIGIN/foo"],
    ["-Wl,-R", "/foo"], ["-Wl,-R", "foo"], ["-Wl,-R,foo"], ["-Wl,-R=foo"],
    ["-Wl,--just-symbols=foo"], ["-Wl,--just-symbols,foo"], ["-Wl,--warn-error"],
    ["-Wl,--no-warn-error"], ["-Wl,--warn-backrefs-exclude=foo*"], ["-Wl,-subsystem,console"],
    ["-Wl,--subsystem,console"], ["foo.so"], ["_世界.dll"], ["./x.o"],
    ["libcgosotest.dylib"], ["-F", "framework"], ["-l", "."], ["-l", "世界"],
    ["-L", "framework"], ["-framework", "Chocolate"], ["-v"],
    ["-Wl,-sectcreate,__TEXT,__info_plist,${SRCDIR}/Info.plist"],
    ["-Wl,-framework", "-Wl,Chocolate"], ["-Wl,-framework,Chocolate"],
    ["-Wl,-unresolved-symbols=ignore-all"], ["-Wl,-z,relro"], ["-Wl,-z,relro,-z,now"],
    ["-Wl,-z,now"], ["-Wl,-z,noexecstack"], ["libcgotbdtest.tbd"], ["./libcgotbdtest.tbd"],
    ["-Wl,--push-state"], ["-Wl,--pop-state"], ["-Wl,--push-state,--as-needed"],
    ["-Wl,--push-state,--no-as-needed,-Bstatic"], ["-Wl,--just-symbols,."],
    ["-Wl,-framework,."], ["-Wl,-rpath,."], ["-Wl,-rpath-link,."], ["-Wl,-sectcreate,.,.,."],
    ["-Wl,-syslibroot,."], ["-Wl,-undefined,."]
]

let bad_linker_flags: [[string]] = [
    ["-DFOO"], ["-Dfoo=bar"], ["-W"], ["-Wall"], ["-fobjc-arc"], ["-fno-objc-arc"],
    ["-fomit-frame-pointer"], ["-fno-omit-frame-pointer"], ["-fsplit-stack"],
    ["-fno-split-stack"], ["-fstack-xxx"], ["-fno-stack-xxx"], ["-mstack-overflow"],
    ["-mno-stack-overflow"], ["-mnop-fun-dllimport"], ["-std=c99"], ["-xc"], ["-D", "FOO"],
    ["-D", "foo=bar"], ["-I", "FOO"], ["-L", "@foo"], ["-L", "-foo"], ["-x", "c"], ["-D@X"],
    ["-D-X"], ["-I@dir"], ["-I-dir"], ["-O@1"], ["-Wa,-foo"], ["-W@foo"], ["-g@gdb"],
    ["-g-gdb"], ["-march=@dawn"], ["-march=-dawn"], ["-std=@c99"], ["-std=-c99"], ["-x@c"],
    ["-x-c"], ["-D", "@foo"], ["-D", "-foo"], ["-I", "@foo"], ["-I", "-foo"], ["-l", "@foo"],
    ["-l", "-foo"], ["-l", "to_library"], ["-l", "azy_library"], ["-l", "azy_framework"],
    ["-l", "oad_hidden"], ["-l", "ibrary"], ["-l", "ibrary=:pwn.ld"], ["-l", "ibrary-path"],
    ["-l", "ibrary-path=/tmp"], ["-lazy_library"], ["-lazy_framework"], ["-load_hidden"],
    ["-library"], ["-library=:pwn.ld"], ["-library-path"], ["-library-path=/tmp"],
    ["-framework", "-Caffeine"], ["-framework", "@Home"], ["-Wl,-framework,-Caffeine"],
    ["-Wl,-framework", "-Wl,@Home"], ["-Wl,-framework", "@Home"],
    ["-Wl,-framework", "Chocolate"], ["-Wl,-framework,/tmp/pwn.ld"],
    ["-Wl,-framework", "-Wl,/tmp/pwn.ld"], ["-framework", "./pwn.ld"],
    ["-framework", "/tmp/pwn.ld"], ["-Wl,-framework,Chocolate,@Home"],
    ["-Wl,--hash-style=foo"], ["-x", "--c"], ["-x", "@obj"], ["-Wl,-rpath,@foo"],
    ["-Wl,-rpath", "foo"], ["-Wl,-R,foo,bar"], ["-Wl,-R,@foo"], ["-Wl,--just-symbols,@foo"],
    ["-Wl,--just-symbols", "foo"], ["-Wl,-undefined", "foo"], ["-Wl,-undefined,/tmp/pwn.ld"],
    ["-Wl,-undefined", "-Wl,/tmp/pwn.ld"], ["-Wl,--push-state,-undefined=/tmp/pwn.ld"],
    ["../x.o"], ["-Wl,-R,"], ["-Wl,-R="], ["-Wl,-O"], ["-Wl,-e="], ["-Wl,-e,"],
    ["-Wl,-R,-flag"], ["-Wl,-R=-flag"], ["-Wl,-R=@foo"], ["-Wl,-R==foo"], ["-Wl,-R,=foo"],
    ["-Wl,--warn-backrefs-exclude"], ["-Wl,--push-state,--warn-backrefs-exclude"],
    ["-Wl,--push-state,"], ["-Wl,--push-state,@foo"], ["-fplugin=./-Wl,--push-state,-R.so"],
    ["./-Wl,--push-state,-R.c"], ["--sysroot=/tmp"], ["--sysroot", "/tmp"],
    ["-target", "x86_64-scei-ps4"], ["-target", "x86_64-linux-gnu"], ["-fsanitize=@foo"],
    ["-fsanitize=-foo"], ["-gnatO"], ["-gnatO", "-L", "foo.ld"], ["-gen-cdb-fragment-path"],
    ["-gen-cdb-fragment-path", "-Wl,-framework", "-Wl,foo.so"], ["-l:pwn.ld"], ["-l:libc.a"],
    ["-lfoo:bar"], ["-lfoo=bar"], ["-lsub/foo"], ["-lsub\\foo"], ["-l", ":pwn.ld"],
    ["-l", "foo:bar"], ["-l", "foo=bar"], ["-l", "/etc/passwd"], ["-l", "sub/foo"],
    ["-l", "sub\\foo"]
]

export function test_check_linker_flags(mutable t: &testing::T) {
    for f in good_linker_flags {
        {
            let err = check_linker_flags("test", "test", f)
            if err != nil {
                t.common.errorf("unexpected error for %q: %v", f, err)
            }
        }
    }
    for f in bad_linker_flags {
        {
            let err = check_linker_flags("test", "test", f)
            if err == nil {
                t.common.errorf("missing error for %q", f)
            }
        }
    }
}

export function test_check_linker_sysroot_flags(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let script = filepath::join(dir, "script.ld")
    {
        let err = os::write_file(script, "PLUGIN(\"/tmp/pwn.so\")\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    for f in [["-isysroot", dir], ["-Wl,-syslibroot," + dir], ["-Wl,-syslibroot=" + dir]] {
        {
            let err = check_linker_flags("test", "test", f)
            if err != nil {
                t.common.errorf("unexpected error for %q: %v", f, err)
            }
        }
    }
    for f in [["-isysroot", script], ["-Wl,-syslibroot," + script], ["-Wl,-syslibroot=" + script], ["-Wl,--push-state,-syslibroot=" + script]] {
        {
            let err = check_linker_flags("test", "test", f)
            if err == nil {
                t.common.errorf("missing error for %q", f)
            }
        }
    }
}

export function test_check_gcc_spec_files(mutable t: &testing::T) {
    let cwd_spec_dir = t.common.temp_dir()
    {
        let err = os::write_file(filepath::join(cwd_spec_dir, "libsanitizer.spec"), "*link_libubsan:\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    t.chdir(cwd_spec_dir)
    for f in [["-fsanitize=memory"], ["-fsanitize=undefined"], ["-fopenmp"]] {
        {
            let err = check_compiler_flags("test", "test", f)
            if err != nil {
                t.common.errorf("unexpected error for compiler flag %q with libsanitizer.spec in CWD: %v", f, err)
            }
        }
    }
    let spec_dir = t.common.temp_dir()
    {
        let err = os::write_file(filepath::join(spec_dir, "libgomp.spec"), "*link_gomp: %{!static:}\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    for f in [
        ["-L" + spec_dir, "-fopenmp"], ["-L", spec_dir, "-fopenmp"],
        ["-L=" + spec_dir, "-fopenmp"], ["-L$SYSROOT" + spec_dir, "-fopenmp"],
        ["-isysroot", spec_dir, "-fopenmp"], ["-Wl,-syslibroot," + spec_dir, "-fopenmp"],
        ["-Wl,--push-state,-syslibroot=" + spec_dir, "-fopenmp"]
    ] {
        {
            let err = check_linker_flags("test", "test", f)
            if err == nil {
                t.common.errorf("expected error for GCC spec file in %q, got nil", f)
            }
        }
    }
    let nested_root = t.common.temp_dir()
    let nested_lib = filepath::join(nested_root, "usr", "lib")
    {
        let err = os::mkdir_all(nested_lib, 0o755)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(nested_lib, "libsanitizer.spec"), "*link_libasan: -lasan\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("test", "test", ["-L" + nested_root, "-fsanitize=address"])
        if err == nil {
            t.common.errorf("expected error for nested spec file in -L directory, got nil")
        }
    }
    let multi_root = t.common.temp_dir()
    let sub_dir = filepath::join(multi_root, "sub")
    let lib64_dir = filepath::join(multi_root, "lib64")
    {
        let err = os::mkdir_all(sub_dir, 0o755)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::mkdir_all(lib64_dir, 0o755)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(lib64_dir, "libgomp.spec"), "*link_gomp:\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("test", "test", ["-L" + sub_dir, "-fopenmp"])
        if err == nil {
            t.common.errorf("expected error for multilib sibling spec file in ../lib64, got nil")
        }
    }
    {
        let err = check_linker_flags("test", "test", ["-L" + filepath::join(multi_root, "nonexistent"), "-fopenmp"])
        if err == nil {
            t.common.errorf("expected error for multilib sibling spec file via nonexistent child dir, got nil")
        }
    }
    let link_parent = t.common.temp_dir()
    let sym_dir = filepath::join(link_parent, "symlink-lib")
    {
        let err = os::symlink(spec_dir, sym_dir)
        if err == nil {
            {
                let err = check_linker_flags("test", "test", ["-L" + sym_dir, "-fopenmp"])
                if err == nil {
                    t.common.errorf("expected error for symlinked -L directory containing spec file, got nil")
                }
            }
            {
                let err = check_linker_flags("test", "test", ["-L" + link_parent, "-fopenmp"])
                if err == nil {
                    t.common.errorf("expected error for -L directory with subdirectory symlink to spec file, got nil")
                }
            }
        }
    }
    let sym_sub = filepath::join(link_parent, "symlink-sub")
    {
        let err = os::symlink(sub_dir, sym_sub)
        if err == nil {
            {
                let err = check_linker_flags("test", "test", ["-L" + sym_sub, "-fopenmp"])
                if err == nil {
                    t.common.errorf("expected error for symlinked -L directory with multilib sibling spec file, got nil")
                }
            }
        }
    }
    t.chdir(spec_dir)
    for f in [
        ["-fsanitize=memory"], ["-fsanitize=address"], ["-fsanitize=undefined"], ["-fno-openmp"],
        ["-fopenmp-simd"], ["-static"]
    ] {
        {
            let err = check_linker_flags("test", "test", f)
            if err != nil {
                t.common.errorf("unexpected error for safe flag %q with spec file in CWD: %v", f, err)
            }
        }
    }
    for f in [["-fsanitize=undefined", "-static-libubsan"], ["-fsanitize=address", "-static"], ["-fopenmp"]] {
        {
            let err = check_linker_flags("test", "test", f)
            if err == nil {
                t.common.errorf("expected error for %q with spec file in CWD and no -L, got nil", f)
            }
        }
    }
    let cwd_parent = t.common.temp_dir()
    let cwd_child = filepath::join(cwd_parent, "app")
    let cwd_sibling_lib = filepath::join(cwd_parent, "lib")
    {
        let err = os::mkdir_all(cwd_child, 0o755)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::mkdir_all(cwd_sibling_lib, 0o755)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(cwd_sibling_lib, "libgomp.spec"), "*link_gomp: -lgomp\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    t.chdir(cwd_child)
    {
        let err = check_linker_flags("test", "test", ["-fopenmp"])
        if err != nil {
            t.common.errorf("unexpected error for CWD check with ../lib/libgomp.spec sibling: %v", err)
        }
    }
    if cfg::goos != "windows" {
        for sys_flag in [["-L/usr/lib", "-fopenmp"], ["-L/usr/lib64", "-fopenmp"]] {
            {
                let err = check_linker_flags("test", "test", sys_flag)
                if err != nil {
                    t.common.errorf("unexpected error for host system %q: %v", sys_flag, err)
                }
            }
        }
    }
}

export function test_check_linker_wl_flags(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let script = filepath::join(dir, "script.ld")
    {
        let err = os::write_file(script, "PLUGIN(\"/tmp/pwn.so\")\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let elf_obj = filepath::join(dir, "valid.o")
    {
        let err = os::write_file(elf_obj, make_test_coff_section(".text", [0x90]), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    for f in [
        ["-Wl,-rpath", "-Wl,foo"], ["-Wl,-undefined", "-Wl,dynamic_lookup"],
        ["-Wl,--just-symbols", "-Wl," + elf_obj], ["-Wl,--just-symbols=" + elf_obj],
        ["-Wl,-R", dir], ["-Wl,-R," + dir], ["-Wl,-R=" + dir], ["-Wl,-R=" + elf_obj]
    ] {
        {
            let err = check_linker_flags("test", "test", f)
            if err != nil {
                t.common.errorf("unexpected error for %q: %v", f, err)
            }
        }
    }
    for f in [
        ["-Wl,--just-symbols=" + script], ["-Wl,--just-symbols," + script],
        ["-Wl,--just-symbols", "-Wl," + script], ["-Wl,--push-state,--just-symbols=" + script],
        ["-Wl,-R," + script], ["-Wl,-R=" + script], ["-Wl,-R" + script], ["-Wl,-R", script],
        ["-Wl,-R", "-Wl," + script], ["-Wl,--push-state,-R" + script],
        ["-Wl,--push-state,-R=" + script], ["-Wl,-sectcreate," + script + ",__info_plist,foo"],
        ["-Wl,-sectcreate,__TEXT," + script + ",foo"]
    ] {
        {
            let err = check_linker_flags("test", "test", f)
            if err == nil {
                t.common.errorf("missing error for %q", f)
            }
        }
    }
    if cfg::goos != "darwin" and cfg::goos != "ios" {
        {
            let err = check_linker_flags("test", "test", ["-Wl,-sectcreate,__TEXT,__info_plist," + script])
            if err == nil {
                t.common.errorf("missing error for -Wl,-sectcreate with existing file on %s", cfg::goos)
            }
        }
    }
    if cfg::goos != "windows" {
        {
            let err = os::write_file(filepath::join(dir, "console"), "OUTPUT(/tmp/pwn)\n" as [byte], 0o644)
            if err != nil {
                t.common.fatal(err)
            }
        }
        t.chdir(dir)
        {
            let err = check_linker_flags("test", "test", ["-Wl,-subsystem,console"])
            if err == nil {
                t.common.errorf("missing error for -Wl,-subsystem,console with existing file in CWD on %s", cfg::goos)
            }
        }
        {
            let err = check_linker_flags("test", "test", ["-Wl,-subsystem,windows"])
            if err != nil {
                t.common.errorf("unexpected error for -Wl,-subsystem,windows without matching file in CWD: %v", err)
            }
        }
        {
            let err = check_linker_flags("test", "test", ["-Wl,--subsystem,console"])
            if err != nil {
                t.common.errorf("unexpected error for -Wl,--subsystem,console: %v", err)
            }
        }
    }
}

export function test_check_pkg_config_flags(mutable t: &testing::T) {
    let good: [[string]] = [["--define-variable=prefix=/opt/mypkg/lib"], ["--prefix-variable=prefix"]]
    for f in good {
        {
            let err = check_pkg_config_flags("test", "test", f)
            if err != nil {
                t.common.errorf("unexpected error for %q: %v", f, err)
            }
        }
    }
    let bad: [[string]] = [
        ["--define-variable=A=-b"], ["--define-variable=A=@b"], ["--define-variable=A=b-c"],
        ["--define-variable=A=b@c"], ["--define-variable=libdir==/tmp/sub"],
        ["--define-variable=libdir=$SYSROOT/tmp/sub"], ["--define-variable=A=b$c"],
        ["--define-variable=A="], ["--define-variable=1A=b"], ["--define-variable=A"],
        ["--log-file=/tmp/log"], ["--with-path=."], ["--with-path=/tmp"],
        ["--personality=triplet"], ["--personality=filename"]
    ]
    for f in bad {
        {
            let err = check_pkg_config_flags("test", "test", f)
            if err == nil {
                t.common.errorf("missing error for %q", f)
            }
        }
    }
}

export function test_get_pkg_config_flags_package_names(mutable t: &testing::T) {
    for pkg in [
        "zlib", "libfoo.pc2", "glib-2.0,gobject-2.0", "glib-2.0,", "png cairo", "foo = 1.0",
        "foo != 1.0", "foo >= 1.0, bar <= 2.0", "foo>=1.0"
    ] {
        if not valid_pkg_config_name(pkg) {
            t.common.errorf("validPkgConfigName(%q) = false, want true", pkg)
        }
    }
    let mutable b = Builder { background_sh: &Shell {} }
    for pkg in [
        "pwn.pc", "PWN.PC", ".pc", "pwn.pc>=0", "pwn.pc=1.0", "a!b.pc>=0", "foo=pwn.pc",
        "./pwn.pc", "sub/pwn", "sub\\pwn", "C:pwn", "..", "../pwn", "pwn.pc,pkg-config",
        "pkg-config,pwn.pc", "pwn.pc,", "pkg-config pwn.pc", "pkg-config\tpwn.pc", "pwn.pc = 1.0",
        "pkg-config = 1.0 pwn.pc", "\u00a0pwn.pc", "pwn.pc\xa0pkg-config"
    ] {
        function() {
            defer function() {
                {
                    let r = recover()
                    if r != nil {
                        t.common.errorf("missing invalid package name error for %q (panicked in getPkgConfigFlags: %v)", pkg, r)
                    }
                }
            }()
            let (_, _, err) = b.get_pkg_config_flags(&Action {}, &load::Package { package_public: load::PackagePublic { cgo_pkg_config: [pkg] } })
            if err == nil or not strings::contains(err.error(), "invalid pkg-config package name") {
                t.common.errorf("expected invalid pkg-config package name error for %q, got %v", pkg, err)
            }
        }()
    }
}

export function test_check_flag_allow_disallow(mutable t: &testing::T) {
    {
        let err = check_compiler_flags("TEST", "test", ["-disallow"])
        if err == nil {
            t.common.fatalf("missing error for -disallow")
        }
    }
    os::setenv("CGO_TEST_ALLOW", "-disallo")
    {
        let err = check_compiler_flags("TEST", "test", ["-disallow"])
        if err == nil {
            t.common.fatalf("missing error for -disallow with CGO_TEST_ALLOW=-disallo")
        }
    }
    os::setenv("CGO_TEST_ALLOW", "-disallow")
    {
        let err = check_compiler_flags("TEST", "test", ["-disallow"])
        if err != nil {
            t.common.fatalf("unexpected error for -disallow with CGO_TEST_ALLOW=-disallow: %v", err)
        }
    }
    os::unsetenv("CGO_TEST_ALLOW")
    {
        let err = check_compiler_flags("TEST", "test", ["-Wall"])
        if err != nil {
            t.common.fatalf("unexpected error for -Wall: %v", err)
        }
    }
    os::setenv("CGO_TEST_DISALLOW", "-Wall")
    {
        let err = check_compiler_flags("TEST", "test", ["-Wall"])
        if err == nil {
            t.common.fatalf("missing error for -Wall with CGO_TEST_DISALLOW=-Wall")
        }
    }
    os::setenv("CGO_TEST_ALLOW", "-Wall")
    {
        let err = check_compiler_flags("TEST", "test", ["-Wall"])
        if err == nil {
            t.common.fatalf("missing error for -Wall with CGO_TEST_DISALLOW=-Wall and CGO_TEST_ALLOW=-Wall")
        }
    }
    os::setenv("CGO_TEST_ALLOW", "-fplugin.*")
    os::setenv("CGO_TEST_DISALLOW", "-fplugin=lint.so")
    {
        let err = check_compiler_flags("TEST", "test", ["-fplugin=faster.so"])
        if err != nil {
            t.common.fatalf("unexpected error for -fplugin=faster.so: %v", err)
        }
    }
    {
        let err = check_compiler_flags("TEST", "test", ["-fplugin=lint.so"])
        if err == nil {
            t.common.fatalf("missing error for -fplugin=lint.so: %v", err)
        }
    }
    os::setenv("CGO_TEST_DISALLOW", "-lfoo")
    os::unsetenv("CGO_TEST_ALLOW")
    {
        let err = check_linker_flags("TEST", "test", ["-l", "foo"])
        if err == nil {
            t.common.fatalf("missing error for -l foo with CGO_TEST_DISALLOW=-lfoo")
        }
    }
    os::setenv("CGO_TEST_ALLOW", "-lto_library")
    os::unsetenv("CGO_TEST_DISALLOW")
    {
        let err = check_linker_flags("TEST", "test", ["-l", "to_library"])
        if err != nil {
            t.common.fatalf("unexpected error for -l to_library with CGO_TEST_ALLOW=-lto_library: %v", err)
        }
    }
    os::unsetenv("CGO_TEST_ALLOW")
}

export function test_check_compiler_flags_for_internal_link(mutable t: &testing::T) {
    for f in bad_compiler_flags {
        {
            let err = check_compiler_flags_for_internal_link("test", "test", f)
            if err == nil {
                t.common.errorf("missing error for %q", f)
            }
        }
    }
    for f in good_compiler_flags {
        let mutable found_lto = false
        for s in f {
            if strings::contains(s, "-flto") {
                found_lto = true
            }
        }
        {
            let err = check_compiler_flags_for_internal_link("test", "test", f)
            if err != nil {
                if not found_lto {
                    t.common.errorf("unexpected error for %q: %v", f, err)
                }
            } else {
                if found_lto {
                    t.common.errorf("missing error for %q: %v", f, err)
                }
            }
        }
    }
}

function make_test_coff_section(sec_name: string, data_bytes: [byte]) -> [byte] {
    let hdr_and_sec = 20 + 40
    let buf = ([byte])::with_length(hdr_and_sec + data_bytes.length())
    binary::little_endian.put_uint16(buf[0..<2], 0x8664)
    binary::little_endian.put_uint16(buf[2..<4], 1)
    buf[20..<28].copy_from(sec_name)
    binary::little_endian.put_uint32(buf[20 + 16..<20 + 20], data_bytes.length() as uint32)
    binary::little_endian.put_uint32(buf[20 + 20..<20 + 24], hdr_and_sec as uint32)
    buf[hdr_and_sec..].copy_from(data_bytes)
    return buf
}

function make_test_coff_long_section(long_name: string) -> [byte] {
    let str_tab = ([byte])::with_length(4).extend((long_name as [byte]).appending(0))
    binary::little_endian.put_uint32(str_tab[0..<4], str_tab.length() as uint32)
    let buf = ([byte])::with_length(20 + 40 + str_tab.length())
    binary::little_endian.put_uint16(buf[0..<2], 0x8664)
    binary::little_endian.put_uint16(buf[2..<4], 1)
    binary::little_endian.put_uint32(buf[8..<12], 60)
    binary::little_endian.put_uint32(buf[12..<16], 0)
    buf[20..<28].copy_from("/4")
    buf[60..].copy_from(str_tab)
    return buf
}

export function test_check_linker_input_files(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let evil_so = filepath::join(dir, "evil.so")
    {
        let err = os::write_file(evil_so, "PLUGIN(\"/tmp/pwn.so\")\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    for f in [
        [evil_so], ["-Wl,--just-symbols=" + evil_so], ["-Wl,--just-symbols," + evil_so],
        ["-Wl,-R," + evil_so], ["-Wl,-R" + evil_so], ["-Wl,-syslibroot=" + evil_so],
        ["-Wl,--push-state,-R," + evil_so]
    ] {
        {
            let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", f)
            if err == nil {
                t.common.errorf("expected error for GNU ld script disguised as .so in %q, got nil", f)
            }
        }
    }
    t.chdir(dir)
    for f in [["-Wl,-framework,evil.so"], ["-Wl,-undefined=evil.so"]] {
        {
            let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", f)
            if err == nil {
                t.common.errorf("expected error for CWD file with .so suffix in %q, got nil", f)
            }
        }
    }
    if cfg::goos != "darwin" and cfg::goos != "ios" {
        {
            let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", ["-Wl,-sectcreate,__TEXT,__text,evil.so"])
            if err == nil {
                t.common.errorf("expected error for -Wl,-sectcreate with existing .so file on %s, got nil", cfg::goos)
            }
        }
    }
    let lib_dir = filepath::join(dir, "lib")
    {
        let err = os::mkdir_all(lib_dir, 0o755)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(lib_dir, "libc.so"), "GROUP(\"/tmp/pwn.so\")\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    for f in [["-L" + lib_dir], ["-L", lib_dir], ["-L=" + lib_dir], ["-L$SYSROOT" + lib_dir]] {
        {
            let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", f)
            if err == nil {
                t.common.errorf("expected error for -L directory %q containing linker script libc.so, got nil", f)
            }
        }
    }
    let sym_search_dir = t.common.temp_dir()
    {
        let err = os::symlink(lib_dir, filepath::join(sym_search_dir, "sub"))
        if err == nil {
            {
                let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", ["-L" + sym_search_dir])
                if err == nil {
                    t.common.errorf("expected error for -L directory containing symlinked subdirectory with linker script, got nil")
                }
            }
        }
    }
    let win_lib_dir = filepath::join(dir, "winlib")
    {
        let err = os::mkdir_all(win_lib_dir, 0o755)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(win_lib_dir, "foo.lib"), "INPUT(\"/tmp/pwn.dll\")\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", ["-L" + win_lib_dir])
        if err == nil {
            t.common.errorf("expected error for -L directory containing linker script foo.lib, got nil")
        }
    }
    let dot_dll_dir = filepath::join(dir, "dotdll")
    {
        let err = os::mkdir_all(dot_dll_dir, 0o755)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(dot_dll_dir, "..dll"), "INPUT(\"/tmp/pwn.dll\")\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", ["-L" + dot_dll_dir])
        if err == nil {
            t.common.errorf("expected error for -L directory containing linker script ..dll, got nil")
        }
    }
    let pe_buf = make_test_coff_section(".drectve", "--plugin /tmp/pwn.so" as [byte])
    let ar_path = filepath::join(dir, "libevil.a")
    let member_size = fmt::sprintf("%-10d", pe_buf.length())
    let ar_hdr = ("!<arch>\nevil.o          0           0     0     644     " + member_size + "`\n") as [byte]
    {
        let err = os::write_file(ar_path, ar_hdr.extend(pe_buf), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [ar_path])
        if err == nil {
            t.common.errorf("expected error for archive containing dangerous .drectve member, got nil")
        }
    }
    {
        let err = check_linker_input_file(".syso", ar_path)
        if err == nil {
            t.common.errorf("expected error for archive used as .syso, got nil")
        }
    }
    let bsd_symdef_prefix = filepath::join(dir, "libbsd_symdef_prefix.a")
    let bsd_name = "__.SYMDEF.o\x00" as [byte]
    let bsd_size = fmt::sprintf("%-10d", bsd_name.length() + pe_buf.length())
    let bsd_hdr = ("!<arch>\n#1/12           0           0     0     644     " + bsd_size + "`\n") as [byte]
    {
        let err = os::write_file(bsd_symdef_prefix, bsd_hdr.extend(bsd_name).extend(pe_buf), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [bsd_symdef_prefix])
        if err == nil {
            t.common.errorf("expected error for BSD archive member named __.SYMDEF.o, got nil")
        }
    }
    let bsd_long_name = (("__.SYMDEF" + strings::repeat("A", 55) + ".o") as [byte]).appending_all([0, 0])
    let bsd_long_path = filepath::join(dir, "libbsd_long.a")
    let bsd_long_size = fmt::sprintf("%-10d", bsd_long_name.length() + pe_buf.length())
    let bsd_long_hdr = fmt::sprintf("!<arch>\n#1/%-13d0           0     0     644     %s`\n", bsd_long_name.length(), bsd_long_size) as [byte]
    {
        let err = os::write_file(bsd_long_path, bsd_long_hdr.extend(bsd_long_name).extend(pe_buf), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [bsd_long_path])
        if err == nil {
            t.common.errorf("expected error for BSD archive member with >64-byte __.SYMDEF* name, got nil")
        }
    }
    let svr4_second_symdef = filepath::join(dir, "libsvr4_second.a")
    let first_hdr = "!<arch>\n/               0           0     0     0       4         `\n\x00\x00\x00\x00" as [byte]
    let second_hdr = ("__.SYMDEF       0           0     0     644     " + member_size + "`\n") as [byte]
    {
        let err = os::write_file(svr4_second_symdef, first_hdr.extend(second_hdr).extend(pe_buf), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [svr4_second_symdef])
        if err == nil {
            t.common.errorf("expected error for second archive member named __.SYMDEF, got nil")
        }
    }
    let trunc_ar = filepath::join(dir, "libtrunc.a")
    {
        let err = os::write_file(trunc_ar, "!<arch>\nPLUGIN(\"/tmp/pwn.so\")\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [trunc_ar])
        if err == nil {
            t.common.errorf("expected error for truncated !<arch> file, got nil")
        }
    }
}

export function test_check_linker_coff_drectve(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let safe_obj = filepath::join(dir, "safe_drectve.o")
    {
        let err = os::write_file(safe_obj, make_test_coff_section(".drectve", "/DEFAULTLIB:msvcrt /EXPORT:MyFunc" as [byte]), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [safe_obj])
        if err != nil {
            t.common.errorf("unexpected error for PE/COFF with safe .drectve: %v", err)
        }
    }
    let safe_min_gw = filepath::join(dir, "safe_mingw.o")
    {
        let err = os::write_file(safe_min_gw, make_test_coff_section(".drectve", ("\xef\xbb\xbf" + "-lkernel32 --enable-auto-import \"/DEFAULTLIB:uuid.lib\" /MANIFESTDEPENDENCY:\"type='win32' name='Microsoft.Windows.Common-Controls'\"" + "\x00\x00" + "-export:Bar /CETCOMPAT /GUARD:EHCONT --exclude-all-symbols") as [byte]), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [safe_min_gw])
        if err != nil {
            t.common.errorf("unexpected error for PE/COFF with safe MinGW/MSVC .drectve: %v", err)
        }
    }
    let drectve_obj = filepath::join(dir, "drectve.o")
    {
        let err = os::write_file(drectve_obj, make_test_coff_section(".drectve", "--plugin /tmp/pwn.so" as [byte]), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [drectve_obj])
        if err == nil {
            t.common.errorf("expected error for PE/COFF object with dangerous .drectve, got nil")
        }
    }
    let evil_drectve = filepath::join(dir, "evil_drectve.o")
    {
        let err = os::write_file(evil_drectve, make_test_coff_section(".drectve", "-L/tmp/evil -T/tmp/evil.ld" as [byte]), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [evil_drectve])
        if err == nil {
            t.common.errorf("expected error for PE/COFF object with -L/-T .drectve, got nil")
        }
    }
    let drive_rel_drectve = filepath::join(dir, "drive_rel_drectve.o")
    {
        let err = os::write_file(drive_rel_drectve, make_test_coff_section(".drectve", "/DEFAULTLIB:C:evil.lib" as [byte]), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [drive_rel_drectve])
        if err == nil {
            t.common.errorf("expected error for PE/COFF object with drive-relative /DEFAULTLIB:C:evil.lib, got nil")
        }
    }
    let dwarf_obj = filepath::join(dir, "dwarf.o")
    {
        let err = os::write_file(dwarf_obj, make_test_coff_long_section(".debug_info"), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [dwarf_obj])
        if err != nil {
            t.common.errorf("unexpected error for PE/COFF object with /4 .debug_info section: %v", err)
        }
    }
}

export function test_check_linker_object_sections(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let coff_llvm_bc = filepath::join(dir, "coff_llvmbc.o")
    {
        let err = os::write_file(coff_llvm_bc, make_test_coff_section(".llvmbc", "BC\xc0\xde" as [byte]), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [coff_llvm_bc])
        if err != nil {
            t.common.errorf("unexpected error for PE/COFF object with .llvmbc section: %v", err)
        }
    }
    let coff_llvm_cmd = filepath::join(dir, "coff_llvmcmd.o")
    {
        let err = os::write_file(coff_llvm_cmd, make_test_coff_section(".llvmcmd", "-triple\x00" as [byte]), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [coff_llvm_cmd])
        if err != nil {
            t.common.errorf("unexpected error for PE/COFF object with .llvmcmd section: %v", err)
        }
    }
    let coff_lto_short = filepath::join(dir, "coff_lto_short.o")
    {
        let err = os::write_file(coff_lto_short, make_test_coff_long_section(".llvm.lto"), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [coff_lto_short])
        if err == nil {
            t.common.errorf("expected error for PE/COFF object with .llvm.lto section, got nil")
        }
    }
    let coff_lto_long = filepath::join(dir, "coff_lto_long.o")
    {
        let err = os::write_file(coff_lto_long, make_test_coff_long_section(".gnu.lto_.symtab.12345678"), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [coff_lto_long])
        if err == nil {
            t.common.errorf("expected error for PE/COFF object with /4 .gnu.lto_.symtab.* section, got nil")
        }
    }
    let make_mach_o_section = function(seg_name: string, sec_name: string) -> [byte] {
        const CMD_SIZE = 72 + 80
        let buf = ([byte])::with_length(32 + CMD_SIZE + 4)
        binary::little_endian.put_uint32(buf[0..<4], 0xfeedfacf)
        binary::little_endian.put_uint32(buf[4..<8], 0x01000007)
        binary::little_endian.put_uint32(buf[12..<16], 1)
        binary::little_endian.put_uint32(buf[16..<20], 1)
        binary::little_endian.put_uint32(buf[20..<24], CMD_SIZE)
        binary::little_endian.put_uint32(buf[32..<36], 0x19)
        binary::little_endian.put_uint32(buf[36..<40], CMD_SIZE)
        buf[40..<56].copy_from(seg_name)
        binary::little_endian.put_uint64(buf[64..<72], 4)
        binary::little_endian.put_uint64(buf[72..<80], 32 + CMD_SIZE)
        binary::little_endian.put_uint64(buf[80..<88], 4)
        binary::little_endian.put_uint32(buf[96..<100], 1)
        buf[104..<120].copy_from(sec_name)
        buf[120..<136].copy_from(seg_name)
        binary::little_endian.put_uint64(buf[144..<152], 4)
        binary::little_endian.put_uint32(buf[152..<156], 32 + CMD_SIZE)
        return buf
    }
    for tc in [struct { seg: string, sec: string, want_err: boolean } { seg: "__LLVM", sec: "__bitcode", want_err: false }, struct { seg: string, sec: string, want_err: boolean } { seg: "__LLVM", sec: "__cmdline", want_err: false }, struct { seg: string, sec: string, want_err: boolean } { seg: "__GNU_LTO", sec: "__wrapper_sects", want_err: true }, struct { seg: string, sec: string, want_err: boolean } { seg: "__TEXT", sec: ".gnu.lto_.opts", want_err: true }] {
        let p = filepath::join(dir, "macho_sec.o")
        {
            let err = os::write_file(p, make_mach_o_section(tc.seg, tc.sec), 0o644)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [p])
        if tc.want_err and err == nil {
            t.common.errorf("expected error for Mach-O section %s,%s, got nil", tc.seg, tc.sec)
        } else if not tc.want_err and err != nil {
            t.common.errorf("unexpected error for Mach-O section %s,%s: %v", tc.seg, tc.sec, err)
        }
    }
    let make_mach_o_linker_opt = function(count: uint32, payload: [byte]) -> [byte] {
        let mutable cmd_size = 12 + payload.length()
        if cmd_size % 8 != 0 {
            cmd_size += 8 - cmd_size % 8
        }
        let buf = ([byte])::with_length(32 + cmd_size)
        binary::little_endian.put_uint32(buf[0..<4], 0xfeedfacf)
        binary::little_endian.put_uint32(buf[12..<16], 1)
        binary::little_endian.put_uint32(buf[16..<20], 1)
        binary::little_endian.put_uint32(buf[20..<24], cmd_size as uint32)
        binary::little_endian.put_uint32(buf[32..<36], 0x2d)
        binary::little_endian.put_uint32(buf[36..<40], cmd_size as uint32)
        binary::little_endian.put_uint32(buf[40..<44], count)
        buf[44..].copy_from(payload)
        return buf
    }
    for bad_opt in [make_mach_o_linker_opt(0, nil), make_mach_o_linker_opt(2, "-lto_library\x00/tmp/pwn.dylib\x00" as [byte]), make_mach_o_linker_opt(1, "-l:evil.ld\x00" as [byte]), make_mach_o_linker_opt(2, "-framework\x00/tmp/pwn.ld\x00" as [byte])] {
        let macho_obj = filepath::join(dir, "macho_opt.o")
        {
            let err = os::write_file(macho_obj, bad_opt, 0o644)
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [macho_obj])
            if err == nil {
                t.common.errorf("expected error for Mach-O object with disallowed LC_LINKER_OPTION, got nil")
            }
        }
    }
    for good_opt in [make_mach_o_linker_opt(1, "-lSystem\x00" as [byte]), make_mach_o_linker_opt(2, "-framework\x00CoreFoundation\x00" as [byte])] {
        let macho_good = filepath::join(dir, "macho_good_opt.o")
        {
            let err = os::write_file(macho_good, good_opt, 0o644)
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [macho_good])
            if err != nil {
                t.common.errorf("unexpected error for Mach-O object with safe LC_LINKER_OPTION: %v", err)
            }
        }
    }
    let make_elf64 = function(e_type: uint16, sec_name: string, sh_type: uint32) -> [byte] {
        let shstrtab = [0].extend((sec_name as [byte]).appending(0))
        let mutable sh_off = 64 + shstrtab.length()
        if sh_off % 8 != 0 {
            sh_off += 8 - sh_off % 8
        }
        let mutable buf = ([byte])::with_length(sh_off + 3 * 64)
        buf[0..<4].copy_from("\x7fELF")
        buf[4] = 2
        buf[5] = 1
        buf[6] = 1
        binary::little_endian.put_uint16(buf[16..<18], e_type)
        binary::little_endian.put_uint16(buf[18..<20], 0x3e)
        binary::little_endian.put_uint32(buf[20..<24], 1)
        binary::little_endian.put_uint64(buf[40..<48], sh_off as uint64)
        binary::little_endian.put_uint16(buf[52..<54], 64)
        binary::little_endian.put_uint16(buf[58..<60], 64)
        binary::little_endian.put_uint16(buf[60..<62], 3)
        binary::little_endian.put_uint16(buf[62..<64], 2)
        buf[64..].copy_from(shstrtab)
        let sec1 = buf[sh_off + 64..<sh_off + 128]
        binary::little_endian.put_uint32(sec1[0..<4], 1)
        binary::little_endian.put_uint32(sec1[4..<8], sh_type)
        let sec2 = buf[sh_off + 128..<sh_off + 192]
        binary::little_endian.put_uint32(sec2[4..<8], 3)
        binary::little_endian.put_uint64(sec2[24..<32], 64)
        binary::little_endian.put_uint64(sec2[32..<40], shstrtab.length() as uint64)
        return buf
    }
    let normal_elf = filepath::join(dir, "normal.o")
    {
        let err = os::write_file(normal_elf, make_elf64(1, ".text", 1), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [normal_elf])
        if err != nil {
            t.common.errorf("unexpected error for normal ELF64 .o: %v", err)
        }
    }
    for sec_name in [".llvmbc", ".llvmcmd"] {
        let llvm_embed_elf = filepath::join(dir, "llvm_embed.o")
        {
            let err = os::write_file(llvm_embed_elf, make_elf64(1, sec_name, 1), 0o644)
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [llvm_embed_elf])
            if err != nil {
                t.common.errorf("unexpected error for ELF64 .o with %s section: %v", sec_name, err)
            }
        }
    }
    let gcc_lto_elf = filepath::join(dir, "gcc_lto.o")
    {
        let err = os::write_file(gcc_lto_elf, make_elf64(1, ".gnu.lto_.opts", 1), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [gcc_lto_elf])
        if err == nil {
            t.common.errorf("expected error for ELF64 object with .gnu.lto_.opts section, got nil")
        }
    }
    {
        let err = check_linker_input_file(".syso", gcc_lto_elf)
        if err == nil {
            t.common.errorf("expected error for ELF64 .syso with .gnu.lto_.opts section, got nil")
        }
    }
    let llvm_lto_elf = filepath::join(dir, "llvm_lto.o")
    {
        let err = os::write_file(llvm_lto_elf, make_elf64(1, ".text", 0x6fff4c0c), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [llvm_lto_elf])
        if err == nil {
            t.common.errorf("expected error for ELF64 object with SHT_LLVM_LTO section, got nil")
        }
    }
    let llvm_linker_opts_elf = filepath::join(dir, "llvm_linker_opts.o")
    {
        let err = os::write_file(llvm_linker_opts_elf, make_elf64(1, ".linker-options", 0x6fff4c01), 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [llvm_linker_opts_elf])
        if err == nil {
            t.common.errorf("expected error for ELF64 object with SHT_LLVM_LINKER_OPTIONS section, got nil")
        }
    }
    let mz_script = ([byte])::with_length(256)
    mz_script.copy_from("MZ=0; PLUGIN(\"/tmp/pwn.so\") /*")
    binary::little_endian.put_uint32(mz_script[0x3c..<0x40], 0x80)
    mz_script[0x80..].copy_from("PE\x00\x00")
    binary::little_endian.put_uint16(mz_script[0x84..<0x86], 0x8664)
    let mz_script_path = filepath::join(dir, "mz_script.dll")
    {
        let err = os::write_file(mz_script_path, mz_script, 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [mz_script_path])
        if err == nil {
            t.common.errorf("expected error for MZ polyglot linker script, got nil")
        }
    }
    let big_ar = ([byte])::with_length(128 + 112 + 4 + 2 + 16)
    big_ar[0..<8].copy_from("<bigaf>\n")
    big_ar[68..<88].copy_from(fmt::sprintf("%-20d", 128))
    big_ar[88..<108].copy_from(fmt::sprintf("%-20d", 128))
    big_ar[128 + 0..<128 + 20].copy_from(fmt::sprintf("%-20d", 16))
    big_ar[128 + 108..<128 + 112].copy_from(fmt::sprintf("%-4d", 4))
    big_ar[128 + 112..<128 + 116].copy_from("a.o\x00")
    big_ar[128 + 116..<128 + 118].copy_from("`\n")
    big_ar[128 + 118..].copy_from("INPUT(/tmp/pwn)\n")
    let big_ar_path = filepath::join(dir, "libbig.a")
    {
        let err = os::write_file(big_ar_path, big_ar, 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [big_ar_path])
        if err == nil {
            t.common.errorf("expected error for AIX big archive with linker script member, got nil")
        }
    }
    let coff_poly = ([byte])::with_length(20 + 0x3020 * 40)
    coff_poly.copy_from("db /*               ")
    let coff_poly_path = filepath::join(dir, "coff_poly.o")
    {
        let err = os::write_file(coff_poly_path, coff_poly, 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [coff_poly_path])
        if err == nil {
            t.common.errorf("expected error for ASCII COFF polyglot linker script, got nil")
        }
    }
    let ar_member = function(name: string, body: [byte]) -> [byte] {
        let hdr = fmt::sprintf("%-16s%-12d%-6d%-6d%-8s%-10d`\n", name, 0, 0, 0, "644", body.length())
        let mutable out = (hdr as [byte]).extend(body)
        if out.length() % 2 != 0 {
            out = out.appending('\n')
        }
        return out
    }
    let valid_member_obj = make_test_coff_section(".text", [0xc3])
    let gnu_str_tab = "db_impl_write.cc.o/\n" as [byte]
    let mutable gnu_ar_bytes = ("!<arch>\n" as [byte]).extend(ar_member("//", gnu_str_tab))
    gnu_ar_bytes = gnu_ar_bytes.extend(ar_member("/0", valid_member_obj))
    let gnu_ar_path = filepath::join(dir, "librocksdb_like.a")
    {
        let err = os::write_file(gnu_ar_path, gnu_ar_bytes, 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [gnu_ar_path])
        if err != nil {
            t.common.errorf("unexpected error for GNU archive with 'db*' long-name string table: %v", err)
        }
    }
    let disguised_str_tab_ar = ("!<arch>\n" as [byte]).extend(ar_member("//", make_test_coff_section(".drectve", "--plugin /tmp/pwn.so" as [byte])))
    let disguised_path = filepath::join(dir, "libdisguised_strtab.a")
    {
        let err = os::write_file(disguised_path, disguised_str_tab_ar, 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [disguised_path])
        if err == nil {
            t.common.errorf("expected error for COFF object disguised as '//' archive string table, got nil")
        }
    }
    let imp_payload = "SymName\x00foo.dll\x00" as [byte]
    let imp_obj = ([byte])::with_length(20 + imp_payload.length())
    binary::little_endian.put_uint16(imp_obj[0..<2], 0x0000)
    binary::little_endian.put_uint16(imp_obj[2..<4], 0xffff)
    binary::little_endian.put_uint16(imp_obj[4..<6], 0)
    binary::little_endian.put_uint16(imp_obj[6..<8], 0x8664)
    binary::little_endian.put_uint32(imp_obj[12..<16], imp_payload.length() as uint32)
    binary::little_endian.put_uint16(imp_obj[18..<20], 0x0004)
    imp_obj[20..].copy_from(imp_payload)
    let first_slash = ([byte])::with_length(4)
    let second_slash = ([byte])::with_length(12)
    binary::little_endian.put_uint32(second_slash[0..<4], 1)
    binary::little_endian.put_uint32(second_slash[8..<12], 0)
    let pe_str_tab = "long_import_member.dll\x00" as [byte]
    let mutable imp_lib_bytes = "!<arch>\n" as [byte]
    imp_lib_bytes = imp_lib_bytes.extend(ar_member("/", first_slash))
    imp_lib_bytes = imp_lib_bytes.extend(ar_member("/", second_slash))
    imp_lib_bytes = imp_lib_bytes.extend(ar_member("//", pe_str_tab))
    imp_lib_bytes = imp_lib_bytes.extend(ar_member("/0", imp_obj))
    let imp_lib_path = filepath::join(dir, "foo.dll.a")
    {
        let err = os::write_file(imp_lib_path, imp_lib_bytes, 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [imp_lib_path])
        if err != nil {
            t.common.errorf("unexpected error for valid PE import library (.dll.a): %v", err)
        }
    }
    {
        let err = check_linker_input_file(".syso", imp_lib_path)
        if err == nil {
            t.common.errorf("expected error for import archive used as .syso, got nil")
        }
    }
    if cfg::goos != "windows" {
        {
            let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", ["-L/usr/lib"])
            if err != nil {
                t.common.errorf("unexpected error for host -L/usr/lib: %v", err)
            }
        }
    }
}

export function test_check_linker_flags_allow(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let script_lib = filepath::join(dir, "libscript.a")
    {
        let err = os::write_file(script_lib, "GROUP ( libfoo.a )\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [script_lib])
        if err == nil {
            t.common.fatalf("expected error for linker script %s without CGO_LDFLAGS_ALLOW, got nil", script_lib)
        }
    }
    t.setenv("CGO_LDFLAGS_ALLOW", "libscript\\.a")
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [script_lib])
        if err != nil {
            t.common.errorf("unexpected error for %s with CGO_LDFLAGS_ALLOW=libscript\\.a: %v", script_lib, err)
        }
    }
    t.setenv("CGO_LDFLAGS_ALLOW", ".*")
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", [script_lib])
        if err != nil {
            t.common.errorf("unexpected error for %s with CGO_LDFLAGS_ALLOW=.*: %v", script_lib, err)
        }
    }
    t.setenv("CGO_LDFLAGS_ALLOW", "")
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", ["-L" + dir])
        if err == nil {
            t.common.fatalf("expected error for -L%s without CGO_LDFLAGS_ALLOW, got nil", dir)
        }
    }
    t.setenv("CGO_LDFLAGS_ALLOW", "^-L$")
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", ["-L" + dir])
        if err == nil {
            t.common.errorf("expected error for -L%s with CGO_LDFLAGS_ALLOW=^-L$, got nil", dir)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", ["-L", dir])
        if err == nil {
            t.common.errorf("expected error for -L %s with CGO_LDFLAGS_ALLOW=^-L$, got nil", dir)
        }
    }
    t.setenv("CGO_LDFLAGS_ALLOW", "-L.*")
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", ["-L" + dir])
        if err != nil {
            t.common.errorf("unexpected error for -L%s with CGO_LDFLAGS_ALLOW=-L.*: %v", dir, err)
        }
    }
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", ["-L", dir])
        if err != nil {
            t.common.errorf("unexpected error for -L %s with CGO_LDFLAGS_ALLOW=-L.*: %v", dir, err)
        }
    }
    for disallow in ["-L" + regexp::quote_meta(dir), "-L " + regexp::quote_meta(dir), regexp::quote_meta(dir)] {
        t.setenv("CGO_LDFLAGS_DISALLOW", disallow)
        {
            let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", ["-L", dir])
            if err == nil {
                t.common.errorf("expected error for -L %s with CGO_LDFLAGS_ALLOW=-L.* and CGO_LDFLAGS_DISALLOW=%s, got nil", dir, disallow)
            }
        }
    }
    t.setenv("CGO_LDFLAGS_DISALLOW", "")
    t.setenv("CGO_LDFLAGS_ALLOW", "libscript\\.a")
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", ["-L" + dir])
        if err != nil {
            t.common.errorf("unexpected error for -L%s with CGO_LDFLAGS_ALLOW=libscript\\.a: %v", dir, err)
        }
    }
    t.setenv("CGO_LDFLAGS_ALLOW", "")
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", ["-Wl,--just-symbols," + script_lib])
        if err == nil {
            t.common.fatalf("expected error for -Wl,--just-symbols without CGO_LDFLAGS_ALLOW, got nil")
        }
    }
    t.setenv("CGO_LDFLAGS_ALLOW", "-Wl,--just-symbols,.*")
    {
        let err = check_linker_flags("LDFLAGS", "#cgo LDFLAGS", ["-Wl,--just-symbols," + script_lib])
        if err != nil {
            t.common.errorf("unexpected error for -Wl,--just-symbols with CGO_LDFLAGS_ALLOW: %v", err)
        }
    }
}
