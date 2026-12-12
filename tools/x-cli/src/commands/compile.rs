use crate::pipeline;
use crate::utils;
use x_codegen::CodeGenerator;
use x_codegen::Target;
use x_codegen_csharp::{CSharpBackend, CSharpConfig};
use x_codegen_erlang::{ErlangBackend, ErlangBackendConfig};
use x_codegen_java::{JavaBackend, JavaConfig};
use x_codegen_llvm::{LlvmBackend, LlvmBackendConfig};
use x_codegen_native::{NativeBackend, NativeBackendConfig};
use x_codegen_python::{PythonBackend, PythonBackendConfig};
use x_codegen_rust::{RustBackend, RustBackendConfig};
use x_codegen_swift::{SwiftBackend, SwiftBackendConfig};
use x_codegen_typescript::{TypeScriptBackend, TypeScriptBackendConfig};
use x_codegen_zig::{ZigBackend, ZigBackendConfig, ZigTarget};

/// 捆绑的 C 运行时源码（与 native 目标文件一并编译链接）。
const X_RUNTIME_SRC: &str = include_str!("../../../../library/runtime/xrt.c");
const X_RUNTIME_HDR: &str = include_str!("../../../../library/runtime/xrt.h");

/// 把 `--target` 字符串解析为 Native 后端的 (架构, 操作系统)。
/// 返回 None 表示这不是一个 Native 三元组（应交给其它后端处理）。
fn parse_native_triple(
    t: &str,
) -> Option<(x_codegen_native::TargetArch, x_codegen_native::TargetOS)> {
    use x_codegen_native::{TargetArch, TargetOS};

    if t == "native" {
        let arch = match std::env::consts::ARCH {
            "x86_64" => TargetArch::X86_64,
            "aarch64" => TargetArch::AArch64,
            "riscv64" => TargetArch::RiscV64,
            _ => TargetArch::X86_64,
        };
        let os = match std::env::consts::OS {
            "linux" => TargetOS::Linux,
            "macos" => TargetOS::MacOS,
            "windows" => TargetOS::Windows,
            _ => TargetOS::Linux,
        };
        return Some((arch, os));
    }

    let lower = t.to_lowercase();
    let arch = if lower.starts_with("x86_64") || lower.starts_with("amd64") {
        TargetArch::X86_64
    } else if lower.starts_with("aarch64") || lower.starts_with("arm64") {
        TargetArch::AArch64
    } else if lower.starts_with("riscv64") {
        TargetArch::RiscV64
    } else {
        return None;
    };

    let os = if lower.contains("linux") {
        TargetOS::Linux
    } else if lower.contains("darwin") || lower.contains("macos") || lower.contains("apple") {
        TargetOS::MacOS
    } else if lower.contains("windows") || lower.contains("win32") || lower.contains("mingw") {
        TargetOS::Windows
    } else {
        // 仅给出架构（如 "aarch64"）时默认 Linux
        TargetOS::Linux
    };

    Some((arch, os))
}

/// 把 (arch, os) 映射为 `zig cc -target <triple>` 使用的 Zig 三元组
fn zig_cc_triple(arch: x_codegen_native::TargetArch, os: x_codegen_native::TargetOS) -> String {
    use x_codegen_native::{TargetArch, TargetOS};
    let a = match arch {
        TargetArch::X86_64 => "x86_64",
        TargetArch::AArch64 => "aarch64",
        TargetArch::RiscV64 => "riscv64",
        TargetArch::Wasm32 => "wasm32",
    };
    match os {
        // 交叉 Linux 用 musl 以便静态链接（qemu-user 可直接运行，无需目标 sysroot）
        TargetOS::Linux => format!("{}-linux-musl", a),
        TargetOS::MacOS => format!("{}-macos", a),
        TargetOS::Windows => format!("{}-windows-gnu", a),
    }
}

/// Host [`x_abi::TargetSpec`] used by `--emit xir-legal`.
fn host_target_spec() -> x_abi::TargetSpec {
    if cfg!(target_pointer_width = "32") {
        x_abi::TargetSpec::wasm32_wasi()
    } else if cfg!(target_os = "windows") {
        x_abi::TargetSpec::x86_64_windows()
    } else if cfg!(target_arch = "aarch64") {
        x_abi::TargetSpec::aarch64_linux()
    } else {
        x_abi::TargetSpec::x86_64_linux()
    }
}

/// 获取当前主机平台的目标三元组
fn get_host_target_triple() -> &'static str {
    let arch = std::env::consts::ARCH;
    let os = std::env::consts::OS;
    match (arch, os) {
        ("x86_64", "macos") => "x86_64-apple-darwin",
        ("x86_64", "linux") => "x86_64-pc-linux-gnu",
        ("x86_64", "windows") => "x86_64-pc-windows-msvc",
        ("aarch64", "macos") => "arm64-apple-darwin",
        ("aarch64", "linux") => "aarch64-unknown-linux-gnu",
        ("aarch64", "windows") => "aarch64-pc-windows-msvc",
        _ => "x86_64-pc-linux-gnu",
    }
}

/// Shared lowering used by every XIR path (`--emit *-xir` and the
/// flag-gated `--xir` main path): MIR → SSA → Perceus → verified XIR.
fn pipeline_to_xir(
    output: &pipeline::PipelineOutput,
) -> Result<(x_xir::Context, x_xir::Module), String> {
    let ssa = x_mir::lower_mir_to_ssa(&output.mir).map_err(|e| format!("SSA 构建失败: {}", e))?;
    x_mir::verify_ssa(&ssa).map_err(|errors| {
        format!(
            "SSA 验证失败:\n{}",
            errors
                .into_iter()
                .map(|error| error.to_string())
                .collect::<Vec<_>>()
                .join("\n")
        )
    })?;
    let insertion = x_mir::insert_perceus_ops(&ssa);
    x_mir::verify_ssa(&insertion.module).map_err(|errors| {
        format!(
            "Perceus 插入后 SSA 验证失败:\n{}",
            errors
                .into_iter()
                .map(|error| error.to_string())
                .collect::<Vec<_>>()
                .join("\n")
        )
    })?;
    x_mir::verify_rc(&insertion.module).map_err(|errors| {
        format!(
            "Perceus 插入后 RC 验证失败:\n{}",
            errors
                .into_iter()
                .map(|error| error.to_string())
                .collect::<Vec<_>>()
                .join("\n")
        )
    })?;
    let mut context = x_xir::Context::new();
    let module = x_xir::lower_mir_module_with_ssa(&mut context, &output.mir, &insertion.module)
        .map_err(|e| format!("XIR 构建失败: {}", e))?;
    x_xir::verify_module(&context, &module).map_err(|errors| {
        format!(
            "XIR 验证失败:\n{}",
            errors
                .into_iter()
                .map(|error| error.to_string())
                .collect::<Vec<_>>()
                .join("\n")
        )
    })?;
    Ok((context, module))
}

/// The experimental XIR main path (`--xir`): drive a registered XIR
/// backend (legalize → emit → link) instead of the LIR pipeline.
/// The Tier1 native/zig/llvm backends are wired up; anything outside
/// their scalar subset is a hard error, never a silent fallback.
fn compile_via_xir(
    pipeline_output: &pipeline::PipelineOutput,
    parsed_target: Target,
    _target_str: Option<&str>,
    out_path: &str,
    no_link: bool,
    release: bool,
) -> Result<(), String> {
    use x_codegen::{BackendRegistry, LinkOptions};

    let target_spec = host_target_spec();
    let (mut context, mut module) = pipeline_to_xir(pipeline_output)?;

    let mut registry = BackendRegistry::new();
    let backend_name = match parsed_target {
        Target::Native => {
            let config = x_codegen_native::xir::NativeXirConfig::from_target(&target_spec)
                .map_err(|e| format!("Native XIR 目标不支持: {}", e))?;
            registry.register(
                "native",
                x_codegen_native::xir::NativeXirBackend::new(config),
            );
            "native"
        }
        Target::Zig => {
            registry.register("zig", x_codegen_zig::xir::ZigXirBackend);
            "zig"
        }
        Target::Llvm => {
            registry.register("llvm", x_codegen_llvm::xir::LlvmXirBackend);
            "llvm"
        }
        _ => {
            return Err("--xir 目前仅支持 --target native/zig/llvm".to_string());
        }
    };

    let backend = registry
        .get_mut(backend_name)
        .ok_or_else(|| format!("XIR 后端未注册: {backend_name}"))?;
    backend
        .legalize(&mut context, &mut module, &target_spec)
        .map_err(|e| format!("XIR 合法化失败: {}", e))?;
    let mut sink: Vec<u8> = Vec::new();
    let output = backend
        .emit(&context, &module, &mut sink)
        .map_err(|e| format!("XIR 发射失败: {}", e))?;
    let artifact = output
        .primary
        .ok_or_else(|| "XIR 发射未产生工件".to_string())?;

    match parsed_target {
        Target::Native => {
            let mut output_path = std::path::PathBuf::from(out_path);
            let obj_ext = if target_spec.os == x_abi::Os::Windows {
                "obj"
            } else {
                "o"
            };
            if no_link {
                output_path.set_extension(obj_ext);
                std::fs::write(&output_path, &artifact.bytes)
                    .map_err(|e| format!("无法写入目标文件 {}: {}", output_path.display(), e))?;
                eprintln!("编译成功(XIR): {}", output_path.display());
                return Ok(());
            }
            if target_spec.os == x_abi::Os::Windows && output_path.extension().is_none() {
                output_path.set_extension("exe");
            }
            let backend = registry
                .get_mut(backend_name)
                .ok_or_else(|| format!("XIR 后端未注册: {backend_name}"))?;
            backend
                .link(
                    &[artifact],
                    &output_path,
                    &LinkOptions {
                        target: target_spec,
                        optimize: release,
                        debug_info: !release,
                        libraries: Vec::new(),
                    },
                )
                .map_err(|e| format!("XIR 链接失败: {}", e))?;
            eprintln!("编译成功(XIR): {}", output_path.display());
            Ok(())
        }
        Target::Zig => {
            let mut output_path = std::path::PathBuf::from(out_path);
            if cfg!(windows) && output_path.extension().is_none() {
                output_path.set_extension("exe");
            }
            let zig_code = String::from_utf8(artifact.bytes)
                .map_err(|e| format!("Zig XIR 源码不是 UTF-8: {}", e))?;
            if no_link {
                let source_path = output_path.with_extension("zig");
                std::fs::write(&source_path, &zig_code)
                    .map_err(|e| format!("无法写入 Zig 源码 {}: {}", source_path.display(), e))?;
                eprintln!("编译成功(XIR): {}", source_path.display());
                return Ok(());
            }
            let backend = ZigBackend::new(ZigBackendConfig {
                output_dir: None,
                optimize: release,
                debug_info: !release,
                target: ZigTarget::Native,
            });
            backend
                .compile_zig_code(&zig_code, &output_path)
                .map_err(|e| format!("Zig编译失败: {}", e))?;
            eprintln!("编译成功(XIR): {}", output_path.display());
            Ok(())
        }
        Target::Llvm => {
            let mut output_path = std::path::PathBuf::from(out_path);
            if cfg!(windows) && output_path.extension().is_none() {
                output_path.set_extension("exe");
            }
            let llvm_ir = String::from_utf8(artifact.bytes)
                .map_err(|e| format!("LLVM XIR 文本不是 UTF-8: {}", e))?;
            // 与 LIR 路径一致：无论是否链接都保留 .ll，便于检查发射结果。
            let ll_path = output_path.with_extension("ll");
            std::fs::write(&ll_path, llvm_ir.as_bytes())
                .map_err(|e| format!("无法写入 LLVM IR {}: {}", ll_path.display(), e))?;
            if no_link {
                eprintln!("编译成功(XIR): {}", ll_path.display());
                return Ok(());
            }
            // LLVM 文本后端不实现 link（`Backend::link` 为 Unsupported）；
            // 这里用 zig 内置 clang 直接编译链接，与 conformance 的
            // LlvmXirOracle 同一路径，无需本机安装 LLVM/clang。
            let (arch, os) = parse_native_triple("native")
                .ok_or_else(|| "无法确定宿主目标三元组".to_string())?;
            let triple = zig_cc_triple(arch, os);
            let zig = which::which("zig")
                .map_err(|_| "XIR LLVM 链接需要 zig（未找到，请安装 Zig 0.16+）".to_string())?;
            let mut cmd = std::process::Command::new(&zig);
            cmd.arg("cc").arg("-target").arg(&triple);
            // Linux 交叉目标用 musl：静态链接后可直接在宿主执行（与
            // native 的 link_object_zig 同一约定）。
            if os == x_codegen_native::TargetOS::Linux {
                cmd.arg("-static");
            }
            let out = cmd
                .arg(if release { "-O2" } else { "-O0" })
                .arg(&ll_path)
                .arg("-o")
                .arg(&output_path)
                .output()
                .map_err(|e| format!("运行 zig cc 失败: {}", e))?;
            if !out.status.success() {
                return Err(format!(
                    "LLVM IR 编译链接失败 (target {}):\n{}",
                    triple,
                    String::from_utf8_lossy(&out.stderr).trim()
                ));
            }
            eprintln!("编译成功(XIR): {}", output_path.display());
            Ok(())
        }
        _ => Err("--xir 目前仅支持 --target native/zig/llvm".to_string()),
    }
}

#[allow(unused_variables)]
pub fn exec(
    file: &str,
    output: Option<&str>,
    emit: Option<&str>,
    no_link: bool,
    release: bool,
    target: Option<&str>,
    print_ir_after_all: bool,
    via_xir: bool,
) -> Result<(), String> {
    let content =
        std::fs::read_to_string(file).map_err(|e| format!("无法读取文件 {}: {}", file, e))?;

    if print_ir_after_all
        && !matches!(
            emit.map(str::to_ascii_lowercase).as_deref(),
            Some("xir" | "xir-legal")
        )
    {
        return Err("--print-ir-after-all 目前需要与 --emit xir 或 xir-legal 一起使用".to_string());
    }

    if via_xir && emit.is_some() {
        return Err("--xir 不能与 --emit 同时使用".to_string());
    }

    if let Some(stage) = emit {
        return emit_stage(file, &content, stage, print_ir_after_all);
    }

    let out_path = output.unwrap_or_else(|| file.strip_suffix(".x").unwrap_or(file));

    // Parse target
    let parsed_target = match target {
        // Native 后端直出 ELF，仅 Linux x86_64 可靠；其它主机默认走最成熟的
        // Zig 后端（生成的 Zig 源码由本机 zig 编译）。
        None if !cfg!(target_os = "linux") => Target::Zig,
        None | Some("native") => Target::Native,
        Some("wasm" | "wasm32-wasi" | "wasm32-freestanding") => Target::Zig,
        Some("ts" | "typescript") => Target::TypeScript,
        Some("zig") => Target::Zig,
        Some("erlang" | "erl") => Target::Erlang,
        Some("llvm" | "ll") => Target::Llvm,
        Some("rust" | "rs") => Target::Rust,
        Some("python" | "py") => Target::Python,
        Some("java") => Target::Java,
        Some("csharp" | "cs" | "dotnet" | "net") => Target::CSharp,
        Some("swift") => Target::Swift,
        Some(t) => {
            if let Some(t) = Target::from_str(t) {
                t
            } else if parse_native_triple(t).is_some() {
                // 形如 x86_64-linux / aarch64-linux / riscv64-linux / *-macos / *-windows
                Target::Native
            } else {
                return Err(format!(
                    "未知目标平台: {}（支持: native, <arch>-<os> 三元组, wasm, wasm32-wasi, wasm32-freestanding, zig, ts/typescript, erlang/erl, python/py, rust/rs, java, csharp/cs/dotnet, swift）",
                    t
                ));
            }
        }
    };

    // Run the full compiler pipeline: source → imports/prelude → AST → HIR → MIR → LIR
    let project_dir = std::path::Path::new(file)
        .parent()
        .unwrap_or_else(|| std::path::Path::new("."));
    let pipeline_output = pipeline::run_pipeline_with_options(
        &content,
        project_dir,
        &if via_xir {
            // The XIR emitters consume the default (boxed) MIR shape, same
            // as the `--emit *-xir` debug path.
            pipeline::PipelineOptions::default()
        } else {
            pipeline::PipelineOptions {
                // Typed list primitives are understood by the native and Zig
                // backends; other targets keep the boxed `__index__` path.
                typed_lists: matches!(parsed_target, Target::Native | Target::Zig),
                // Loop string builders link against x_sb_* in xrt.c.
                string_builder: matches!(parsed_target, Target::Native | Target::Zig),
                // Compiler-generated objects come from the runtime bump arena.
                arena_alloc: matches!(parsed_target, Target::Native | Target::Zig),
            }
        },
    )?;

    if via_xir {
        return compile_via_xir(
            &pipeline_output,
            parsed_target,
            target,
            &out_path,
            no_link,
            release,
        );
    }

    // All backends use the full pipeline via LIR
    match parsed_target {
        // ── Native 后端 - LIR 直出机器码（可重定位 ELF），仅用系统链接器 ──────
        Target::Native => {
            use x_codegen_native::{OutputFormat, TargetOS};

            // 解析目标三元组 →(arch, os)；默认主机
            let triple_str = target.unwrap_or("native");
            let (arch, os) = parse_native_triple(triple_str)
                .ok_or_else(|| format!("无法解析 Native 目标三元组: {}", triple_str))?;

            // 是否为交叉编译：目标三元组必须与主机架构和主机 OS 都一致。
            // （此前把 "native" 无条件视为主机，导致 Windows 上生成的 COFF
            //   目标文件被交给 Linux 链接路径处理。）
            let host_os = match std::env::consts::OS {
                "linux" => TargetOS::Linux,
                "macos" => TargetOS::MacOS,
                "windows" => TargetOS::Windows,
                _ => TargetOS::Linux,
            };
            let is_host = arch_matches_host(arch) && os == host_os;

            let mut backend = NativeBackend::new(NativeBackendConfig {
                output_dir: None,
                optimize: release,
                debug_info: !release,
                arch,
                format: OutputFormat::ObjectFile,
                os,
            });

            let codegen_output = backend
                .generate_from_lir(&pipeline_output.lir)
                .map_err(|e| format!("Native 代码生成失败: {}", e))?;

            let obj_bytes = &codegen_output.files[0].content;

            // 目标文件扩展名按 OS
            let obj_ext = if os == TargetOS::Windows { "obj" } else { "o" };
            let temp = tempfile::tempdir().map_err(|e| format!("无法创建链接临时目录: {e}"))?;
            let temp_dir = temp.path();
            let obj_path = temp_dir.join(format!("x_native_output.{}", obj_ext));
            std::fs::write(&obj_path, obj_bytes).map_err(|e| format!("无法写入目标文件: {}", e))?;
            // 调试辅助：保留本次生成的目标文件（含符号表）。
            if let Ok(keep) = std::env::var("X_KEEP_OBJ") {
                let _ = std::fs::write(&keep, obj_bytes);
            }

            // 输出路径：Windows 目标补 .exe
            let mut output_path = std::path::PathBuf::from(out_path);
            if os == TargetOS::Windows && output_path.extension().is_none() {
                output_path.set_extension("exe");
            }

            if is_host && which::which("clang").is_ok() {
                link_host_object(&obj_path, &output_path, release)?;
            } else {
                let runtime_path = temp_dir.join("xrt.c");
                std::fs::write(temp_dir.join("xrt.h"), X_RUNTIME_HDR)
                    .and_then(|_| std::fs::write(&runtime_path, X_RUNTIME_SRC))
                    .map_err(|e| format!("无法写入运行时源码: {e}"))?;
                if is_host && cfg!(target_os = "linux") {
                    link_object_linux(&obj_path, &output_path, &runtime_path, release)?;
                } else {
                    link_object_zig(&obj_path, &output_path, arch, os, &runtime_path, release)?;
                }
            }

            #[cfg(unix)]
            {
                use std::os::unix::fs::PermissionsExt;
                if let Ok(meta) = std::fs::metadata(&output_path) {
                    let mut perms = meta.permissions();
                    perms.set_mode(perms.mode() | 0o755);
                    let _ = std::fs::set_permissions(&output_path, perms);
                }
            }

            let _ = std::fs::remove_file(&obj_path);

            eprintln!("编译成功: {}", output_path.display());
        }
        // ── Zig-based targets (Native + Wasm) ────────────────────────────────
        Target::Zig => {
            let zig_target = match target {
                None | Some("native") => ZigTarget::Native,
                Some("wasm" | "wasm32-wasi") => ZigTarget::Wasm32Wasi,
                Some("wasm32-freestanding") => ZigTarget::Wasm32Freestanding,
                _ => ZigTarget::Native,
            };
            let mut backend = ZigBackend::new(ZigBackendConfig {
                output_dir: None,
                optimize: release,
                debug_info: !release,
                target: zig_target,
            });
            let codegen_output = backend
                .generate_from_lir(&pipeline_output.lir)
                .map_err(|e| format!("Zig代码生成失败: {}", e))?;

            let zig_code = String::from_utf8_lossy(&codegen_output.files[0].content);
            let mut output_path = std::path::PathBuf::from(out_path);
            // Windows 原生目标需要 .exe 后缀，否则 CreateProcess 无法直接执行。
            if zig_target == ZigTarget::Native && cfg!(windows) && output_path.extension().is_none()
            {
                output_path.set_extension("exe");
            }

            if let Some(t_str) = target {
                if t_str != "native" {
                    if let Some(tgt) = match t_str {
                        "wasm" | "wasm32-wasi" => Some(ZigTarget::Wasm32Wasi),
                        "wasm32-freestanding" => Some(ZigTarget::Wasm32Freestanding),
                        _ => None,
                    } {
                        utils::status("Target", tgt.as_zig_target());
                    }
                }
            }

            backend
                .compile_zig_code(&zig_code, &output_path)
                .map_err(|e| format!("Zig编译失败: {}", e))?;

            eprintln!("编译成功: {}", output_path.display());
        }

        // ── TypeScript target ─────────────────────────────────────────────────
        // TypeScript is the primary JS-family target.
        // With --no-link: emit a .ts file only.
        // Without --no-link: also invoke `tsc` to compile .ts → .js
        Target::TypeScript => {
            let mut backend = TypeScriptBackend::new(TypeScriptBackendConfig {
                output_dir: None,
                optimize: release,
                debug_info: !release,
            });
            let codegen_output = backend
                .generate_from_lir(&pipeline_output.lir)
                .map_err(|e| format!("TypeScript代码生成失败: {}", e))?;

            let ts_code = String::from_utf8_lossy(&codegen_output.files[0].content);

            // Always write the .ts source
            let ts_out_path = format!("{}.ts", out_path);
            std::fs::write(&ts_out_path, ts_code.as_bytes())
                .map_err(|e| format!("无法写入TypeScript文件 {}: {}", ts_out_path, e))?;

            if no_link {
                eprintln!("已生成TypeScript代码: {}", ts_out_path);
                return Ok(());
            }

            // Compile .ts → .js via tsc
            let out_dir = std::path::Path::new(out_path)
                .parent()
                .filter(|p| !p.as_os_str().is_empty())
                .unwrap_or(std::path::Path::new("."));

            let status = std::process::Command::new("tsc")
                .arg("--outDir")
                .arg(out_dir)
                .arg("--target")
                .arg("ES2020")
                .arg("--module")
                .arg("commonjs")
                // Use --strict false to allow the generated code to compile
                // (the generated code may have type mismatches that don't affect runtime).
                .arg("--strict")
                .arg("false")
                .arg("--esModuleInterop")
                .arg("--noEmitOnError")
                .arg("false")
                .arg(&ts_out_path)
                .status();

            match status {
                Ok(_) => {
                    // With --noEmitOnError false, tsc may return non-zero but still
                    // emit the .js file. Check if the .js file exists.
                    let js_path = std::path::Path::new(&ts_out_path).with_extension("js");
                    if js_path.exists() {
                        eprintln!("编译成功: {}", js_path.display());
                    } else {
                        eprintln!("已生成TypeScript代码: {}", ts_out_path);
                        return Err("TypeScript编译失败 (未生成 .js 文件)".to_string());
                    }
                }
                Err(_) => {
                    eprintln!("已生成TypeScript代码: {}", ts_out_path);
                    eprintln!(
                        "提示: 安装TypeScript后可编译为JavaScript: npm install -g typescript"
                    );
                    eprintln!("      然后运行: tsc {}", ts_out_path);
                    return Err("tsc 未找到，请安装 TypeScript".to_string());
                }
            }
        }

        // ── LLVM 后端 ─────────────────────────────────────────────────────────
        Target::Llvm => {
            let target_triple = get_host_target_triple();
            let mut backend = LlvmBackend::new(LlvmBackendConfig {
                output_dir: None,
                optimize: release,
                debug_info: !release,
                target_triple: Some(target_triple.to_string()),
                module_name: "main".to_string(),
            });

            let codegen_output = backend
                .generate_from_lir(&pipeline_output.lir)
                .map_err(|e| format!("LLVM代码生成失败: {}", e))?;

            let llvm_ir = String::from_utf8_lossy(&codegen_output.files[0].content);
            let output_path = std::path::PathBuf::from(out_path);

            // 写入 .ll 文件
            let ll_path = output_path.with_extension("ll");
            std::fs::write(&ll_path, llvm_ir.as_bytes())
                .map_err(|e| format!("无法写入LLVM IR文件: {}", e))?;

            if no_link {
                eprintln!("已生成LLVM IR: {}", ll_path.display());
                return Ok(());
            }

            // 使用 clang 编译 .ll → .o 并链接
            let obj_path = output_path.with_extension("o");

            let clang_status = std::process::Command::new("clang")
                .arg("-c")
                .arg("-o")
                .arg(&obj_path)
                .arg(&ll_path)
                .status()
                .map_err(|e| format!("运行clang失败: {}", e))?;

            if !clang_status.success() {
                return Err("clang 编译失败".to_string());
            }

            link_host_object(&obj_path, &output_path, release)?;

            #[cfg(unix)]
            {
                use std::os::unix::fs::PermissionsExt;
                let mut perms = std::fs::metadata(&output_path)
                    .map_err(|e| e.to_string())?
                    .permissions();
                perms.set_mode(perms.mode() | 0o755);
                std::fs::set_permissions(&output_path, perms).map_err(|e| e.to_string())?;
            }

            let _ = std::fs::remove_file(&obj_path);
            eprintln!("编译成功: {}", output_path.display());
        }

        // ── Rust target ─────────────────────────────────────────────────────────
        // Generates Rust source, then compiles to executable via cargo
        Target::Rust => {
            let mut backend = RustBackend::new(RustBackendConfig {
                output_dir: None,
                optimize: release,
                debug_info: !release,
            });
            let codegen_output = backend
                .generate_from_lir(&pipeline_output.lir)
                .map_err(|e| format!("Rust代码生成失败: {}", e))?;

            let rust_code = String::from_utf8_lossy(&codegen_output.files[0].content);

            // Write the .rs source
            let rs_out_path = format!("{}.rs", out_path);
            std::fs::write(&rs_out_path, rust_code.as_bytes())
                .map_err(|e| format!("无法写入Rust文件: {}", e))?;

            if no_link {
                eprintln!("已生成Rust代码: {}", rs_out_path);
                return Ok(());
            }

            // Compile .rs → exe via cargo
            let output_path = std::path::PathBuf::from(out_path);
            let exe_path = if cfg!(windows) {
                output_path.with_extension("exe")
            } else {
                output_path
            };

            match RustBackend::compile_rust(&rust_code, &exe_path) {
                Ok(final_path) => {
                    eprintln!("编译成功: {}", final_path.display());
                }
                Err(e) => {
                    eprintln!("已生成Rust代码: {}", rs_out_path);
                    eprintln!("提示: 安装 Rust 后可编译为可执行文件");
                    eprintln!("      然后运行: cargo build --release {}", rs_out_path);
                    return Err(format!("Rust编译失败: {}", e));
                }
            }
        }

        // ── Erlang target ───────────────────────────────────────────────────────
        // Generates .erl source file. With --no-link: emit .erl only.
        // Without --no-link: also run erl to execute the script
        Target::Erlang => {
            let mut backend = ErlangBackend::new(ErlangBackendConfig {
                output_dir: None,
                optimize: release,
                debug_info: !release,
                module_name: Some("main".to_string()),
            });
            let codegen_output = backend
                .generate_from_lir(&pipeline_output.lir)
                .map_err(|e| format!("Erlang代码生成失败: {}", e))?;

            let erl_code = String::from_utf8_lossy(&codegen_output.files[0].content);

            // Always write the .erl source
            let erl_out_path = format!("{}.erl", out_path);
            std::fs::write(&erl_out_path, erl_code.as_bytes())
                .map_err(|e| format!("无法写入Erlang文件 {}: {}", erl_out_path, e))?;

            if no_link {
                eprintln!("已生成Erlang代码: {}", erl_out_path);
                return Ok(());
            }

            // Run Erlang to execute the script
            let erl_path = which::which("erl")
                .or_else(|_| which::which("escript"))
                .map_err(|_| "未找到 Erlang 解释器（请安装 Erlang）".to_string())?;

            // Get the directory and module name
            let out_dir = std::path::Path::new(out_path)
                .parent()
                .filter(|p| !p.as_os_str().is_empty())
                .unwrap_or(std::path::Path::new("."));
            let module_name = "main";

            // Compile and run using erlc + erl
            let compile_status = std::process::Command::new("erlc")
                .arg("-o")
                .arg(out_dir)
                .arg(&erl_out_path)
                .status()
                .map_err(|e| format!("编译Erlang失败: {}", e))?;

            if !compile_status.success() {
                return Err("erlc 编译失败".to_string());
            }

            // Run using erl with the compiled .beam file
            let status = std::process::Command::new(&erl_path)
                .arg("-noshell")
                .arg("-pa")
                .arg(out_dir)
                .arg("-eval")
                .arg("main:main(), halt(0).")
                .status()
                .map_err(|e| format!("执行Erlang失败: {}", e))?;

            if status.success() {
                eprintln!("执行成功");
            } else {
                return Err(format!("Erlang 脚本执行失败，退出码: {:?}", status.code()));
            }
        }

        // ── Python target ─────────────────────────────────────────────────────────
        Target::Python => {
            let mut backend = PythonBackend::new(PythonBackendConfig {
                output_dir: None,
                optimize: release,
                debug_info: !release,
            });
            let codegen_output = backend
                .generate_from_lir(&pipeline_output.lir)
                .map_err(|e| format!("Python代码生成失败: {}", e))?;

            let py_code = String::from_utf8_lossy(&codegen_output.files[0].content);

            // Write the .py source
            let py_out_path = format!("{}.py", out_path);
            std::fs::write(&py_out_path, py_code.as_bytes())
                .map_err(|e| format!("无法写入Python文件: {}", e))?;

            if no_link {
                eprintln!("已生成Python代码: {}", py_out_path);
                return Ok(());
            }

            // Run Python to execute the script
            let python_path = which::which("python3")
                .or_else(|_| which::which("python"))
                .map_err(|_| "未找到 Python 解释器（请安装 Python）".to_string())?;

            let status = std::process::Command::new(&python_path)
                .arg(&py_out_path)
                .status()
                .map_err(|e| format!("执行Python失败: {}", e))?;

            if status.success() {
                eprintln!("执行成功");
            } else {
                return Err(format!("Python 脚本执行失败，退出码: {:?}", status.code()));
            }
        }

        // ── Java target ────────────────────────────────────────────────────────────
        Target::Java => {
            let mut backend = JavaBackend::new(JavaConfig::default());
            let codegen_output = backend
                .generate_from_lir(&pipeline_output.lir)
                .map_err(|e| format!("Java代码生成失败: {}", e))?;

            let java_code = String::from_utf8_lossy(&codegen_output.files[0].content);

            // Write the .java source (always use Main.java to match class name)
            let out_dir = std::path::Path::new(out_path)
                .parent()
                .filter(|p| !p.as_os_str().is_empty())
                .unwrap_or(std::path::Path::new("."));
            let java_out_path = out_dir.join("Main.java");

            // Create directory if needed
            std::fs::create_dir_all(out_dir).map_err(|e| format!("无法创建目录: {}", e))?;
            std::fs::write(&java_out_path, java_code.as_bytes())
                .map_err(|e| format!("无法写入Java文件: {}", e))?;

            if no_link {
                eprintln!("已生成Java代码: {}", java_out_path.display());
                return Ok(());
            }

            // Find javac and java
            let javac_path =
                which::which("javac").map_err(|_| "未找到 javac（请安装 JDK）".to_string())?;

            // Compile .java → .class
            let compile_status = std::process::Command::new(&javac_path)
                .arg(&java_out_path)
                .status()
                .map_err(|e| format!("Java编译失败: {}", e))?;

            if !compile_status.success() {
                return Err("javac 编译失败".to_string());
            }

            // Run the Java program
            let java_path =
                which::which("java").map_err(|_| "未找到 java（请安装 JRE/JDK）".to_string())?;

            let run_status = std::process::Command::new(&java_path)
                .arg("Main")
                .current_dir(out_dir)
                .status()
                .map_err(|e| format!("执行Java失败: {}", e))?;

            if run_status.success() {
                eprintln!("执行成功");
            } else {
                return Err(format!(
                    "Java 程序执行失败，退出码: {:?}",
                    run_status.code()
                ));
            }
        }

        // ── C#/.NET target ─────────────────────────────────────────────────────────
        Target::CSharp => {
            let mut backend = CSharpBackend::new(CSharpConfig::default());
            let codegen_output = backend
                .generate_from_lir(&pipeline_output.lir)
                .map_err(|e| format!("C#代码生成失败: {}", e))?;

            let csharp_code = String::from_utf8_lossy(&codegen_output.files[0].content);

            // Write the .cs source
            let cs_out_path = format!("{}.cs", out_path);
            std::fs::write(&cs_out_path, csharp_code.as_bytes())
                .map_err(|e| format!("无法写入C#文件: {}", e))?;

            if no_link {
                eprintln!("已生成C#代码: {}", cs_out_path);
                return Ok(());
            }

            // Try dotnet CLI first, fallback to mono
            let dotnet_path = which::which("dotnet").ok();
            let mcs_path = which::which("mcs").ok();
            let mono_path = which::which("mono").ok();

            if let Some(dotnet) = dotnet_path {
                // Use dotnet to run the C# code
                // Create a temporary project
                let temp_dir = std::env::temp_dir().join("xlang_csharp_build");
                let _ = std::fs::remove_dir_all(&temp_dir);
                std::fs::create_dir_all(&temp_dir)
                    .map_err(|e| format!("创建临时目录失败: {}", e))?;

                let cs_file = temp_dir.join("Program.cs");
                std::fs::write(&cs_file, csharp_code.as_bytes())
                    .map_err(|e| format!("写入临时文件失败: {}", e))?;

                let csproj_content = r#"<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <TargetFramework>net8.0</TargetFramework>
    <ImplicitUsings>disable</ImplicitUsings>
    <Nullable>enable</Nullable>
    <AllowUnsafeBlocks>true</AllowUnsafeBlocks>
  </PropertyGroup>
</Project>"#;
                let csproj_file = temp_dir.join("csharp.csproj");
                std::fs::write(&csproj_file, csproj_content)
                    .map_err(|e| format!("写入项目文件失败: {}", e))?;

                // Build and run
                let build_status = std::process::Command::new(&dotnet)
                    .arg("run")
                    .current_dir(&temp_dir)
                    .status()
                    .map_err(|e| format!("dotnet run 失败: {}", e))?;

                if build_status.success() {
                    eprintln!("执行成功");
                    return Ok(());
                } else {
                    return Err(format!(
                        "dotnet run 执行失败，退出码: {:?}",
                        build_status.code()
                    ));
                }
            } else if let (Some(mcs), Some(mono)) = (mcs_path, mono_path) {
                // Use Mono to compile and run
                let exe_out_path = if cfg!(windows) {
                    std::path::PathBuf::from(out_path).with_extension("exe")
                } else {
                    std::path::PathBuf::from(out_path)
                };

                let compile_status = std::process::Command::new(&mcs)
                    .arg("-out:")
                    .arg(&exe_out_path)
                    .arg(&cs_out_path)
                    .status()
                    .map_err(|e| format!("Mono编译失败: {}", e))?;

                if !compile_status.success() {
                    return Err("mcs 编译失败".to_string());
                }

                let run_status = std::process::Command::new(&mono)
                    .arg(&exe_out_path)
                    .status()
                    .map_err(|e| format!("执行Mono失败: {}", e))?;

                if run_status.success() {
                    eprintln!("执行成功");
                } else {
                    return Err(format!(
                        "Mono 程序执行失败，退出码: {:?}",
                        run_status.code()
                    ));
                }
            } else {
                return Err("未找到 dotnet 或 mono（请安装 .NET SDK 或 Mono）".to_string());
            }
        }

        // ── Swift target ───────────────────────────────────────────────────────────
        Target::Swift => {
            let mut backend = SwiftBackend::new(SwiftBackendConfig::default());
            let codegen_output = backend
                .generate_from_lir(&pipeline_output.lir)
                .map_err(|e| format!("Swift代码生成失败: {}", e))?;

            let swift_code = String::from_utf8_lossy(&codegen_output.files[0].content);

            // Write the .swift source
            let swift_out_path = format!("{}.swift", out_path);
            std::fs::write(&swift_out_path, swift_code.as_bytes())
                .map_err(|e| format!("无法写入Swift文件: {}", e))?;

            if no_link {
                eprintln!("已生成Swift代码: {}", swift_out_path);
                return Ok(());
            }

            // Find swiftc
            let swiftc_path = which::which("swiftc")
                .or_else(|_| which::which("swift"))
                .map_err(|_| "未找到 swiftc（请安装 Swift）".to_string())?;

            // Compile .swift → executable
            let exe_out_path = if cfg!(windows) {
                std::path::PathBuf::from(out_path).with_extension("exe")
            } else {
                std::path::PathBuf::from(out_path)
            };

            let compile_status = std::process::Command::new(&swiftc_path)
                .arg("-o")
                .arg(&exe_out_path)
                .arg(&swift_out_path)
                .status()
                .map_err(|e| format!("Swift编译失败: {}", e))?;

            if !compile_status.success() {
                return Err("swiftc 编译失败".to_string());
            }

            // Set executable permissions on Unix
            #[cfg(unix)]
            {
                use std::os::unix::fs::PermissionsExt;
                let mut perms = std::fs::metadata(&exe_out_path)
                    .map_err(|e| e.to_string())?
                    .permissions();
                perms.set_mode(perms.mode() | 0o755);
                std::fs::set_permissions(&exe_out_path, perms).map_err(|e| e.to_string())?;
            }

            // Run the executable
            let run_status = std::process::Command::new(&exe_out_path)
                .status()
                .map_err(|e| format!("执行Swift失败: {}", e))?;

            if run_status.success() {
                eprintln!("执行成功");
            } else {
                return Err(format!(
                    "Swift 程序执行失败，退出码: {:?}",
                    run_status.code()
                ));
            }
        }
    }

    Ok(())
}

fn emit_stage(
    file: &str,
    content: &str,
    stage: &str,
    print_ir_after_all: bool,
) -> Result<(), String> {
    match stage.to_lowercase().as_str() {
        "cst" => {
            // Lossless token tree (M2 step 1), read through the driver so the
            // CLI never lexes outside the query graph. `to_source()`
            // round-trips byte for byte.
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let (session, file_id) = pipeline::create_session(content, project_dir)?;
            let tree = session.syntax_tree(file_id).map_err(|e| e.to_string())?;
            print!("{}", tree.dump());
            let structure = session
                .syntax_structure(file_id)
                .map_err(|e| e.to_string())?;
            println!("--- structure ---");
            print!("{}", structure.dump());
            Ok(())
        }
        "tokens" => {
            let mut lexer = x_lexer::Lexer::new(content);
            loop {
                match lexer.next_token() {
                    Ok((token, span)) => {
                        println!("{:?}  @ {}..{}", token, span.start, span.end);
                        if matches!(token, x_lexer::token::Token::Eof) {
                            break;
                        }
                    }
                    Err(e) => {
                        return Err(format!("词法错误: {:?}", e));
                    }
                }
            }
            Ok(())
        }
        "ast" => {
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let (session, file_id) = pipeline::create_session(content, project_dir)?;
            let program = session.prepare(file_id).map_err(|e| e.to_string())?;
            println!("{:#?}", program);
            Ok(())
        }
        // Minimal `.xif` interface skeleton (M2): own declarations only,
        // rendered as JSON for inspection. The binary encoder lives in
        // `x-driver`/`x-xif` and is covered by its tests.
        "iface" | "xif" => {
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let (session, file_id) = pipeline::create_session(content, project_dir)?;
            let interface = session.interface(file_id).map_err(|e| e.to_string())?;
            print!("{}", interface.to_json());
            Ok(())
        }
        // ── Backend source-emit options ──────────────────────────────────────
        "zig" => {
            // 使用完整流水线 LIR → Zig 代码生成（与真实 Zig 后端相同的
            // 类型化容器 / 字符串 builder 选项）。
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let output = pipeline::run_pipeline_with_options(
                content,
                project_dir,
                &pipeline::PipelineOptions {
                    typed_lists: true,
                    string_builder: true,
                    arena_alloc: true,
                },
            )?;
            let mut backend = ZigBackend::new(
                ZigBackendConfig::default(),
            );
            let codegen_output = backend
                .generate_from_lir(&output.lir)
                .map_err(|e| format!("Zig代码生成失败: {}", e))?;
            let zig_code = String::from_utf8_lossy(&codegen_output.files[0].content);
            println!("{}", zig_code);
            Ok(())
        }
        // TypeScript / JavaScript: both emit from LIR for accuracy
        "ts" | "typescript" | "js" | "javascript" => {
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let output = pipeline::run_pipeline_with_project_dir(content, project_dir)?;
            let mut backend =
                TypeScriptBackend::new(TypeScriptBackendConfig::default());
            let codegen_output = backend
                .generate_from_lir(&output.lir)
                .map_err(|e| format!("TypeScript代码生成失败: {}", e))?;
            let ts_code = String::from_utf8_lossy(&codegen_output.files[0].content);
            println!("{}", ts_code);
            Ok(())
        }
        "java" => {
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let output = pipeline::run_pipeline_with_project_dir(content, project_dir)?;
            let mut backend = JavaBackend::new(JavaConfig::default());
            let codegen_output = backend.generate_from_lir(&output.lir)
                .map_err(|e| format!("Java代码生成失败: {}", e))?;
            let java_code = String::from_utf8_lossy(&codegen_output.files[0].content);
            println!("{}", java_code);
            Ok(())
        }
        "dotnet" | "csharp" => {
            // 使用 LIR 进行代码生成（符合编译流水线要求）
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let output = pipeline::run_pipeline_with_project_dir(content, project_dir)?;
            let mut backend = CSharpBackend::new(
                CSharpConfig::default(),
            );
            let codegen_output = backend
                .generate_from_lir(&output.lir)
                .map_err(|e| format!("C#代码生成失败: {}", e))?;
            let csharp_code = String::from_utf8_lossy(&codegen_output.files[0].content);
            println!("{}", csharp_code);
            Ok(())
        }
        "rust" => {
            // 使用 LIR 进行代码生成（符合编译流水线要求）
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let output = pipeline::run_pipeline_with_project_dir(content, project_dir)?;
            let mut backend = RustBackend::new(
                RustBackendConfig::default(),
            );
            let codegen_output = backend
                .generate_from_lir(&output.lir)
                .map_err(|e| format!("Rust代码生成失败: {}", e))?;
            let rust_code = String::from_utf8_lossy(&codegen_output.files[0].content);
            println!("{}", rust_code);
            Ok(())
        }
        "swift" => {
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let output = pipeline::run_pipeline_with_project_dir(content, project_dir)?;
            let mut backend = SwiftBackend::new(SwiftBackendConfig::default());
            let codegen_output = backend
                .generate_from_lir(&output.lir)
                .map_err(|e| format!("Swift代码生成失败: {}", e))?;
            let swift_code = String::from_utf8_lossy(&codegen_output.files[0].content);
            println!("{}", swift_code);
            Ok(())
        }
        "c" => {
            // C 后端使用 Rust 后端生成 C 风格代码
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let output = pipeline::run_pipeline_with_project_dir(content, project_dir)?;
            let mut backend = RustBackend::new(
                RustBackendConfig::default(),
            );
            let codegen_output = backend
                .generate_from_lir(&output.lir)
                .map_err(|e| format!("C代码生成失败: {}", e))?;
            let c_code = String::from_utf8_lossy(&codegen_output.files[0].content);
            println!("{}", c_code);
            Ok(())
        }
        "erlang" | "erl" => {
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let output = pipeline::run_pipeline_with_project_dir(content, project_dir)?;
            let mut backend = ErlangBackend::new(ErlangBackendConfig::default());
            let codegen_output = backend
                .generate_from_lir(&output.lir)
                .map_err(|e| format!("Erlang代码生成失败: {}", e))?;
            let erl_code = String::from_utf8_lossy(&codegen_output.files[0].content);
            println!("{}", erl_code);
            Ok(())
        }
        "python" | "py" => {
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let output = pipeline::run_pipeline_with_project_dir(content, project_dir)?;
            let mut backend = PythonBackend::new(PythonBackendConfig::default());
            let codegen_output = backend
                .generate_from_lir(&output.lir)
                .map_err(|e| format!("Python代码生成失败: {}", e))?;
            let py_code = String::from_utf8_lossy(&codegen_output.files[0].content);
            println!("{}", py_code);
            Ok(())
        }
        "llvm" | "ll" => {
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let output = pipeline::run_pipeline_with_project_dir(content, project_dir)?;
            let target_triple = get_host_target_triple();
            let mut backend = LlvmBackend::new(
                LlvmBackendConfig {
                    output_dir: None,
                    optimize: false,
                    debug_info: true,
                    target_triple: Some(target_triple.to_string()),
                    module_name: "main".to_string(),
                },
            );
            let codegen_output = backend
                .generate_from_lir(&output.lir)
                .map_err(|e| format!("LLVM代码生成失败: {}", e))?;
            let llvm_ir = String::from_utf8_lossy(&codegen_output.files[0].content);
            println!("{}", llvm_ir);
            Ok(())
        }
        // ── IR dump options ───────────────────────────────────────────────────
        "hir" => {
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let output = pipeline::run_pipeline_with_project_dir(content, project_dir)?;
            println!("{:#?}", output.hir);
            Ok(())
        }
        "mir" => {
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let output = pipeline::run_pipeline_with_project_dir(content, project_dir)?;
            println!("{:#?}", output.mir);
            Ok(())
        }
        "ssa" => {
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let output = pipeline::run_pipeline_with_project_dir(content, project_dir)?;
            let ssa = x_mir::lower_mir_to_ssa(&output.mir)
                .map_err(|e| format!("SSA 构建失败: {}", e))?;
            x_mir::verify_ssa(&ssa).map_err(|errors| {
                format!(
                    "SSA 验证失败:\n{}",
                    errors
                        .into_iter()
                        .map(|error| error.to_string())
                        .collect::<Vec<_>>()
                        .join("\n")
                )
            })?;
            print!("{}", render_ssa(&ssa));
            Ok(())
        }
        "xir" | "xir-legal" | "zig-xir" | "ts-xir" | "llvm-xir" | "native-xir" | "py-xir"
        | "rs-xir" | "c-xir" | "java-xir" | "cs-xir" | "swift-xir" | "erl-xir" => {
            let legalize = stage.eq_ignore_ascii_case("xir-legal");
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let output = pipeline::run_pipeline_with_project_dir(content, project_dir)?;
            let (mut context, mut module) = pipeline_to_xir(&output)?;
            if legalize && !print_ir_after_all {
                // --emit xir-legal runs the same shared passes as the print
                // path, then target legalization for the host target.
                let mut pipeline = x_xir::standard_pipeline();
                pipeline
                    .run(&mut context, &mut module)
                    .map_err(|e| format!("XIR pass 失败: {}", e))?;
            }
            if print_ir_after_all {
                println!("// ----- xir: before passes -----");
                print!("{}", x_xir::print_module(&context, &module));
                let mut pipeline = x_xir::standard_pipeline_with(
                    x_xir::PassManagerOptions::new().with_printing(true),
                );
                let report = pipeline
                    .run(&mut context, &mut module)
                    .map_err(|e| format!("XIR pass 失败: {}", e))?;
                for snapshot in report.snapshots {
                    println!("// ----- xir: after {} -----", snapshot.pass);
                    print!("{}", snapshot.module);
                }
            }
            if stage.eq_ignore_ascii_case("zig-xir") {
                let text = x_codegen_zig::xir::emit_module(&mut context, &module)
                    .map_err(|e| format!("Zig XIR 发射失败: {}", e))?;
                print!("{text}");
                return Ok(());
            }
            if stage.eq_ignore_ascii_case("ts-xir") {
                let text = x_codegen_typescript::xir::emit_module(&mut context, &module)
                    .map_err(|e| format!("TypeScript XIR 发射失败: {}", e))?;
                print!("{text}");
                return Ok(());
            }
            if stage.eq_ignore_ascii_case("py-xir") {
                let text = x_codegen_python::xir::emit_module(&mut context, &module)
                    .map_err(|e| format!("Python XIR 发射失败: {}", e))?;
                print!("{text}");
                return Ok(());
            }
            if stage.eq_ignore_ascii_case("rs-xir") {
                let text = x_codegen_rust::xir::emit_module(&mut context, &module)
                    .map_err(|e| format!("Rust XIR 发射失败: {}", e))?;
                print!("{text}");
                return Ok(());
            }
            if stage.eq_ignore_ascii_case("c-xir") {
                let text = x_codegen_c::xir::emit_module(&mut context, &module)
                    .map_err(|e| format!("C XIR 发射失败: {}", e))?;
                print!("{text}");
                return Ok(());
            }
            if stage.eq_ignore_ascii_case("java-xir") {
                let text = x_codegen_java::xir::emit_module(&mut context, &module)
                    .map_err(|e| format!("Java XIR 发射失败: {}", e))?;
                print!("{text}");
                return Ok(());
            }
            if stage.eq_ignore_ascii_case("cs-xir") {
                let text = x_codegen_csharp::xir::emit_module(&mut context, &module)
                    .map_err(|e| format!("C# XIR 发射失败: {}", e))?;
                print!("{text}");
                return Ok(());
            }
            if stage.eq_ignore_ascii_case("swift-xir") {
                let text = x_codegen_swift::xir::emit_module(&mut context, &module)
                    .map_err(|e| format!("Swift XIR 发射失败: {}", e))?;
                print!("{text}");
                return Ok(());
            }
            if stage.eq_ignore_ascii_case("erl-xir") {
                let text = x_codegen_erlang::xir::emit_module(&mut context, &module)
                    .map_err(|e| format!("Erlang XIR 发射失败: {}", e))?;
                print!("{text}");
                return Ok(());
            }
            if stage.eq_ignore_ascii_case("llvm-xir") {
                let text = x_codegen_llvm::xir::emit_module(&mut context, &module)
                    .map_err(|e| format!("LLVM XIR 发射失败: {}", e))?;
                print!("{text}");
                return Ok(());
            }
            if stage.eq_ignore_ascii_case("native-xir") {
                let target = host_target_spec();
                let config = x_codegen_native::xir::NativeXirConfig::from_target(&target)
                    .map_err(|e| format!("Native XIR 目标不支持: {}", e))?;
                let bytes = x_codegen_native::xir::emit_object_bytes(
                    &mut context,
                    &module,
                    &config,
                )
                .map_err(|e| format!("Native XIR 发射失败: {}", e))?;
                let ext = if target.os == x_abi::Os::Windows {
                    "obj"
                } else {
                    "o"
                };
                let stem = std::path::Path::new(file)
                    .file_stem()
                    .and_then(|s| s.to_str())
                    .unwrap_or("main");
                let obj_path = format!("{stem}.{ext}");
                std::fs::write(&obj_path, &bytes)
                    .map_err(|e| format!("写出目标文件失败: {}", e))?;
                eprintln!("已生成Native XIR目标文件: {}", obj_path);
                return Ok(());
            }
            if legalize {
                let target = host_target_spec();
                let report = x_xir::legalize_for_target(&mut context, &mut module, &target)
                    .map_err(|e| format!("XIR 目标合法化失败: {}", e))?;
                let selected = x_xir::select_target_intrinsics(&mut context, &mut module, &target)
                    .map_err(|e| format!("XIR 内禀指令选择失败: {}", e))?;
                let casts = x_xir::select_target_casts(&mut context, &mut module, &target)
                    .map_err(|e| format!("XIR cast 指令选择失败: {}", e))?;
                let cmps = x_xir::select_target_cmps(&mut context, &mut module, &target)
                    .map_err(|e| format!("XIR cmp 指令选择失败: {}", e))?;
                println!(
                    "// ----- xir-legal: target={} regions={} reducible={} dispatch={} intrinsics={} casts={} cmps={} -----",
                    report.target,
                    report.regions,
                    report.reducible_regions,
                    report.dispatch_regions,
                    selected,
                    casts,
                    cmps
                );
                print!("{}", x_xir::print_module(&context, &module));
            } else if !print_ir_after_all {
                print!("{}", x_xir::print_module(&context, &module));
            }
            Ok(())
        }
        "lir" => {
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let output = pipeline::run_pipeline_with_project_dir(content, project_dir)?;
            println!("{:#?}", output.lir);
            Ok(())
        }
        "native" | "obj" => {
            // 输出 Native 后端直出的可重定位 ELF 目标文件字节（原始二进制 → stdout）
            if !cfg!(target_arch = "x86_64") || !cfg!(target_os = "linux") {
                return Err(format!(
                    "Native 后端目前仅支持 x86_64 Linux 主机（当前: {} {}）",
                    std::env::consts::ARCH,
                    std::env::consts::OS
                ));
            }
            let project_dir = std::path::Path::new(file)
                .parent()
                .unwrap_or_else(|| std::path::Path::new("."));
            let output = pipeline::run_pipeline_with_project_dir(content, project_dir)?;
            use x_codegen_native::{NativeBackend, NativeBackendConfig, OutputFormat, TargetArch, TargetOS};
            let mut backend = NativeBackend::new(NativeBackendConfig {
                output_dir: None,
                optimize: false,
                debug_info: true,
                arch: TargetArch::X86_64,
                format: OutputFormat::ObjectFile,
                os: TargetOS::Linux,
            });
            let codegen_output = backend
                .generate_from_lir(&output.lir)
                .map_err(|e| format!("Native 代码生成失败: {}", e))?;
            use std::io::Write;
            std::io::stdout()
                .write_all(&codegen_output.files[0].content)
                .map_err(|e| format!("写出目标文件字节失败: {}", e))?;
            Ok(())
        }
        _ => Err(format!(
            "未知 --emit 阶段: {}\n支持的选项: tokens, cst, ast, hir, mir, ssa, perceus, xir, xir-legal, zig-xir, ts-xir, llvm-xir, native-xir, py-xir, rs-xir, c-xir, java-xir, cs-xir, swift-xir, erl-xir, lir, iface, xif, zig, ts, js, native, obj, typescript, javascript, c, rust, swift, dotnet, csharp, erlang",
            stage
        )),
    }
}

/// Renders SSA MIR as line-oriented text for `--emit ssa`.
fn render_ssa(module: &x_mir::SsaModule) -> String {
    use std::fmt::Write as _;

    fn operand(operand: &x_mir::SsaOperand) -> String {
        match operand {
            x_mir::SsaOperand::Value(value) => format!("%{value}"),
            x_mir::SsaOperand::Constant(constant) => format!("{constant:?}"),
            x_mir::SsaOperand::Global(name) => format!("@{name}"),
        }
    }

    fn dest(instruction: &x_mir::SsaInstruction) -> String {
        instruction
            .dest()
            .map_or_else(String::new, |value| format!("%{value} = "))
    }

    fn render_instruction(instruction: &x_mir::SsaInstruction) -> String {
        use x_mir::SsaInstruction as I;
        let d = dest(instruction);
        match instruction {
            I::Assign { value, .. } => format!("{d}assign {}", operand(value)),
            I::BinaryOp {
                op, left, right, ..
            } => {
                format!("{d}{op:?} {}, {}", operand(left), operand(right))
            }
            I::UnaryOp {
                op, operand: value, ..
            } => {
                format!("{d}{op:?} {}", operand(value))
            }
            I::Call { func, args, .. } => format!(
                "{d}call {}({})",
                operand(func),
                args.iter().map(operand).collect::<Vec<_>>().join(", ")
            ),
            I::FieldAccess { object, field, .. } => {
                format!("{d}field {}.{field}", operand(object))
            }
            I::SetField {
                object,
                field,
                value,
            } => {
                format!("setfield {}.{field} = {}", operand(object), operand(value))
            }
            I::ArrayAccess { array, index, .. } => {
                format!("{d}index {}, {}", operand(array), operand(index))
            }
            I::ArrayStore {
                array,
                index,
                value,
                ..
            } => format!(
                "storeindex {}, {} = {}",
                operand(array),
                operand(index),
                operand(value)
            ),
            I::InitArray { elem, elems, .. } => format!(
                "{d}init_array {elem:?} [{}]",
                elems.iter().map(operand).collect::<Vec<_>>().join(", ")
            ),
            I::ArrayBinOp { op, lhs, rhs, .. } => {
                format!("{d}array {op:?} {}, {}", operand(lhs), operand(rhs))
            }
            I::Alloc { ty, size, .. } => format!("{d}alloc {ty:?} ({size} bytes)"),
            I::Load { ptr, .. } => format!("{d}load {}", operand(ptr)),
            I::Store { ptr, value } => {
                format!("store {} = {}", operand(ptr), operand(value))
            }
            I::Cast { value, ty, .. } => format!("{d}cast {} to {ty:?}", operand(value)),
            I::Dup { src, .. } => format!("{d}dup {}", operand(src)),
            I::Drop { value } => format!("drop {}", operand(value)),
            I::Reuse { src, .. } => format!("{d}reuse {}", operand(src)),
            I::WhenGuard {
                condition, body, ..
            } => format!("{d}when {}, {}", operand(condition), operand(body)),
        }
    }

    fn terminator(terminator: &x_mir::SsaTerminator) -> String {
        use x_mir::SsaTerminator as T;
        match terminator {
            T::Branch { target } => format!("br b{target}"),
            T::CondBranch {
                cond,
                then_block,
                else_block,
            } => format!("condbr {}, b{}, b{}", operand(cond), then_block, else_block),
            T::Return { value } => match value {
                Some(value) => format!("return {}", operand(value)),
                None => "return".to_string(),
            },
            T::Unreachable => "unreachable".to_string(),
            T::Switch {
                value,
                cases,
                default,
            } => format!(
                "switch {} [{}] default b{}",
                operand(value),
                cases
                    .iter()
                    .map(|(constant, block)| format!("{constant:?} => b{block}"))
                    .collect::<Vec<_>>()
                    .join(", "),
                default
            ),
        }
    }

    let mut out = String::new();
    let _ = writeln!(out, "ssa module {}", module.name);
    for function in &module.functions {
        let parameters = function
            .parameters
            .iter()
            .zip(&function.parameter_types)
            .map(|(value, ty)| format!("%{value}: {ty:?}"))
            .collect::<Vec<_>>()
            .join(", ");
        let _ = writeln!(
            out,
            "\nfunction {}({parameters}) -> {:?}",
            function.name, function.return_type
        );
        for block in &function.blocks {
            let _ = writeln!(
                out,
                "b{}: // preds: {}",
                block.id,
                block
                    .predecessors
                    .iter()
                    .map(|predecessor| format!("b{predecessor}"))
                    .collect::<Vec<_>>()
                    .join(", ")
            );
            for phi in &block.phis {
                let _ = writeln!(
                    out,
                    "  %{} = phi {:?} [{}]",
                    phi.dest,
                    phi.ty,
                    phi.incoming
                        .iter()
                        .map(|(predecessor, value)| format!("b{predecessor}: %{value}"))
                        .collect::<Vec<_>>()
                        .join(", ")
                );
            }
            for instruction in &block.instructions {
                let _ = writeln!(out, "  {}", render_instruction(instruction));
            }
            let _ = writeln!(out, "  {}", terminator(&block.terminator));
        }
    }
    out
}

/// Renders Perceus borrow inference as line-oriented text for `--emit perceus`.
fn render_borrows(report: &x_mir::BorrowReport) -> String {
    use std::fmt::Write as _;

    let mut out = String::new();
    let _ = writeln!(out, "borrow module {}", report.name);
    for function in &report.functions {
        let parameters = function
            .parameter_classes
            .iter()
            .enumerate()
            .map(|(index, class)| format!("{index}={class:?}"))
            .collect::<Vec<_>>()
            .join(", ");
        let _ = writeln!(
            out,
            "\nfunction {} params [{}] return {:?}",
            function.name, parameters, function.return_class
        );
        if !function.owned_values.is_empty() {
            let _ = writeln!(
                out,
                "  owned: {}",
                function
                    .owned_values
                    .iter()
                    .map(|value| format!("%{value}"))
                    .collect::<Vec<_>>()
                    .join(", ")
            );
        }
        for site in &function.consume_sites {
            let location = match site.instruction {
                Some(instruction) => format!("b{} #{}", site.block, instruction),
                None => format!("b{} terminator", site.block),
            };
            let _ = writeln!(
                out,
                "  consume {location} %{} (owner %{}) {:?}{}",
                site.value,
                site.owner,
                site.reason,
                if site.requires_dup { " dup" } else { "" }
            );
        }
    }
    out
}

// ── 链接：把直出的可重定位 ELF 目标文件交系统链接器生成可执行文件 ─────────────

/// 给定 Native 架构是否与当前主机架构一致
fn arch_matches_host(arch: x_codegen_native::TargetArch) -> bool {
    use x_codegen_native::TargetArch;
    matches!(
        (arch, std::env::consts::ARCH),
        (TargetArch::X86_64, "x86_64")
            | (TargetArch::AArch64, "aarch64")
            | (TargetArch::RiscV64, "riscv64")
    )
}

fn link_host_object(
    object: &std::path::Path,
    output: &std::path::Path,
    release: bool,
) -> Result<(), String> {
    use std::process::Command;

    let link = |libx: &[std::path::PathBuf], runtime: Option<&std::path::Path>| {
        let mut command = Command::new("clang");
        command.arg(if release { "-O2" } else { "-O0" });
        command.arg("-o").arg(output).arg(object);
        command.args(libx);
        if let Some(runtime) = runtime {
            command.arg(runtime);
        }
        #[cfg(unix)]
        command.args(["-lm", "-pthread"]);
        #[cfg(windows)]
        command.arg("-fuse-ld=lld");
        command.output()
    };

    let direct = link(&[], None).map_err(|e| format!("无法运行 LLVM 链接器: {e}"))?;
    if direct.status.success() {
        return Ok(());
    }

    // Keep the legacy runtime available while its remaining symbols migrate to libx.
    let temp = tempfile::tempdir().map_err(|e| format!("无法创建运行时临时目录: {e}"))?;
    let mut libx = Vec::new();
    let mut replaced = Vec::new();
    let unresolved = String::from_utf8_lossy(&direct.stderr);
    let needs_clock = unresolved.contains("x_now_ns");
    let needs_hash = unresolved.contains("x_string_hash");
    let needs_pi = unresolved.contains("compute_pi_digits");
    let needs_regex = unresolved.contains("regex_match_count") || unresolved.contains("regex_replace_all");
    let needs_getline = unresolved.contains("x_getline");
    let needs_numeric = ["x_float_bits", "x_vec_add_d", "x_vec_sub_d", "x_vec_mul_d"]
        .iter()
        .any(|symbol| unresolved.contains(symbol));
    let needs_tasks = unresolved.contains("x_task_pool_");
    let needs_stdio = ["xrt_stdin", "xrt_stdout", "xrt_stderr"]
            .iter()
            .any(|symbol| unresolved.contains(symbol));
    let strings = [
        ("x_str_char_at", "-DX_LIBX_STR_CHAR_AT"),
        ("x_ptr_to_str", "-DX_LIBX_STRING_FFI"),
        ("x_substring", "-DX_LIBX_SUBSTRING"),
    ];
    let string_exports: Vec<_> = strings
        .into_iter()
        .filter(|(symbol, _)| unresolved.contains(symbol))
        .collect();
    let xllvm = std::env::var_os("XLLVM")
        .map(std::path::PathBuf::from)
        .or_else(|| which::which("xllvm").ok());
    if needs_clock
        || needs_hash
        || needs_pi
        || needs_regex
        || needs_getline
        || needs_numeric
        || needs_tasks
        || needs_stdio
        || !string_exports.is_empty()
    {
        if let Some(xllvm) = xllvm.as_deref() {
            if needs_clock {
                libx.push(compile_libx_clock(xllvm, temp.path())?);
                replaced.push("-DX_LIBX_CLOCK");
            }
            if needs_hash {
                libx.push(compile_libx_module(
                    xllvm,
                    temp.path(),
                    "string_hash",
                    include_str!("../../../../library/libx/string_hash.x"),
                    &[],
                )?);
                replaced.push("-DX_LIBX_STRING_HASH");
            }
            if needs_pi || needs_regex {
                libx.push(compile_libx_benchmarks(xllvm, temp.path(), needs_pi, needs_regex)?);
                if needs_pi {
                    replaced.push("-DX_LIBX_PI");
                }
                if needs_regex {
                    replaced.push("-DX_LIBX_REGEX");
                }
            }
            if needs_getline {
                let source = if cfg!(windows) {
                    include_str!("../../../../library/libx/getline_windows.x")
                } else {
                    include_str!("../../../../library/libx/getline_posix.x")
                };
                write_libx_memory(temp.path())?;
                libx.push(compile_libx_module(xllvm, temp.path(), "getline_bridge", source, &["x_getline"])?);
                replaced.push("-DX_LIBX_GETLINE");
            }
            if needs_numeric {
                write_libx_memory(temp.path())?;
                libx.push(compile_libx_module(
                    xllvm,
                    temp.path(),
                    "rust_numeric",
                    include_str!("../../../../library/libx/rust_numeric.x"),
                    &["x_float_bits", "x_vec_add_d", "x_vec_sub_d", "x_vec_mul_d"],
                )?);
                replaced.push("-DX_LIBX_NUMERIC");
            }
            if needs_tasks && cfg!(target_pointer_width = "64") {
                write_libx_memory(temp.path())?;
                let platform = if cfg!(windows) {
                    include_str!("../../../../library/libx/rust_task_windows.x")
                } else {
                    include_str!("../../../../library/libx/rust_task_posix.x")
                };
                std::fs::write(temp.path().join("rust_task_platform.x"), platform)
                    .map_err(|e| format!("无法写入 libx 任务池平台模块: {e}"))?;
                let source = concat!(
                    "import rust_task_platform\n",
                    include_str!("../../../../library/libx/rust_task.x"),
                );
                libx.push(compile_libx_module(
                    xllvm,
                    temp.path(),
                    "rust_task",
                    source,
                    &["x_task_pool_create", "x_task_pool_parallel_for", "x_task_pool_destroy"],
                )?);
                replaced.push("-DX_LIBX_TASK_POOL");
            }
            if needs_stdio {
                let source = if cfg!(windows) {
                    include_str!("../../../../library/libx/rust_stdio_windows.x")
                } else if cfg!(target_os = "macos") {
                    include_str!("../../../../library/libx/rust_stdio_macos.x")
                } else {
                    include_str!("../../../../library/libx/rust_stdio_linux.x")
                };
                libx.push(compile_libx_module(
                    xllvm,
                    temp.path(),
                    "rust_stdio",
                    source,
                    &[],
                )?);
                replaced.push("-DX_LIBX_STDIO");
            }
            if !string_exports.is_empty() {
                write_libx_memory(temp.path())?;
                let exports: Vec<_> = string_exports.iter().map(|&(symbol, _)| symbol).collect();
                libx.push(compile_libx_module(
                    xllvm,
                    temp.path(),
                    "rust_string",
                    include_str!("../../../../library/libx/rust_string.x"),
                    &exports,
                )?);
                replaced.extend(string_exports.iter().map(|&(_, flag)| flag));
            }
            let linked = link(&libx, None)
                .map_err(|e| format!("无法运行 LLVM 链接器: {e}"))?;
            if linked.status.success() {
                return Ok(());
            }
        }
    }
    if let Some(xllvm) = xllvm.as_deref().filter(|_| cfg!(target_pointer_width = "64")) {
        write_libx_memory(temp.path())?;
        std::fs::write(
            temp.path().join("rc_registry.x"),
            include_str!("../../../../library/libx/rc_registry.x"),
        )
        .map_err(|e| format!("无法写入 libx 注册表模块: {e}"))?;
        std::fs::write(
            temp.path().join("rc_debug.x"),
            include_str!("../../../../library/libx/rc_debug.x"),
        )
        .map_err(|e| format!("无法写入 libx 调试模块: {e}"))?;
        let rc_platform = if cfg!(windows) {
            include_str!("../../../../library/libx/rc_platform_windows.x")
        } else {
            include_str!("../../../../library/libx/rc_platform_posix.x")
        };
        std::fs::write(temp.path().join("rc_platform.x"), rc_platform)
            .map_err(|e| format!("无法写入 libx 平台模块: {e}"))?;
        std::fs::write(temp.path().join("arena.x"), include_str!("../../../../library/libx/arena.x"))
            .map_err(|e| format!("无法写入 libx arena 模块: {e}"))?;
        std::fs::write(temp.path().join("value.x"), include_str!("../../../../library/libx/value.x"))
            .map_err(|e| format!("无法写入 libx 盒装值模块: {e}"))?;
        std::fs::write(
            temp.path().join("rust_list.x"),
            include_str!("../../../../library/libx/rust_list.x"),
        )
        .map_err(|e| format!("无法写入 libx 列表模块: {e}"))?;
        for (name, source) in [
            ("rust_map.x", include_str!("../../../../library/libx/rust_map.x")),
            ("rust_format.x", include_str!("../../../../library/libx/rust_format.x")),
            ("rust_builder.x", include_str!("../../../../library/libx/rust_builder.x")),
            ("string_hash.x", include_str!("../../../../library/libx/string_hash.x")),
        ] {
            std::fs::write(temp.path().join(name), source)
                .map_err(|e| format!("无法写入 libx 模块 {name}: {e}"))?;
        }
        let rc_source = concat!(
            "import rc_platform\nimport arena\nimport value\nimport rust_list\nimport rust_map\nimport rust_format\nimport rust_builder\n",
            include_str!("../../../../library/libx/rc_header.x"),
        );
        let exports = [
                "xrt_header_of", "xrt_data", "xrt_rc", "xrt_rc_add",
                "xrt_alloc", "xrt_alloc_fields", "xrt_drop_fields",
                "xrt_retain", "xrt_try_retain", "xrt_try_release", "xrt_release", "xrt_reuse", "xrt_reuse_fields",
                "xrt_registry_insert", "xrt_registry_find_locked", "xrt_dead_find_locked",
                "xrt_dead_registry_insert_locked", "xrt_registry_take_locked", "xrt_live_objects",
                "xrt_debug_report", "xrt_debug_track_alloc", "xrt_debug_is_live",
                "xrt_debug_mark_dead", "xrt_live_allocations", "xrt_live_bytes",
                "x_perceus_retain", "x_perceus_release", "x_alloc_bytes", "x_reuse_bytes",
                "x_libx_value_alloc", "x_from_int", "x_from_double", "x_from_bool",
                "x_from_char", "x_from_str", "x_from_ptr", "x_from_ptr_owned",
                "x_as_int", "x_as_double", "x_as_bool", "x_as_ptr",
                "x_list_new_kind", "x_list_new", "x_list_len", "x_list_get",
                "x_list_reserve", "x_list_new_filled_int", "x_list_new_filled_double",
                "x_map_new", "x_map_put", "x_map_get",
                "x_fmt_value", "x_to_str", "x_as_str", "x_print", "x_print_inline", "x_print_newline",
                "x_list_push", "x_list_push_int", "x_list_push_double", "x_list_push_str", "x_list_push_ptr",
                "x_list_set", "x_list_set_int", "x_list_set_double", "x_list_set_str", "x_list_set_ptr",
                "x_list_get_int_unchecked", "x_list_get_double_unchecked",
                "x_list_set_int_unchecked", "x_list_set_double_unchecked",
                "__index__", "x_list_get_int", "x_list_get_double", "x_list_get_str", "x_list_get_ptr",
                "x_str_concat", "x_sb_from", "x_sb_new", "x_sb_append", "x_sb_finish",
                "x_sb_reset", "x_sb_len", "x_sb_snapshot", "x_sb_set",
        ];
        libx.push(compile_libx_module(xllvm, temp.path(), "rc_header", rc_source, &exports)?);
        replaced.push("-DX_LIBX_RC_HEADER");
        let linked = link(&libx, None)
            .map_err(|e| format!("无法运行 LLVM 链接器: {e}"))?;
        if linked.status.success() {
            return Ok(());
        }

        replaced.push("-DX_LIBX_LIST_WRITES");
    }
    let source = temp.path().join("xrt.c");
    let header = temp.path().join("xrt.h");
    let runtime = temp.path().join("xrt.o");
    std::fs::write(&source, X_RUNTIME_SRC)
        .and_then(|_| std::fs::write(&header, X_RUNTIME_HDR))
        .map_err(|e| format!("无法写入运行时源码: {e}"))?;
    let mut compiler = Command::new("clang");
    compiler.args(replaced);
    let compile = compiler.arg(if release { "-O2" } else { "-O0" }).arg("-c").arg(&source)
        .arg("-o")
        .arg(&runtime)
        .output()
        .map_err(|e| format!("无法编译运行时: {e}"))?;
    if !compile.status.success() {
        return Err(format!(
            "直接链接失败:\n{}\n编译运行时失败:\n{}",
            String::from_utf8_lossy(&direct.stderr),
            String::from_utf8_lossy(&compile.stderr),
        ));
    }
    let linked = link(&libx, Some(&runtime)).map_err(|e| format!("无法运行 LLVM 链接器: {e}"))?;
    if !linked.status.success() {
        return Err(format!("LLVM 链接失败:\n{}", String::from_utf8_lossy(&linked.stderr)));
    }
    Ok(())
}

fn write_libx_memory(dir: &std::path::Path) -> Result<(), String> {
    std::fs::write(
        dir.join("memory.x"),
        include_str!("../../../../library/libx/memory.x"),
    )
    .map_err(|e| format!("无法写入 libx 内存模块: {e}"))
}

fn compile_libx_clock(
    xllvm: &std::path::Path,
    dir: &std::path::Path,
) -> Result<std::path::PathBuf, String> {
    let posix = include_str!("../../../../library/libx/clock_posix.x");
    let source = if cfg!(windows) {
        include_str!("../../../../library/libx/clock_windows.x")
    } else if cfg!(target_os = "macos") {
        include_str!("../../../../library/libx/clock_macos.x")
    } else {
        include_str!("../../../../library/libx/clock_linux.x")
    };
    write_libx_memory(dir)?;
    std::fs::write(dir.join("clock_posix.x"), posix)
        .map_err(|e| format!("无法写入 libx 源码: {e}"))?;
    compile_libx_module(xllvm, dir, "clock", source, &["x_now_ns"])
}

fn compile_libx_benchmarks(
    xllvm: &std::path::Path,
    dir: &std::path::Path,
    pi: bool,
    regex: bool,
) -> Result<std::path::PathBuf, String> {
    for (name, source) in [
        ("memory.x", include_str!("../../../../library/libx/memory.x")),
        ("string_hash.x", include_str!("../../../../library/libx/string_hash.x")),
        ("array.x", include_str!("../../../../library/libx/array.x")),
        ("text.x", include_str!("../../../../library/libx/text.x")),
        ("io.x", include_str!("../../../../library/libx/io.x")),
        ("pi.x", include_str!("../../../../library/libx/pi.x")),
        ("regex.x", include_str!("../../../../library/libx/regex.x")),
    ] {
        std::fs::write(dir.join(name), source)
            .map_err(|e| format!("无法写入 libx 模块 {name}: {e}"))?;
    }
    let mut imports = String::from("import memory\nimport string_hash\nimport array\nimport text\nimport io\n");
    let mut exports = Vec::new();
    if pi {
        imports.push_str("import pi\n");
        exports.push("compute_pi_digits");
    }
    if regex {
        imports.push_str("import regex\n");
        exports.extend(["regex_match_count", "regex_replace_all"]);
    }
    compile_libx_module(xllvm, dir, "benchmarks", &imports, &exports)
}

fn compile_libx_module(
    xllvm: &std::path::Path,
    dir: &std::path::Path,
    name: &str,
    source: &str,
    exports: &[&str],
) -> Result<std::path::PathBuf, String> {
    let base = dir.join(name);
    let entry = base.with_extension("x");
    std::fs::write(&entry, source).map_err(|e| format!("无法写入 libx 源码: {e}"))?;
    let mut command = std::process::Command::new(xllvm);
    command.arg("compile").arg(&entry).arg("--emit-library").arg("-o").arg(&base);
    for export in exports {
        command.arg("--library-export").arg(export);
    }
    let result = command.output()
        .map_err(|e| format!("无法运行 xllvm: {e}"))?;
    if !result.status.success() {
        return Err(format!("编译 libx 失败:\n{}", String::from_utf8_lossy(&result.stderr)));
    }
    let object = base.with_extension("o");
    let compiled = std::process::Command::new("clang")
        .args(["-O1", "-ffp-contract=off", "-c"])
        .arg(base.with_extension("ll"))
        .arg("-o")
        .arg(&object)
        .output()
        .map_err(|e| format!("无法运行 Clang 编译 libx: {e}"))?;
    if !compiled.status.success() {
        return Err(format!(
            "编译 libx 目标文件失败:\n{}",
            String::from_utf8_lossy(&compiled.stderr)
        ));
    }
    Ok(object)
}

/// 交叉链接：用 `zig cc -target <triple>` 把目标文件链接为可执行文件。
/// Zig 自带各平台 libc 与交叉链接器，无需安装目标平台工具链。
fn link_object_zig(
    obj_path: &std::path::Path,
    output_path: &std::path::Path,
    arch: x_codegen_native::TargetArch,
    os: x_codegen_native::TargetOS,
    runtime_src: &std::path::Path,
    release: bool,
) -> Result<(), String> {
    let zig = which::which("zig")
        .map_err(|_| "交叉链接需要 zig（未找到，请安装 Zig 0.16+）".to_string())?;
    let triple = zig_cc_triple(arch, os);

    let mut cmd = std::process::Command::new(&zig);
    cmd.arg("cc").arg("-target").arg(&triple);
    // 运行时 C 源码在这里一并编译；必须与 Zig 后端一样优化，否则所有
    // x_list_*/x_map_*/字符串/正则 helper 都以 -O0 运行。
    cmd.arg(if release { "-O2" } else { "-O0" });
    // Linux 交叉用静态链接，便于 qemu-user 直接执行
    if os == x_codegen_native::TargetOS::Linux {
        cmd.arg("-static");
    }
    let out = cmd
        .arg("-o")
        .arg(output_path)
        .arg(obj_path)
        .arg(runtime_src)
        .arg("-lm")
        .output()
        .map_err(|e| format!("运行 zig cc 失败: {}", e))?;

    if !out.status.success() {
        let stderr = String::from_utf8_lossy(&out.stderr);
        return Err(format!(
            "zig cc 交叉链接失败 (target {}):\n{}",
            triple,
            stderr.trim()
        ));
    }
    Ok(())
}

/// Linux x86_64：用 cc/clang/gcc 链接 `.o` 为可执行文件（无需外部汇编器）
fn link_object_linux(
    obj_path: &std::path::Path,
    output_path: &std::path::Path,
    runtime_src: &std::path::Path,
    release: bool,
) -> Result<(), String> {
    let linker = which::which("cc")
        .or_else(|_| which::which("clang"))
        .or_else(|_| which::which("gcc"))
        .map_err(|_| "未找到 cc/clang/gcc 链接器".to_string())?;

    let out = std::process::Command::new(&linker)
        .arg(if release { "-O2" } else { "-O0" })
        .arg("-o")
        .arg(output_path)
        .arg(obj_path)
        .arg(runtime_src)
        .arg("-lm")
        .output()
        .map_err(|e| format!("链接失败: {}", e))?;

    if !out.status.success() {
        let stderr = String::from_utf8_lossy(&out.stderr);
        return Err(format!("Linux 链接失败:\n{}", stderr.trim()));
    }

    Ok(())
}
