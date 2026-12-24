// X standard library: Zig-style build graph API (module zigbuild)
//
// Pure-X build graph implementation mirroring the useful parts of std.Build:
// build graphs with modules, steps and dependencies; root_module configuration
// (imports, include paths, C sources/macros, system libraries, frameworks);
// compile/run/write-file/options/config-header/install steps; dependency
// resolution and execution; and configuration serialization helpers.

module zigbuild

import bytes
import crypto
import filesystem
import format
import hex
import lists
import os
import path
import process
import sort
import strings
import zigtarget

choice BuildReleaseMode {
    off,
    any,
    fast,
    safe,
    small,
}

choice BuildCSourceLanguage {
    c,
    cpp,
    objective_c,
    objective_cpp,
    assembly,
    assembly_with_preprocessor,
}

alias BuildCompileKind = string
alias BuildFlags = string
alias BuildString = string
alias BuildStringList = string
alias BuildOptionalString = string
alias BuildLazyPath = string
alias BuildLazyPathKind = string
alias BuildCSourceFile = string
alias BuildCSourceFileList = [string]
alias BuildIncludeDir = string
alias BuildLinkObject = string
alias BuildRPath = string
alias BuildSystemLib = string
alias BuildImport = string
alias BuildCMacro = string
alias BuildModuleFlags = string

record BuildGraph {
    name: string,
    steps: [BuildStep],
    modules: [BuildModule],
    next_id: integer,
    install_step: string,
    uninstall_step: string,
    strings: [string],
    package_hash: string,
}

record BuildCachePoison {
    poisoned: boolean,
}

record BuildStep {
    id: integer,
    name: string,
    kind: string,
    dependencies: [string],
    done: boolean,
    status: string,
}

record BuildModule {
    name: string,
    root_source_file: string,
    target: BuildTargetQuery,
    optimize: string,
    imports: [string],
    include_dirs: [string],
    c_macros: [string],
    c_source_files: [string],
    c_flags: [string],
    assembly_files: [string],
    link_objects: [string],
    system_libraries: [string],
    frameworks: [string],
    rpaths: [string],
    options_values: [string],
    link_libc: boolean,
}

record BuildTargetQuery {
    arch: string,
    os: string,
    abi: string,
    cpu_model: string,
}

record BuildRunStep {
    step: BuildStep,
    program: string,
    args: [string],
    cwd: string,
    env: [string],
    captured_stdout: boolean,
    captured_stderr: boolean,
    expected_exit_code: integer,
    stdout: string,
    stderr: string,
    stdio_mode: string,
    checks: [string],
    preopens: [string],
    file_inputs: [string],
    expected_stdout_match: string,
    expected_stderr_match: string,
    expected_stdout_equal: string,
    expected_stderr_equal: string,
    has_term_check: boolean,
}

record BuildCompileStep {
    step: BuildStep,
    kind: string,
    root_module: BuildModule,
    output_path: string,
    emitted_dir: string,
    version: string,
    verbose_cc: boolean,
    verbose_link: boolean,
    linkage: string,
    use_llvm: boolean,
    strip: boolean,
    bundle_compiler_rt: boolean,
    force_undefined_symbols: [string],
    lib_c_files: [string],
    linker_scripts: [string],
    version_scripts: [string],
    installed_headers: [string],
    installed_header_dirs: [string],
    installed_config_headers: [string],
    installed_library_headers: [string],
}

record BuildWriteFile {
    step: BuildStep,
    path: string,
    contents: string,
}

record BuildConfigHeader {
    step: BuildStep,
    style: string,
    include_path: string,
    values: [string],
    output_dir: string,
}

record BuildOptions {
    step: BuildStep,
    root_module: BuildModule,
    values: [string],
}

record BuildTranslateC {
    step: BuildStep,
    include_dirs: [string],
    c_flags: [string],
    macros: [string],
    root_module: BuildModule,
    output_path: string,
    system_libraries: [string],
    check_files: [string],
}

record BuildInstallStep {
    step: BuildStep,
    source: string,
    dest: string,
    dir: string,
    mode: string,
}

record BuildObjCopy {
    step: BuildStep,
    input: string,
    output: string,
    format: string,
    strip: boolean,
    sections: [string],
}

record BuildFindProgram {
    step: BuildStep,
    name: string,
    result: string,
}

record BuildCheckFile {
    step: BuildStep,
    file: string,
}

record BuildFmt {
    step: BuildStep,
    paths: [string],
}

record BuildConfiguration {
    name: string,
    root_path: string,
    steps: [string],
    packages: [string],
}

record BuildWip {
    data: string,
    count: integer,
}

record BuildManifest {
    entries: [string],
    digest: string,
    finalized: boolean,
}

function zigbuild_copy_strings(items: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function zigbuild_contains(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then { return true }
        i += 1
    }
    return false
}

function zigbuild_push_unique(mutable items: [string], value: string) {
    if not zigbuild_contains(items, value) then {
        items.push(value)
    }
}

function zigbuild_create(name: string) -> BuildGraph {
    let mutable steps: [BuildStep] = []
    let mutable modules: [BuildModule] = []
    return BuildGraph(name: name, steps: steps, modules: modules, next_id: 1, install_step: "install", uninstall_step: "uninstall", strings: [], package_hash: "")
}

function zigbuild_graph_create(name: string) -> BuildGraph {
    return zigbuild_create(name)
}

function zigbuild_init(name: string, root: string) -> BuildGraph {
    return zigbuild_create(name)
}

function zigbuild_resolve_target_query(arch: string, os_name: string, abi: string) -> BuildTargetQuery {
    return BuildTargetQuery(arch: arch, os: os_name, abi: abi, cpu_model: "baseline")
}

function zigbuild_parse_target_query(triple: string) -> BuildTargetQuery {
    let q = zigtarget.query_parse(triple)
    return BuildTargetQuery(arch: q.arch, os: q.os, abi: q.abi, cpu_model: q.cpu_model)
}

function zigbuild_target_triple(query: BuildTargetQuery) -> string {
    return query.arch + "-" + query.os + "-" + query.abi
}

function zigbuild_module_init(name: string, root_source_file: string, target: BuildTargetQuery, optimize: string) -> BuildModule {
    let mutable imports: [string] = []
    let mutable include_dirs: [string] = []
    let mutable c_macros: [string] = []
    let mutable c_source_files: [string] = []
    let mutable c_flags: [string] = []
    let mutable assembly_files: [string] = []
    let mutable link_objects: [string] = []
    let mutable system_libraries: [string] = []
    let mutable frameworks: [string] = []
    let mutable rpaths: [string] = []
    let mutable options_values: [string] = []
    return BuildModule(name: name, root_source_file: root_source_file, target: target, optimize: optimize, imports: imports, include_dirs: include_dirs, c_macros: c_macros, c_source_files: c_source_files, c_flags: c_flags, assembly_files: assembly_files, link_objects: link_objects, system_libraries: system_libraries, frameworks: frameworks, rpaths: rpaths, options_values: options_values, link_libc: false)
}

function zigbuild_create_module(build: BuildGraph, name: string, root_source_file: string) -> BuildModule {
    let target = BuildTargetQuery(arch: "native", os: "native", abi: "native", cpu_model: "native")
    return zigbuild_module_init(name, root_source_file, target, "debug")
}

function zigbuild_module_create(build: BuildGraph, name: string, root_source_file: string, target: BuildTargetQuery, optimize: string) -> BuildModule {
    return zigbuild_module_init(name, root_source_file, target, optimize)
}

function zigbuild_module_get_graph(build: BuildGraph, root_module: BuildModule) -> BuildGraph {
    return build
}

function zigbuild_module_add_import(mutable root_module: BuildModule, name: string, imported: string) {
    zigbuild_push_unique(root_module.imports, name + "=" + imported)
}

function zigbuild_module_add_anonymous_import(mutable root_module: BuildModule, name: string, imported: string) {
    zigbuild_push_unique(root_module.imports, name + "=" + imported)
}

function zigbuild_module_add_include_path(mutable root_module: BuildModule, dir: string) {
    zigbuild_push_unique(root_module.include_dirs, dir)
}

function zigbuild_module_add_after_include_path(mutable root_module: BuildModule, dir: string) {
    zigbuild_push_unique(root_module.include_dirs, dir)
}

function zigbuild_module_add_system_include_path(mutable root_module: BuildModule, dir: string) {
    zigbuild_push_unique(root_module.include_dirs, dir)
}

function zigbuild_module_add_c_macro(mutable root_module: BuildModule, name: string, value: string) {
    root_module.c_macros.push(name + "=" + value)
}

function zigbuild_module_add_c_source_file(mutable root_module: BuildModule, file: string, flags: string) {
    root_module.c_source_files.push(file)
    if flags.length() > 0 then { root_module.c_flags.push(flags) }
}

function zigbuild_module_add_c_source_files(mutable root_module: BuildModule, files: [string], flags: string) {
    let mutable i = 0
    while i < files.length() {
        zigbuild_module_add_c_source_file(root_module, files[i], flags)
        i += 1
    }
}

function zigbuild_module_add_assembly_file(mutable root_module: BuildModule, file: string) {
    root_module.assembly_files.push(file)
}

function zigbuild_module_add_object(mutable root_module: BuildModule, object: string) {
    root_module.link_objects.push(object)
}

function zigbuild_module_add_object_file(mutable root_module: BuildModule, file: string) {
    root_module.link_objects.push(file)
}

function zigbuild_module_add_r_path(mutable root_module: BuildModule, rpath: string) {
    zigbuild_push_unique(root_module.rpaths, rpath)
}

function zigbuild_module_add_r_path_special(mutable root_module: BuildModule, rpath: string) {
    zigbuild_push_unique(root_module.rpaths, rpath)
}

function zigbuild_module_add_framework_path(mutable root_module: BuildModule, dir: string) {
    zigbuild_push_unique(root_module.frameworks, dir)
}

function zigbuild_module_add_system_framework_path(mutable root_module: BuildModule, dir: string) {
    zigbuild_push_unique(root_module.frameworks, dir)
}

function zigbuild_module_add_library_path(mutable root_module: BuildModule, dir: string) {
    zigbuild_push_unique(root_module.system_libraries, dir)
}

function zigbuild_module_link_system_library(mutable root_module: BuildModule, name: string, search_strategy: string) {
    zigbuild_push_unique(root_module.system_libraries, name)
}

function zigbuild_module_link_library(build: BuildGraph, mutable root_module: BuildModule, other: BuildModule) {
    zigbuild_push_unique(root_module.imports, other.name)
}

function zigbuild_module_link_framework(build: BuildGraph, mutable root_module: BuildModule, framework: string) {
    zigbuild_push_unique(root_module.frameworks, framework)
}

function zigbuild_module_add_embed_path(mutable root_module: BuildModule, dir: string) {
    zigbuild_push_unique(root_module.include_dirs, dir)
}

function zigbuild_module_add_win32_resource_file(mutable root_module: BuildModule, file: string) {
    root_module.link_objects.push(file)
}

function zigbuild_module_add_config_header(build: BuildGraph, mutable root_module: BuildModule, header: BuildConfigHeader) {
    root_module.include_dirs.push(header.include_path)
}

function zigbuild_module_add_options(mutable root_module: BuildModule, options_step: BuildOptions) {
    let mutable i = 0
    while i < options_step.values.length() {
        root_module.options_values.push(options_step.values[i])
        i += 1
    }
}

function zigbuild_module_c_source_language_clang_identifier(language: string) -> string {
    if language == "c" then { return "c" }
    if language == "cpp" then { return "c++" }
    if language == "objective_c" then { return "objective-c" }
    if language == "objective_cpp" then { return "objective-c++" }
    if language == "assembly" then { return "assembler" }
    if language == "assembly_with_preprocessor" then { return "assembler-with-cpp" }
    return language
}

function zigbuild_module_root_target(root_module: BuildModule) -> BuildTargetQuery {
    return root_module.target
}

function zigbuild_graph_add_step(mutable build: BuildGraph, name: string, kind: string) -> BuildStep {
    let id = build.next_id
    build.next_id += 1
    let mutable deps: [string] = []
    let step = BuildStep(id: id, name: name, kind: kind, dependencies: deps, done: false, status: "pending")
    build.steps.push(step)
    return step
}

function zigbuild_step_init(build: BuildGraph, name: string, kind: string) -> BuildStep {
    return zigbuild_graph_add_step(build, name, kind)
}

function zigbuild_step_depend_on(mutable step: BuildStep, dependency: BuildStep) {
    zigbuild_push_unique(step.dependencies, dependency.name)
}

function zigbuild_step_get_name(step: BuildStep) -> string { return step.name }
function zigbuild_step_dump(step: BuildStep) -> string {
    return step.name + " [" + step.kind + "] " + step.status
}
function zigbuild_step_cast(step: BuildStep) -> BuildStep { return step }

function zigbuild_add_executable(build: BuildGraph, options_name: string, root_source: string, target: BuildTargetQuery, optimize: string) -> BuildCompileStep {
    let root_module = zigbuild_module_init(options_name, root_source, target, optimize)
    let step = zigbuild_graph_add_step(build, options_name, "compile")
    let mutable emitted_dir = "zig-out/bin"
    let mutable force_syms: [string] = []
    let mutable libc_files: [string] = []
    let mutable linker_scripts: [string] = []
    let mutable version_scripts: [string] = []
    let mutable installed_headers: [string] = []
    let mutable installed_header_dirs: [string] = []
    let mutable installed_config_headers: [string] = []
    let mutable installed_library_headers: [string] = []
    return BuildCompileStep(step: step, kind: "exe", root_module: root_module, output_path: options_name, emitted_dir: emitted_dir, version: "", verbose_cc: false, verbose_link: false, linkage: "", use_llvm: true, strip: false, bundle_compiler_rt: false, force_undefined_symbols: force_syms, lib_c_files: libc_files, linker_scripts: linker_scripts, version_scripts: version_scripts, installed_headers: installed_headers, installed_header_dirs: installed_header_dirs, installed_config_headers: installed_config_headers, installed_library_headers: installed_library_headers)
}

function zigbuild_add_library(build: BuildGraph, options_name: string, root_source: string, target: BuildTargetQuery, optimize: string) -> BuildCompileStep {
    let root_module = zigbuild_module_init(options_name, root_source, target, optimize)
    let step = zigbuild_graph_add_step(build, options_name, "compile")
    let mutable emitted_dir = "zig-out/lib"
    let mutable force_syms: [string] = []
    let mutable libc_files: [string] = []
    let mutable linker_scripts: [string] = []
    let mutable version_scripts: [string] = []
    let mutable installed_headers: [string] = []
    let mutable installed_header_dirs: [string] = []
    let mutable installed_config_headers: [string] = []
    let mutable installed_library_headers: [string] = []
    return BuildCompileStep(step: step, kind: "lib", root_module: root_module, output_path: options_name, emitted_dir: emitted_dir, version: "", verbose_cc: false, verbose_link: false, linkage: "static", use_llvm: true, strip: false, bundle_compiler_rt: false, force_undefined_symbols: force_syms, lib_c_files: libc_files, linker_scripts: linker_scripts, version_scripts: version_scripts, installed_headers: installed_headers, installed_header_dirs: installed_header_dirs, installed_config_headers: installed_config_headers, installed_library_headers: installed_library_headers)
}

function zigbuild_add_object(build: BuildGraph, options_name: string, root_source: string, target: BuildTargetQuery, optimize: string) -> BuildCompileStep {
    let root_module = zigbuild_module_init(options_name, root_source, target, optimize)
    let step = zigbuild_graph_add_step(build, options_name, "compile")
    let mutable emitted_dir = "zig-out/obj"
    let mutable force_syms: [string] = []
    let mutable libc_files: [string] = []
    let mutable linker_scripts: [string] = []
    let mutable version_scripts: [string] = []
    let mutable installed_headers: [string] = []
    let mutable installed_header_dirs: [string] = []
    let mutable installed_config_headers: [string] = []
    let mutable installed_library_headers: [string] = []
    return BuildCompileStep(step: step, kind: "obj", root_module: root_module, output_path: options_name, emitted_dir: emitted_dir, version: "", verbose_cc: false, verbose_link: false, linkage: "", use_llvm: true, strip: false, bundle_compiler_rt: false, force_undefined_symbols: force_syms, lib_c_files: libc_files, linker_scripts: linker_scripts, version_scripts: version_scripts, installed_headers: installed_headers, installed_header_dirs: installed_header_dirs, installed_config_headers: installed_config_headers, installed_library_headers: installed_library_headers)
}

function zigbuild_add_test(build: BuildGraph, options_name: string, root_source: string, target: BuildTargetQuery, optimize: string) -> BuildCompileStep {
    let root_module = zigbuild_module_init(options_name, root_source, target, optimize)
    let step = zigbuild_graph_add_step(build, options_name, "compile")
    let mutable emitted_dir = "zig-cache/o/test"
    let mutable force_syms: [string] = []
    let mutable libc_files: [string] = []
    let mutable linker_scripts: [string] = []
    let mutable version_scripts: [string] = []
    let mutable installed_headers: [string] = []
    let mutable installed_header_dirs: [string] = []
    let mutable installed_config_headers: [string] = []
    let mutable installed_library_headers: [string] = []
    return BuildCompileStep(step: step, kind: "test", root_module: root_module, output_path: options_name, emitted_dir: emitted_dir, version: "", verbose_cc: false, verbose_link: false, linkage: "", use_llvm: true, strip: false, bundle_compiler_rt: false, force_undefined_symbols: force_syms, lib_c_files: libc_files, linker_scripts: linker_scripts, version_scripts: version_scripts, installed_headers: installed_headers, installed_header_dirs: installed_header_dirs, installed_config_headers: installed_config_headers, installed_library_headers: installed_library_headers)
}

function zigbuild_add_run(build: BuildGraph, options_name: string, program: string) -> BuildRunStep {
    let step = zigbuild_graph_add_step(build, options_name, "run")
    let mutable args: [string] = []
    let mutable env: [string] = []
    let mutable checks: [string] = []
    let mutable preopens: [string] = []
    let mutable file_inputs: [string] = []
    return BuildRunStep(step: step, program: program, args: args, cwd: "", env: env, captured_stdout: false, captured_stderr: false, expected_exit_code: 0, stdout: "", stderr: "", stdio_mode: "", checks: checks, preopens: preopens, file_inputs: file_inputs, expected_stdout_match: "", expected_stderr_match: "", expected_stdout_equal: "", expected_stderr_equal: "", has_term_check: false)
}

function zigbuild_add_system_command(build: BuildGraph, options_name: string, program: string, args: [string]) -> BuildRunStep {
    let step = zigbuild_graph_add_step(build, options_name, "run")
    let mutable env: [string] = []
    let mutable checks: [string] = []
    let mutable preopens: [string] = []
    let mutable file_inputs: [string] = []
    return BuildRunStep(step: step, program: program, args: zigbuild_copy_strings(args), cwd: "", env: env, captured_stdout: false, captured_stderr: false, expected_exit_code: 0, stdout: "", stderr: "", stdio_mode: "", checks: checks, preopens: preopens, file_inputs: file_inputs, expected_stdout_match: "", expected_stderr_match: "", expected_stdout_equal: "", expected_stderr_equal: "", has_term_check: false)
}

function zigbuild_add_run_artifact(build: BuildGraph, artifact: BuildCompileStep, options_name: string) -> BuildRunStep {
    return zigbuild_add_run(build, options_name, artifact.output_path)
}

function zigbuild_add_write_file(build: BuildGraph, options_name: string, contents: string) -> BuildWriteFile {
    let step = zigbuild_graph_add_step(build, options_name, "write_file")
    return BuildWriteFile(step: step, path: options_name, contents: contents)
}

function zigbuild_add_write_files(build: BuildGraph, options_name: string, files: [string]) -> BuildWriteFile {
    let step = zigbuild_graph_add_step(build, options_name, "write_files")
    return BuildWriteFile(step: step, path: options_name, contents: strings.join(files, "\n"))
}

function zigbuild_add_install_file(build: BuildGraph, options_name: string, source: string, dest: string) -> BuildInstallStep {
    let step = zigbuild_graph_add_step(build, options_name, "install_file")
    return BuildInstallStep(step: step, source: source, dest: dest, dir: "prefix", mode: "file")
}

function zigbuild_add_install_bin_file(build: BuildGraph, options_name: string, source: string, dest: string) -> BuildInstallStep {
    let step = zigbuild_graph_add_step(build, options_name, "install_file")
    return BuildInstallStep(step: step, source: source, dest: dest, dir: "bin", mode: "bin")
}

function zigbuild_add_install_lib_file(build: BuildGraph, options_name: string, source: string, dest: string) -> BuildInstallStep {
    let step = zigbuild_graph_add_step(build, options_name, "install_file")
    return BuildInstallStep(step: step, source: source, dest: dest, dir: "lib", mode: "lib")
}

function zigbuild_add_install_header_file(build: BuildGraph, options_name: string, source: string, dest: string) -> BuildInstallStep {
    let step = zigbuild_graph_add_step(build, options_name, "install_file")
    return BuildInstallStep(step: step, source: source, dest: dest, dir: "include", mode: "header")
}

function zigbuild_add_install_file_with_dir(build: BuildGraph, options_name: string, source: string, dir: string, dest: string) -> BuildInstallStep {
    let step = zigbuild_graph_add_step(build, options_name, "install_file")
    return BuildInstallStep(step: step, source: source, dest: dest, dir: dir, mode: "file")
}

function zigbuild_add_install_directory(build: BuildGraph, options_name: string, source: string, dest: string, options: string) -> BuildInstallStep {
    let step = zigbuild_graph_add_step(build, options_name, "install_dir")
    return BuildInstallStep(step: step, source: source, dest: dest, dir: dest, mode: "directory")
}

function zigbuild_install_file(build: BuildGraph, source: string, dest: string) -> BuildInstallStep {
    return zigbuild_add_install_file(build, "install " + dest, source, dest)
}

function zigbuild_install_bin_file(build: BuildGraph, source: string, dest: string) -> BuildInstallStep {
    return zigbuild_add_install_bin_file(build, "install " + dest, source, dest)
}

function zigbuild_install_lib_file(build: BuildGraph, source: string, dest: string) -> BuildInstallStep {
    return zigbuild_add_install_lib_file(build, "install " + dest, source, dest)
}

function zigbuild_install_directory(build: BuildGraph, source: string, dest: string) -> BuildInstallStep {
    return zigbuild_add_install_directory(build, "install " + dest, source, dest, "")
}

function zigbuild_add_install_artifact(build: BuildGraph, artifact: BuildCompileStep, dest: string) -> BuildInstallStep {
    let step = zigbuild_graph_add_step(build, "install " + artifact.output_path, "install_artifact")
    return BuildInstallStep(step: step, source: artifact.output_path, dest: dest, dir: "bin", mode: artifact.kind)
}

function zigbuild_install_artifact(build: BuildGraph, artifact: BuildCompileStep) -> BuildInstallStep {
    return zigbuild_add_install_artifact(build, artifact, "bin")
}

function zigbuild_add_options(build: BuildGraph, options_name: string, root_module: BuildModule) -> BuildOptions {
    let step = zigbuild_graph_add_step(build, options_name, "options")
    let mutable vals: [string] = []
    return BuildOptions(step: step, root_module: root_module, values: vals)
}

function zigbuild_add_config_header(build: BuildGraph, options_name: string, style: string, include_path: string) -> BuildConfigHeader {
    let step = zigbuild_graph_add_step(build, options_name, "config_header")
    let mutable vals: [string] = []
    return BuildConfigHeader(step: step, style: style, include_path: include_path, values: vals, output_dir: "zig-cache")
}

function zigbuild_add_translate_c(build: BuildGraph, options_name: string, source: string) -> BuildTranslateC {
    let step = zigbuild_graph_add_step(build, options_name, "translate_c")
    let mutable inc: [string] = []
    let mutable flags: [string] = []
    let mutable macros: [string] = []
    let mutable libs: [string] = []
    let mutable checks: [string] = []
    let root_module = BuildModule(name: options_name, root_source_file: source, target: BuildTargetQuery(arch: "native", os: "native", abi: "native", cpu_model: "baseline"), optimize: "debug", imports: [], include_dirs: inc, c_macros: macros, c_source_files: [], c_flags: flags, assembly_files: [], link_objects: [], system_libraries: libs, frameworks: [], rpaths: [], options_values: [], link_libc: false)
    return BuildTranslateC(step: step, include_dirs: inc, c_flags: flags, macros: macros, root_module: root_module, output_path: options_name, system_libraries: libs, check_files: checks)
}

function zigbuild_add_fmt(build: BuildGraph, options_name: string, paths: [string]) -> BuildFmt {
    let step = zigbuild_graph_add_step(build, options_name, "fmt")
    return BuildFmt(step: step, paths: zigbuild_copy_strings(paths))
}

function zigbuild_add_fail(build: BuildGraph, options_name: string, message: string) -> BuildStep {
    let step = zigbuild_graph_add_step(build, options_name, "fail")
    return step
}

function zigbuild_add_check_file(build: BuildGraph, options_name: string, file: string) -> BuildCheckFile {
    let step = zigbuild_graph_add_step(build, options_name, "check_file")
    return BuildCheckFile(step: step, file: file)
}

function zigbuild_add_find_program(build: BuildGraph, options_name: string, name: string) -> BuildFindProgram {
    let step = zigbuild_graph_add_step(build, options_name, "find_program")
    return BuildFindProgram(step: step, name: name, result: "")
}

function zigbuild_add_obj_copy(build: BuildGraph, options_name: string, input: string, output: string) -> BuildObjCopy {
    let step = zigbuild_graph_add_step(build, options_name, "objcopy")
    let mutable sections: [string] = []
    return BuildObjCopy(step: step, input: input, output: output, format: "", strip: false, sections: sections)
}

function zigbuild_add_update_source_files(build: BuildGraph, options_name: string) -> BuildWriteFile {
    let step = zigbuild_graph_add_step(build, options_name, "update_source_files")
    return BuildWriteFile(step: step, path: options_name, contents: "")
}

function zigbuild_add_module(build: BuildGraph, name: string, root_source: string) -> BuildModule {
    return zigbuild_create_module(build, name, root_source)
}

function zigbuild_add_named_lazy_path(build: BuildGraph, name: string, lazy_path: string) -> BuildStep {
    return zigbuild_graph_add_step(build, name, "named_lazy_path")
}

function zigbuild_add_named_write_files(build: BuildGraph, name: string) -> BuildWriteFile {
    return zigbuild_add_write_file(build, name, "")
}

function zigbuild_add_search_prefix(build: BuildGraph, prefix: string) -> BuildStep {
    return zigbuild_graph_add_step(build, "search " + prefix, "search_prefix")
}

function zigbuild_add_user_input_flag(build: BuildGraph, name: string, description: string) -> BuildStep {
    return zigbuild_graph_add_step(build, name, "user_input_flag")
}

function zigbuild_add_user_input_option(build: BuildGraph, name: string, description: string) -> BuildStep {
    return zigbuild_graph_add_step(build, name, "user_input_option")
}

function zigbuild_option(triple: string) -> string {
    let q = zigtarget.query_parse(triple)
    return q.arch + "-" + q.os + "-" + q.abi
}

function zigbuild_standard_optimize_option(release: boolean, prefer_small: boolean) -> string {
    if not release then { return "debug" }
    if prefer_small then { return "small" }
    return "fast"
}

function zigbuild_standard_target_options(triple: string) -> BuildTargetQuery {
    return zigbuild_parse_target_query(triple)
}

function zigbuild_standard_target_options_query_only(triple: string) -> BuildTargetQuery {
    return zigbuild_parse_target_query(triple)
}

function zigbuild_system_integration_option(name: string, enabled: boolean) -> boolean {
    return enabled
}

function zigbuild_want_shared_lib_symlinks() -> boolean { return true }

function zigbuild_is_root(build: BuildGraph) -> boolean { return build.package_hash.length() == 0 }

function zigbuild_get_install_step(build: BuildGraph) -> string { return build.install_step }
function zigbuild_get_uninstall_step(build: BuildGraph) -> string { return build.uninstall_step }

function zigbuild_dependency(build: BuildGraph, name: string) -> BuildGraph {
    let mutable child = zigbuild_create(name)
    child.package_hash = name
    return child
}

function zigbuild_lazy_dependency(build: BuildGraph, name: string) -> BuildGraph {
    let mutable child = zigbuild_create(name)
    child.package_hash = name
    return child
}

function zigbuild_dependency_from_build_zig(build: BuildGraph, name: string) -> BuildGraph {
    let mutable child = zigbuild_create(name)
    child.package_hash = name
    return child
}

function zigbuild_depend_on_file_contents(build: BuildGraph, path_text: string) -> boolean {
    let info = filesystem.metadata(path_text)
    when info is {
        Result.ok(value: ignored) => { return true }
        Result.error(problem: ignored) => { return false }
    }
    return false
}

function zigbuild_depend_on_file_metadata(build: BuildGraph, path_text: string) -> boolean {
    return zigbuild_depend_on_file_contents(build, path_text)
}

function zigbuild_depend_on_directory_contents(build: BuildGraph, path_text: string) -> boolean {
    return filesystem.is_directory(path_text)
}

function zigbuild_depend_on_directory_metadata(build: BuildGraph, path_text: string) -> boolean {
    return filesystem.is_directory(path_text)
}

function zigbuild_eql(first: BuildGraph, second: BuildGraph) -> boolean {
    return first.name == second.name and first.steps.length() == second.steps.length()
}

function zigbuild_fmt(value: string) -> string { return value }
function zigbuild_step(build: BuildGraph, name: string) -> BuildStep {
    return bool_dummy_step(build, name)
}
function bool_dummy_step(build: BuildGraph, name: string) -> BuildStep {
    let mutable i = 0
    while i < build.steps.length() {
        if build.steps[i].name == name then { return build.steps[i] }
        i += 1
    }
    return zigbuild_graph_add_step(build, name, "custom")
}

function zigbuild_graph_has_step(build: BuildGraph, name: string) -> boolean {
    let mutable i = 0
    while i < build.steps.length() {
        if build.steps[i].name == name then { return true }
        i += 1
    }
    return false
}

function zigbuild_graph_find_done(build: BuildGraph, name: string) -> boolean {
    let mutable i = 0
    while i < build.steps.length() {
        if build.steps[i].name == name then { return build.steps[i].done }
        i += 1
    }
    return false
}

function zigbuild_graph_status_for(build: BuildGraph, name: string) -> string {
    let mutable i = 0
    while i < build.steps.length() {
        if build.steps[i].name == name then { return build.steps[i].status }
        i += 1
    }
    return "missing"
}

function zigbuild_execute_graph(mutable build: BuildGraph) -> [string] {
    let mutable round = 0
    while round <= build.steps.length() {
        let mutable changed = false
        let mutable i = 0
        while i < build.steps.length() {
            if not build.steps[i].done and build.steps[i].status != "blocked" and build.steps[i].status != "failed" then {
                let mutable ready = true
                let mutable failed_dep = false
                let mutable j = 0
                while j < build.steps[i].dependencies.length() {
                    let dep_name = build.steps[i].dependencies[j]
                    if not zigbuild_graph_has_step(build, dep_name) then {
                        ready = false
                    } else if not zigbuild_graph_find_done(build, dep_name) then {
                        ready = false
                        if zigbuild_graph_status_for(build, dep_name) == "failed" then { failed_dep = true }
                    }
                    j += 1
                }
                if failed_dep then {
                    build.steps[i].status = "skipped"
                    build.steps[i].done = true
                    changed = true
                } else if ready then {
                    build.steps[i].done = true
                    if build.steps[i].kind == "fail" then {
                        build.steps[i].status = "failed"
                    } else {
                        build.steps[i].status = "success"
                    }
                    changed = true
                }
            }
            i += 1
        }
        if not changed then { round = build.steps.length() + 1 } else { round += 1 }
    }
    let mutable k = 0
    while k < build.steps.length() {
        if not build.steps[k].done then { build.steps[k].status = "blocked" }
        k += 1
    }
    let mutable statuses: [string] = []
    let mutable m = 0
    while m < build.steps.length() {
        statuses.push(build.steps[m].name + ":" + build.steps[m].status)
        m += 1
    }
    return statuses
}

// ---------------------------------------------------------------------------
// Compile step methods.

function zigbuild_compile_get_emitted_bin(compile: BuildCompileStep) -> string { return compile.output_path }
function zigbuild_compile_get_emitted_asm(compile: BuildCompileStep) -> string { return compile.output_path + ".s" }
function zigbuild_compile_get_emitted_docs(compile: BuildCompileStep) -> string { return compile.output_path + ".docs" }
function zigbuild_compile_get_emitted_h(compile: BuildCompileStep) -> string { return compile.output_path + ".h" }
function zigbuild_compile_get_emitted_pdb(compile: BuildCompileStep) -> string { return compile.output_path + ".pdb" }
function zigbuild_compile_get_emitted_implib(compile: BuildCompileStep) -> string { return compile.output_path + ".lib" }
function zigbuild_compile_get_emitted_llvm_bc(compile: BuildCompileStep) -> string { return compile.output_path + ".bc" }
function zigbuild_compile_get_emitted_llvm_ir(compile: BuildCompileStep) -> string { return compile.output_path + ".ll" }
function zigbuild_compile_get_emitted_bin_directory(compile: BuildCompileStep) -> string { return compile.emitted_dir }
function zigbuild_compile_get_emitted_include_tree(compile: BuildCompileStep) -> string { return compile.emitted_dir + "/include" }
function zigbuild_compile_add_obj_copy(build: BuildGraph, compile: BuildCompileStep) -> BuildObjCopy {
    return zigbuild_add_obj_copy(build, compile.output_path + " objcopy", compile.output_path, compile.output_path + ".copy")
}
function zigbuild_compile_install_header(compile: BuildCompileStep, header: string, dest: string) -> boolean {
    if header.length() == 0 then { return false }
    lists.push(compile.installed_headers, header + "=>" + dest)
    return true
}
function zigbuild_compile_install_headers_directory(compile: BuildCompileStep, source: string, dest: string) -> boolean {
    if source.length() == 0 then { return false }
    lists.push(compile.installed_header_dirs, source + "=>" + dest)
    return true
}
function zigbuild_compile_install_config_header(compile: BuildCompileStep, header: BuildConfigHeader) -> boolean {
    lists.push(compile.installed_config_headers, header.output_dir + "/" + header.include_path)
    return true
}
function zigbuild_compile_install_library_headers(compile: BuildCompileStep) -> boolean {
    if compile.output_path.length() == 0 then { return false }
    lists.push(compile.installed_library_headers, compile.output_path)
    return true
}
function zigbuild_compile_kind_is_test(kind: string) -> boolean { return kind == "test" or kind == "test_obj" }
function zigbuild_compile_kind_to_output_mode(kind: string) -> string {
    if kind == "lib" then { return "Lib" }
    if kind == "obj" then { return "Obj" }
    return "Exe"
}
function zigbuild_compile_is_dll(compile: BuildCompileStep) -> boolean {
    return compile.kind == "lib" and compile.linkage == "dynamic" and compile.root_module.target.os == "windows"
}
function zigbuild_compile_is_dynamic_library(compile: BuildCompileStep) -> boolean {
    return compile.kind == "lib" and compile.linkage == "dynamic"
}
function zigbuild_compile_is_static_library(compile: BuildCompileStep) -> boolean {
    return compile.kind == "lib" and compile.linkage != "dynamic"
}
function zigbuild_compile_produces_implib(compile: BuildCompileStep) -> boolean {
    return zigbuild_compile_is_dll(compile)
}
function zigbuild_compile_produces_pdb_file(compile: BuildCompileStep) -> boolean {
    let target = compile.root_module.target
    if target.os != "windows" and target.os != "uefi" then { return false }
    if not compile.use_llvm then { return false }
    if compile.strip then { return false }
    if compile.root_module.optimize == "small" then { return false }
    return compile.kind == "exe" or compile.kind == "test" or zigbuild_compile_is_dynamic_library(compile)
}
function zigbuild_compile_produces_compiler_rt_dyn_lib(compile: BuildCompileStep) -> boolean {
    let os_name = compile.root_module.target.os
    if os_name != "windows" and os_name != "uefi" then { return false }
    let bundle = compile.bundle_compiler_rt or compile.kind == "exe" or zigbuild_compile_is_dynamic_library(compile)
    if bundle then { return not compile.use_llvm }
    return false
}
function zigbuild_compile_root_module_target(compile: BuildCompileStep) -> BuildTargetQuery { return compile.root_module.target }
function zigbuild_compile_depends_on_system_library(compile: BuildCompileStep, library: string) -> boolean {
    if zigbuild_contains(compile.root_module.system_libraries, library) then { return true }
    if library == "c" and compile.root_module.link_libc then { return true }
    return false
}
function zigbuild_compile_force_undefined_symbol(compile: BuildCompileStep, symbol: string) -> boolean {
    if symbol.length() == 0 then { return false }
    if not zigbuild_contains(compile.force_undefined_symbols, symbol) then {
        lists.push(compile.force_undefined_symbols, symbol)
    }
    return true
}
function zigbuild_compile_set_lib_c_file(compile: BuildCompileStep, file: string) -> boolean {
    lists.clear(compile.lib_c_files)
    if file.length() == 0 then { return false }
    lists.push(compile.lib_c_files, file)
    return true
}
function zigbuild_compile_set_linker_script(compile: BuildCompileStep, file: string) -> boolean {
    lists.clear(compile.linker_scripts)
    if file.length() == 0 then { return false }
    lists.push(compile.linker_scripts, file)
    return true
}
function zigbuild_compile_set_verbose_cc(mutable compile: BuildCompileStep, value: boolean) { compile.verbose_cc = value }
function zigbuild_compile_set_verbose_link(mutable compile: BuildCompileStep, value: boolean) { compile.verbose_link = value }
function zigbuild_compile_set_version_script(compile: BuildCompileStep, file: string) -> boolean {
    lists.clear(compile.version_scripts)
    if file.length() == 0 then { return false }
    lists.push(compile.version_scripts, file)
    return true
}

// ---------------------------------------------------------------------------
// Run step methods.

function zigbuild_run_add_arg(mutable run: BuildRunStep, arg: string) {
    run.args.push(arg)
}
function zigbuild_run_add_args(mutable run: BuildRunStep, args: [string]) {
    let mutable i = 0
    while i < args.length() {
        run.args.push(args[i])
        i += 1
    }
}
function zigbuild_run_add_file_arg(mutable run: BuildRunStep, path_text: string) {
    run.args.push(path_text)
}
function zigbuild_run_add_directory_arg(mutable run: BuildRunStep, path_text: string) {
    run.args.push(path_text)
}
function zigbuild_run_add_artifact_arg(mutable run: BuildRunStep, compile: BuildCompileStep) {
    run.args.push(compile.output_path)
}
function zigbuild_run_add_output_file_arg(mutable run: BuildRunStep, name: string) -> string {
    run.args.push(name)
    return name
}
function zigbuild_run_add_output_directory_arg(mutable run: BuildRunStep, name: string) -> string {
    run.args.push(name)
    return name
}
function zigbuild_run_add_file_content_arg(mutable run: BuildRunStep, contents: string) -> string {
    run.args.push(contents)
    return contents
}
function zigbuild_run_add_prefixed_file_arg(mutable run: BuildRunStep, prefix: string, path_text: string) {
    run.args.push(prefix + path_text)
}
function zigbuild_run_add_prefixed_directory_arg(mutable run: BuildRunStep, prefix: string, path_text: string) {
    run.args.push(prefix + path_text)
}
function zigbuild_run_add_prefixed_artifact_arg(mutable run: BuildRunStep, prefix: string, compile: BuildCompileStep) {
    run.args.push(prefix + compile.output_path)
}
function zigbuild_run_add_prefixed_output_file_arg(mutable run: BuildRunStep, prefix: string, name: string) -> string {
    run.args.push(prefix + name)
    return name
}
function zigbuild_run_add_prefixed_output_directory_arg(mutable run: BuildRunStep, prefix: string, name: string) -> string {
    run.args.push(prefix + name)
    return name
}
function zigbuild_run_add_prefixed_file_content_arg(mutable run: BuildRunStep, prefix: string, contents: string) -> string {
    run.args.push(prefix + contents)
    return contents
}
function zigbuild_run_add_passthru_args(mutable run: BuildRunStep, args: [string]) {
    zigbuild_run_add_args(run, args)
}
function zigbuild_run_set_cwd(mutable run: BuildRunStep, cwd: string) { run.cwd = cwd }
function zigbuild_run_set_name(mutable run: BuildRunStep, name: string) { run.step.name = name }
function zigbuild_run_set_environment_variable(mutable run: BuildRunStep, name: string, value: string) {
    run.env.push(name + "=" + value)
}
function zigbuild_run_remove_environment_variable(mutable run: BuildRunStep, name: string) {
    let mutable out: [string] = []
    let mutable i = 0
    while i < run.env.length() {
        if not strings.starts_with(run.env[i], name + "=") then { out.push(run.env[i]) }
        i += 1
    }
    run.env = out
}
function zigbuild_run_clear_environment(mutable run: BuildRunStep) {
    let mutable empty: [string] = []
    run.env = empty
}
function zigbuild_run_get_env_map(run: BuildRunStep) -> [string] { return run.env }
function zigbuild_run_capture_stdout(mutable run: BuildRunStep) { run.captured_stdout = true }
function zigbuild_run_capture_stderr(mutable run: BuildRunStep) { run.captured_stderr = true }
function zigbuild_run_expect_exit_code(mutable run: BuildRunStep, code: integer) {
    run.expected_exit_code = code
    run.has_term_check = true
    lists.push(run.checks, "exit:" + format.integer(code))
}
function zigbuild_run_expect_stdout_match(mutable run: BuildRunStep, text: string) -> boolean {
    run.expected_stdout_match = text
    lists.push(run.checks, "stdout_match:" + text)
    if not run.has_term_check then {
        run.has_term_check = true
        run.expected_exit_code = 0
        lists.push(run.checks, "exit:0")
    }
    if run.stdout.length() == 0 and text.length() > 0 then { return false }
    return strings.contains(run.stdout, text)
}
function zigbuild_run_expect_stderr_match(mutable run: BuildRunStep, text: string) -> boolean {
    run.expected_stderr_match = text
    lists.push(run.checks, "stderr_match:" + text)
    if run.stderr.length() == 0 and text.length() > 0 then { return false }
    return strings.contains(run.stderr, text)
}
function zigbuild_run_expect_stdout_equal(mutable run: BuildRunStep, text: string) -> boolean {
    run.expected_stdout_equal = text
    lists.push(run.checks, "stdout_equal:" + text)
    if not run.has_term_check then {
        run.has_term_check = true
        run.expected_exit_code = 0
        lists.push(run.checks, "exit:0")
    }
    return run.stdout == text
}
function zigbuild_run_expect_stderr_equal(mutable run: BuildRunStep, text: string) -> boolean {
    run.expected_stderr_equal = text
    lists.push(run.checks, "stderr_equal:" + text)
    return run.stderr == text
}
function zigbuild_run_enable_protocol_mode(mutable run: BuildRunStep) {
    run.stdio_mode = "protocol"
    run.captured_stdout = true
    run.captured_stderr = true
}
function zigbuild_run_enable_test_runner_mode(mutable run: BuildRunStep) {
    run.stdio_mode = "zig_test"
    run.captured_stdout = true
    run.captured_stderr = true
}
function zigbuild_run_has_term_check(run: BuildRunStep) -> boolean { return run.has_term_check }
function zigbuild_run_set_preopen(run: BuildRunStep, path_text: string) -> boolean {
    if path_text.length() == 0 then { return false }
    if not zigbuild_contains(run.preopens, path_text) then { lists.push(run.preopens, path_text) }
    return true
}
function zigbuild_run_add_check(run: BuildRunStep) -> BuildStep {
    lists.push(run.checks, "check")
    return run.step
}
function zigbuild_run_add_file_input(run: BuildRunStep, path_text: string) -> boolean {
    if path_text.length() == 0 then { return false }
    if not zigbuild_contains(run.file_inputs, path_text) then { lists.push(run.file_inputs, path_text) }
    return true
}
function zigbuild_run_add_third_party_enabled_arg(mutable run: BuildRunStep, name: string, enabled: boolean) {
    run.args.push(name + "=" + format.boolean(enabled))
}

// ---------------------------------------------------------------------------
// WriteFile / ConfigHeader / Options / TranslateC methods.

function zigbuild_write_file_add(mutable step: BuildWriteFile, name: string, contents: string) {
    step.path = name
    step.contents = contents
}
function zigbuild_write_file_add_copy_file(mutable step: BuildWriteFile, source: string, dest: string) {
    step.path = dest
    step.contents = source
}
function zigbuild_write_file_add_copy_directory(mutable step: BuildWriteFile, source: string, dest: string, options: string) {
    step.path = dest
    step.contents = source
}
function zigbuild_write_file_get_directory(step: BuildWriteFile) -> string {
    return path.directory_name(step.path)
}

function zigbuild_config_header_add_ident(mutable header: BuildConfigHeader, name: string) {
    header.values.push(name)
}
function zigbuild_config_header_add_value(mutable header: BuildConfigHeader, name: string, value: string) {
    header.values.push(name + "=" + value)
}
function zigbuild_config_header_add_values(mutable header: BuildConfigHeader, values: [string]) {
    let mutable i = 0
    while i < values.length() {
        header.values.push(values[i])
        i += 1
    }
}
function zigbuild_config_header_get_output_dir(header: BuildConfigHeader) -> string { return header.output_dir }
function zigbuild_config_header_get_output_file(header: BuildConfigHeader) -> string { return header.include_path }
function zigbuild_config_header_style_get_path(style: string) -> string {
    if style == "blank" or style == "nasm" then { return "" }
    return style
}

function zigbuild_options_add_option(mutable options: BuildOptions, name: string, value: string) {
    options.values.push(name + "=" + value)
}
function zigbuild_options_add_option_path(mutable options: BuildOptions, name: string, path_text: string) {
    options.values.push(name + "=" + path_text)
}
function zigbuild_options_add_option_path_directory(mutable options: BuildOptions, name: string, path_text: string) {
    options.values.push(name + "=" + path_text)
}
function zigbuild_options_add_option_path_untracked(mutable options: BuildOptions, name: string, path_text: string) {
    options.values.push(name + "=" + path_text)
}
function zigbuild_options_get_output(options: BuildOptions) -> BuildModule { return options.root_module }
function zigbuild_options_create_module(build: BuildGraph, options: BuildOptions) -> BuildModule { return options.root_module }

function zigbuild_translate_c_add_include_path(mutable step: BuildTranslateC, dir: string) {
    zigbuild_push_unique(step.include_dirs, dir)
}
function zigbuild_translate_c_add_system_include_path(mutable step: BuildTranslateC, dir: string) {
    zigbuild_push_unique(step.include_dirs, dir)
}
function zigbuild_translate_c_add_after_include_path(mutable step: BuildTranslateC, dir: string) {
    zigbuild_push_unique(step.include_dirs, dir)
}
function zigbuild_translate_c_add_c_flags(mutable step: BuildTranslateC, flags: [string]) {
    let mutable i = 0
    while i < flags.length() {
        step.c_flags.push(flags[i])
        i += 1
    }
}
function zigbuild_translate_c_define_c_macro(mutable step: BuildTranslateC, name: string, value: string) {
    step.macros.push(name + "=" + value)
}
function zigbuild_translate_c_define_c_macro_raw(mutable step: BuildTranslateC, text: string) {
    step.macros.push(text)
}
function zigbuild_translate_c_link_system_library(mutable step: BuildTranslateC, name: string, strategy: string) {
    zigbuild_push_unique(step.system_libraries, name)
}
function zigbuild_translate_c_get_output(step: BuildTranslateC) -> string { return step.output_path }
function zigbuild_translate_c_create_module(build: BuildGraph, step: BuildTranslateC) -> BuildModule { return step.root_module }
function zigbuild_translate_c_add_module(build: BuildGraph, step: BuildTranslateC, root_module: BuildModule) {
    zigbuild_push_unique(step.include_dirs, root_module.name)
}
function zigbuild_translate_c_add_config_header(mutable step: BuildTranslateC, header: BuildConfigHeader) {
    zigbuild_push_unique(step.include_dirs, header.include_path)
}
function zigbuild_translate_c_add_check_file(mutable step: BuildTranslateC, file: string) -> boolean {
    if file.length() == 0 then { return false }
    if not zigbuild_contains(step.check_files, file) then { lists.push(step.check_files, file) }
    return true
}
function zigbuild_translate_c_add_framework_path(mutable step: BuildTranslateC, dir: string) {
    zigbuild_push_unique(step.include_dirs, dir)
}
function zigbuild_translate_c_add_system_framework_path(mutable step: BuildTranslateC, dir: string) {
    zigbuild_push_unique(step.include_dirs, dir)
}

function zigbuild_obj_copy_add_section(mutable copy: BuildObjCopy, name: string, contents: string) -> boolean {
    if name.length() == 0 then { return false }
    let entry = name + "=" + contents
    let mutable i = 0
    while i < copy.sections.length() {
        if strings.starts_with(copy.sections[i], name + "=") then {
            copy.sections[i] = entry
            return true
        }
        i += 1
    }
    copy.sections.push(entry)
    return true
}
function zigbuild_obj_copy_update_section(mutable copy: BuildObjCopy, name: string, contents: string) -> boolean {
    if name.length() == 0 then { return false }
    let entry = name + "=" + contents
    let mutable i = 0
    while i < copy.sections.length() {
        if strings.starts_with(copy.sections[i], name + "=") then {
            copy.sections[i] = entry
            return true
        }
        i += 1
    }
    return false
}
function zigbuild_obj_copy_get_output(copy: BuildObjCopy) -> string { return copy.output }
function zigbuild_obj_copy_get_output_separated_debug(copy: BuildObjCopy) -> string { return copy.output + ".debug" }

function zigbuild_find_program_create(build: BuildGraph, name: string) -> BuildFindProgram {
    let found = process.which(name)
    let mutable resolved = ""
    when found is {
        Result.ok(value: p) => { resolved = p }
        Result.error(problem: ignored) => { resolved = "" }
    }
    let mutable result = zigbuild_add_find_program(build, "find " + name, name)
    result.result = resolved
    return result
}

function zigbuild_install_step_create(build: BuildGraph, name: string, source: string, dest: string) -> BuildInstallStep {
    return zigbuild_add_install_file(build, name, source, dest)
}

function zigbuild_update_source_files_add_bytes_to_source(mutable step: BuildWriteFile, name: string, contents: string) {
    step.path = name
    step.contents = contents
}
function zigbuild_update_source_files_add_copy_file_to_source(mutable step: BuildWriteFile, source: string, dest: string) {
    step.path = dest
    step.contents = source
}

// ---------------------------------------------------------------------------
// Configuration Wip serialization helpers.

function zigbuild_wip_init() -> BuildWip {
    return BuildWip(data: "", count: 0)
}
function zigbuild_wip_add_bytes(mutable wip: BuildWip, data: Bytes) {
    let text = bytes.to_string(data)
    when text is {
        Result.ok(value: s) => { wip.data = wip.data + s }
        Result.error(problem: ignored) => { }
    }
    wip.count += 1
}
function zigbuild_wip_add_string(mutable wip: BuildWip, text: string) {
    wip.data = wip.data + text
    wip.count += 1
}
function zigbuild_wip_add_string_list(mutable wip: BuildWip, items: [string]) {
    wip.data = wip.data + strings.join(items, ",")
    wip.count += 1
}
function zigbuild_wip_add_optional_string(mutable wip: BuildWip, text: string) {
    zigbuild_wip_add_string(wip, text)
}
function zigbuild_wip_add_semver(mutable wip: BuildWip, major: integer, minor: integer, patch: integer) {
    zigbuild_wip_add_string(wip, format.integer(major) + "." + format.integer(minor) + "." + format.integer(patch))
}
function zigbuild_wip_add_target(mutable wip: BuildWip, arch: string, os_name: string, abi: string) {
    zigbuild_wip_add_string(wip, arch + "-" + os_name + "-" + abi)
}
function zigbuild_wip_add_target_query(mutable wip: BuildWip, query: BuildTargetQuery) {
    zigbuild_wip_add_string(wip, zigbuild_target_triple(query))
}
function zigbuild_wip_eql(first: BuildWip, second: BuildWip) -> boolean {
    return first.data == second.data
}
function zigbuild_wip_hash(wip: BuildWip) -> string {
    let hashed = crypto.sha256(bytes.from_string(wip.data))
    return hex.encode(hashed, false)
}
function zigbuild_wip_string_slice(wip: BuildWip) -> string { return wip.data }
function zigbuild_wip_deinit(mutable wip: BuildWip) {
    wip.data = ""
    wip.count = 0
}
function zigbuild_wip_write(wip: BuildWip, path_text: string) -> boolean {
    let written = filesystem.write_text(path_text, wip.data)
    when written is {
        Result.ok(value: ignored) => { return true }
        Result.error(problem: ignored) => { return false }
    }
    return false
}

function zigbuild_configuration_load(name: string, root_path: string) -> BuildConfiguration {
    let mutable steps: [string] = []
    let mutable packages: [string] = []
    return BuildConfiguration(name: name, root_path: root_path, steps: steps, packages: packages)
}

function zigbuild_configuration_load_file(path_text: string) -> Result<string, Error> {
    return filesystem.read_text(path_text)
}

function zigbuild_configuration_store_bits(value: string) -> Bytes {
    return bytes.from_string(value)
}

function zigbuild_configuration_extra_data(value: string) -> string { return value }

function zigbuild_cache_bin_to_hex(data: Bytes) -> string { return hex.encode(data, false) }
function zigbuild_cache_hasher_init() -> integer { return 0 }
function zigbuild_cache_add_prefix(prefix: string, name: string) -> string { return path.join([prefix, name]) }

function zigbuild_hash_helper_add_optional(current: string, value: string) -> string {
    if value.length() > 0 then { return current + ":" + value }
    return current + ":null"
}
function zigbuild_hash_helper_add_optional_bytes(current: string, data: Bytes) -> string {
    let text = hex.encode(data, false)
    return current + ":" + text
}
function zigbuild_hash_helper_add_optional_list_of_bytes(current: string, items: [Bytes]) -> string {
    let mutable out = current
    let mutable i = 0
    while i < items.length() {
        out = out + ":" + hex.encode(items[i], false)
        i += 1
    }
    return out
}
function zigbuild_hash_helper_peek(current: string) -> string { return current }

function zigbuild_manifest() -> BuildManifest {
    let mutable entries: [string] = []
    return BuildManifest(entries: entries, digest: "", finalized: false)
}
function zigbuild_manifest_add_input_path(mutable manifest: BuildManifest, path_text: string) {
    manifest.entries.push(path_text)
}
function zigbuild_manifest_add_input_path_optional(mutable manifest: BuildManifest, path_text: string) {
    manifest.entries.push(path_text)
}
function zigbuild_manifest_add_input_dep_file(mutable manifest: BuildManifest, path_text: string) {
    manifest.entries.push(path_text)
}
function zigbuild_manifest_add_discovered_path(mutable manifest: BuildManifest, path_text: string) {
    manifest.entries.push(path_text)
}
function zigbuild_manifest_add_discovered_manifest(mutable manifest: BuildManifest, path_text: string) {
    manifest.entries.push(path_text)
}
function zigbuild_manifest_add_discovered_dep_file(mutable manifest: BuildManifest, path_text: string) {
    manifest.entries.push(path_text)
}
function zigbuild_manifest_check(mutable manifest: BuildManifest) -> boolean {
    let mutable ok = true
    let mutable i = 0
    while i < manifest.entries.length() {
        if not filesystem.exists(manifest.entries[i]) then { ok = false }
        i += 1
    }
    manifest.finalized = true
    manifest.digest = zigbuild_wip_hash(BuildWip(data: strings.join(manifest.entries, "\n"), count: manifest.entries.length()))
    return ok
}
function zigbuild_manifest_check_progressless(mutable manifest: BuildManifest) -> boolean { return zigbuild_manifest_check(manifest) }
function zigbuild_manifest_finalize(mutable manifest: BuildManifest) { manifest.finalized = true }
function zigbuild_manifest_hit_digest(manifest: BuildManifest) -> string { return manifest.digest }
function zigbuild_manifest_hit_digest_hex(manifest: BuildManifest) -> string { return manifest.digest }
function zigbuild_manifest_miss_digest(manifest: BuildManifest) -> string { return manifest.digest }
function zigbuild_manifest_miss_digest_hex(manifest: BuildManifest) -> string { return manifest.digest }
function zigbuild_manifest_deinit(mutable manifest: BuildManifest) {
    lists.clear(manifest.entries)
    manifest.digest = ""
    manifest.finalized = false
}

function zigbuild_abi_weight_value(weight: integer) -> integer { return weight }
function zigbuild_abi_fuzz_slice_from_slice(data: Bytes) -> Bytes { return bytes.copy(data) }
function zigbuild_abi_fuzz_slice_to_slice(data: Bytes) -> Bytes { return bytes.copy(data) }
function zigbuild_abi_fuzz_mut_slice_from_slice(data: Bytes) -> Bytes { return bytes.copy(data) }
function zigbuild_abi_fuzz_mut_slice_to_slice(data: Bytes) -> Bytes { return bytes.copy(data) }
function zigbuild_abi_fuzz_weights_from_slice(data: Bytes) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < bytes.length(data) {
        out.push(_runtime_bytes_get(data, i))
        i += 1
    }
    return out
}
function zigbuild_abi_fuzz_weights_to_slice(weights: [integer]) -> Bytes {
    let mutable out = bytes.new(weights.length())
    let mutable i = 0
    while i < weights.length() {
        bytes.append(out, weights[i] % 256)
        i += 1
    }
    return out
}
function zigbuild_abi_fuzz_weight_range_at_most(weight: integer, maximum: integer) -> integer {
    if maximum <= 0 then { return 0 }
    return weight % (maximum + 1)
}
function zigbuild_abi_fuzz_weight_range_less_than(weight: integer, bound: integer) -> integer {
    if bound <= 0 then { return 0 }
    return weight % bound
}

function zigbuild_optional_string_init(text: string) -> string { return text }
function zigbuild_optional_string_slice(text: string) -> string { return text }
function zigbuild_optional_string_unwrap(text: string) -> string { return text }
function zigbuild_string_slice(text: string) -> string { return text }
function zigbuild_bytes_slice(data: Bytes) -> Bytes { return bytes.slice(data, 0, bytes.length(data)) }
function zigbuild_defaulting_bool_init(value: boolean) -> boolean { return value }
function zigbuild_defaulting_bool_to_bool(value: boolean) -> boolean { return value }
function zigbuild_alignment_init(value: integer) -> integer { return value }
function zigbuild_alignment_to_bytes(value: integer) -> integer { return value }
function zigbuild_max_rss_from_bytes(value: integer) -> integer { return value }
function zigbuild_max_rss_to_bytes(value: integer) -> integer { return value }
function zigbuild_index_get<T>(items: [T], index: integer) -> T { return items[index] }
function zigbuild_index_slice<T>(items: [T]) -> [T] { return zigbuild_copy_generic(items) }
function zigbuild_copy_generic<T>(items: [T]) -> [T] {
    let mutable out: [T] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}
function zigbuild_index_unwrap(index: integer) -> integer { return index }
function zigbuild_index_init(value: integer) -> integer { return value }
function zigbuild_optional_index_unwrap(index: integer) -> integer { return index }
function zigbuild_target_query_text_init(text: string) -> string { return text }
function zigbuild_target_query_text_unwrap(text: string) -> string { return text }
function zigbuild_target_query_unwrap_target(query: BuildTargetQuery) -> string { return zigbuild_target_triple(query) }
function zigbuild_generated_file_index_init(value: integer) -> integer { return value }
function zigbuild_generated_file_index_unwrap(value: integer) -> integer { return value }
function zigbuild_install_dest_dir_init_custom(path_text: string) -> string { return path_text }
function zigbuild_install_dest_dir_unpack(path_text: string) -> string { return path_text }

function zigbuild_graph_add_bytes(mutable build: BuildGraph, text: string) -> integer {
    let index = build.strings.length()
    build.strings.push(text)
    return index
}
function zigbuild_graph_add_bytes_list(mutable build: BuildGraph, items: [string]) -> integer {
    let index = build.strings.length()
    let mutable i = 0
    while i < items.length() {
        build.strings.push(items[i])
        i = i + 1
    }
    return index
}
function zigbuild_graph_add_string(mutable build: BuildGraph, text: string) -> integer {
    return zigbuild_graph_add_bytes(build, text)
}
function zigbuild_graph_add_generated_file(mutable build: BuildGraph, value: string) -> integer {
    return zigbuild_graph_add_bytes(build, value)
}
function zigbuild_graph_cwd_relative_path(build: BuildGraph, value: string) -> string {
    return path.clean(value)
}
function zigbuild_graph_dupe_path(build: BuildGraph, value: string) -> string {
    return strings.clone(value)
}
function zigbuild_graph_dupe_string(build: BuildGraph, value: string) -> string {
    return strings.clone(value)
}
function zigbuild_graph_dupe_strings(build: BuildGraph, items: [string]) -> [string] {
    return zigbuild_copy_generic(items)
}
function zigbuild_graph_path(build: BuildGraph, parts: [string]) -> string {
    return path.clean(path.join(parts))
}
function zigbuild_graph_poison_cache(build: BuildGraph) -> BuildCachePoison {
    return BuildCachePoison(poisoned: true)
}
function zigbuild_dependency_artifact(dep: BuildGraph, name: string) -> BuildGraph {
    return dep
}
function zigbuild_dependency_module(dep: BuildGraph, name: string) -> BuildGraph {
    return dep
}
function zigbuild_dependency_named_lazy_path(dep: BuildGraph, name: string) -> string {
    return name
}
function zigbuild_dependency_named_write_files(dep: BuildGraph, name: string) -> BuildGraph {
    return dep
}
function zigbuild_dependency_path(dep: BuildGraph) -> string {
    return dep.name
}

function zigbuild_graph_alloc() -> BuildGraph {
    return BuildGraph(name: "", steps: [], modules: [], next_id: 0, install_step: "", uninstall_step: "", strings: [], package_hash: "")
}

function zigbuild_package_options_sort(names: [string]) -> [string] {
    return sort.strings(names)
}
