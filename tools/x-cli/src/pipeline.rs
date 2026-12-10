use std::path::{Path, PathBuf};
use std::sync::Arc;

use x_base::FileId;
use x_driver::{DiskModuleLoader, LirPassOptions, Session};

fn first_existing_path(candidates: impl IntoIterator<Item = PathBuf>) -> Option<PathBuf> {
    candidates.into_iter().find(|candidate| candidate.exists())
}

fn cwd_stdlib_candidates() -> Vec<PathBuf> {
    vec![
        PathBuf::from("../../library/stdlib"),
        PathBuf::from("../library/stdlib"),
        PathBuf::from("library/stdlib"),
        PathBuf::from("/library/stdlib"),
    ]
}

fn managed_stdlib_candidates() -> Vec<PathBuf> {
    vec![crate::config::managed_stdlib_root()]
}

fn executable_stdlib_candidates() -> Vec<PathBuf> {
    let Ok(exe_path) = std::env::current_exe() else {
        return Vec::new();
    };
    let Some(exe_dir) = exe_path.parent() else {
        return Vec::new();
    };

    exe_dir
        .ancestors()
        .take(6)
        .map(|ancestor| ancestor.join("library/stdlib"))
        .collect()
}

fn trusted_stdlib_candidates() -> Vec<PathBuf> {
    let mut candidates = Vec::new();

    if let Ok(x_root) = std::env::var("X_ROOT") {
        candidates.push(PathBuf::from(x_root).join("library/stdlib"));
    }

    candidates.extend(managed_stdlib_candidates());
    candidates.extend(executable_stdlib_candidates());

    if let Ok(manifest_dir) = std::env::var("CARGO_MANIFEST_DIR") {
        candidates.push(PathBuf::from(manifest_dir).join("../../library/stdlib"));
    }

    candidates
}

pub fn find_trusted_stdlib_source() -> Result<PathBuf, String> {
    if let Some(path) = first_existing_path(trusted_stdlib_candidates()) {
        return path
            .canonicalize()
            .map_err(|e| format!("无法规范化标准库路径 {}: {}", path.display(), e));
    }

    Err(format!(
        "无法找到可信标准库目录。请设置 X_ROOT，或确保 {} 存在，或从包含 library/stdlib 的已构建仓库环境运行 x。",
        crate::config::managed_stdlib_root().display()
    ))
}

/// 查找标准库文件路径
pub fn find_stdlib_path() -> Result<PathBuf, String> {
    // 显式环境变量优先于推断路径
    if let Ok(x_root) = std::env::var("X_ROOT") {
        let path = PathBuf::from(x_root).join("library/stdlib");
        if path.exists() {
            return Ok(path);
        }
    }

    // 已安装工具优先使用复制到 X_HOME 下的托管标准库
    if let Some(path) = first_existing_path(managed_stdlib_candidates()) {
        return Ok(path);
    }

    // 开发场景允许直接从当前工作目录发现仓库内置标准库
    if let Some(path) = first_existing_path(cwd_stdlib_candidates()) {
        return Ok(path);
    }

    // 尝试从已构建的 x 可执行文件位置推断仓库根目录
    if let Some(path) = first_existing_path(executable_stdlib_candidates()) {
        return Ok(path);
    }

    // 对于开发构建，从 Cargo 环境查找
    if let Ok(manifest_dir) = std::env::var("CARGO_MANIFEST_DIR") {
        let path = PathBuf::from(manifest_dir)
            .join("../../library/stdlib")
            .canonicalize()
            .map_err(|e| format!("无法定位标准库: {}", e))?;
        if path.exists() {
            return Ok(path);
        }
    }

    Err(format!(
        "无法找到标准库目录。请设置 X_ROOT，或确保 {} 存在，或从包含 library/stdlib 的仓库相对位置运行 x。",
        crate::config::managed_stdlib_root().display()
    ))
}

/// CLI 编译流水线产物
pub struct PipelineOutput {
    pub ast: x_parser::ast::Program,
    pub hir: x_hir::Hir,
    pub mir: x_mir::MirModule,
    pub lir: x_lir::Program,
}

/// 为 `source` 创建 driver 会话，模块解析规则与 CLI 一致。
///
/// `run` / `compile` / `build` 都应通过它进入流水线；会话内部的查询缓存让
/// 同一进程内重复检查同一文件时不再重算任何阶段。模块解析规则本身由
/// [`x_driver::DiskModuleLoader`] 统一提供，CLI 不再重复实现。
pub fn create_session(source: &str, project_dir: &Path) -> Result<(Session, FileId), String> {
    let stdlib_dir = find_stdlib_path()?;
    let session = Session::new();
    let file = FileId::new(0);
    session.set_source(file, source);
    session.set_module_loader(Arc::new(DiskModuleLoader::new(
        stdlib_dir,
        project_dir.to_path_buf(),
    )));
    Ok((session, file))
}

pub fn run_pipeline(source: &str) -> Result<PipelineOutput, String> {
    let project_dir = std::env::current_dir().unwrap_or_else(|_| PathBuf::from("."));
    run_pipeline_with_project_dir(source, &project_dir)
}

/// Backend capability switches for the shared pipeline.
#[derive(Debug, Clone, Copy, Default)]
pub struct PipelineOptions {
    /// Emit typed list primitives (native and Zig understand them).
    pub typed_lists: bool,
    /// Rewrite loop string accumulation to runtime string builders
    /// (native and Zig link the `x_sb_*` runtime).
    pub string_builder: bool,
    /// Allocate compiler-generated objects from the runtime bump arena
    /// instead of libc malloc (native and Zig link `x_alloc_bytes`).
    pub arena_alloc: bool,
}

pub fn run_pipeline_with_project_dir(
    source: &str,
    project_dir: &Path,
) -> Result<PipelineOutput, String> {
    run_pipeline_with_options(source, project_dir, &PipelineOptions::default())
}

pub fn run_pipeline_with_options(
    source: &str,
    project_dir: &Path,
    options: &PipelineOptions,
) -> Result<PipelineOutput, String> {
    let (session, file) = create_session(source, project_dir)?;
    session.set_mir_options(x_mir::MirLowerOptions {
        typed_lists: options.typed_lists,
    });
    session.set_lir_options(LirPassOptions {
        string_builder: options.string_builder,
        arena_alloc: options.arena_alloc,
    });

    session
        .parse(file)
        .map_err(|error| format!("解析错误: {error}"))?;

    let ast = (*session
        .prepare(file)
        .map_err(|error| format!("模块解析错误: {error}"))?)
    .clone();

    // 显式跑类型检查以保留“类型检查错误”前缀；后面的 HIR 查询会命中缓存。
    session
        .check(file)
        .map_err(|error| format!("类型检查错误: {error}"))?;

    let hir = (*session
        .hir(file)
        .map_err(|error| format!("HIR 转换错误: {error}"))?)
    .clone();
    let mir = (*session
        .mir(file)
        .map_err(|error| format!("MIR 转换错误: {error}"))?)
    .clone();
    let lir = (*session
        .optimized_lir(file)
        .map_err(|error| format!("LIR 转换错误: {error}"))?)
    .clone();

    // 调试辅助：把后端实际收到的 LIR 落盘（X_DUMP_LIR 指向输出文件）。
    if let Ok(path) = std::env::var("X_DUMP_LIR") {
        let _ = std::fs::write(path, format!("{lir}"));
    }

    Ok(PipelineOutput { ast, hir, mir, lir })
}

pub fn type_check_with_big_stack(program: &x_parser::ast::Program) -> Result<(), String> {
    // 避免类型检查在复杂 AST 上触发栈溢出：在更大栈空间的线程里执行
    let program = program.clone();
    let handle = std::thread::Builder::new()
        .name("x-typecheck".to_string())
        .stack_size(32 * 1024 * 1024)
        .spawn(move || x_typechecker::type_check(&program))
        .map_err(|e| format!("无法启动类型检查线程: {}", e))?;

    match handle.join() {
        Ok(Ok(())) => Ok(()),
        Ok(Err(e)) => Err(format!("类型检查错误: {}", e)),
        Err(_) => Err("类型检查线程崩溃".to_string()),
    }
}

/// 使用大栈空间进行类型检查，并返回格式化的错误消息
pub fn type_check_with_big_stack_formatted(
    program: &x_parser::ast::Program,
    file: &str,
    source: &str,
) -> Result<(), String> {
    let program = program.clone();
    let file = file.to_string();
    let source = source.to_string();
    let handle = std::thread::Builder::new()
        .name("x-typecheck".to_string())
        .stack_size(32 * 1024 * 1024)
        .spawn(move || x_typechecker::type_check(&program))
        .map_err(|e| format!("无法启动类型检查线程: {}", e))?;

    match handle.join() {
        Ok(Ok(())) => Ok(()),
        Ok(Err(e)) => Err(format_type_error(&file, &source, &e)),
        Err(_) => Err("类型检查线程崩溃".to_string()),
    }
}

/// 格式化 driver 返回的结构化解析失败
pub fn format_parse_failure(file: &str, source: &str, failure: &x_driver::ParseFailure) -> String {
    if let Some(span) = failure.span {
        let (line, col) = span.line_col(source);
        let snippet = span.snippet(source);
        format!(
            "{}:{}:{}: {}\n  {} | {}",
            file,
            line,
            col,
            failure.message,
            line,
            snippet.trim_end()
        )
    } else {
        format!("{}: {}", file, failure.message)
    }
}

/// 格式化解析错误
pub fn format_parse_error(file: &str, source: &str, e: &x_parser::errors::ParseError) -> String {
    if let Some(span) = e.span() {
        let (line, col) = span.line_col(source);
        let snippet = span.snippet(source);
        format!(
            "{}:{}:{}: {}\n  {} | {}",
            file,
            line,
            col,
            e,
            line,
            snippet.trim_end()
        )
    } else {
        format!("{}: {}", file, e)
    }
}

/// 格式化类型错误
pub fn format_type_error(
    file: &str,
    source: &str,
    error: &x_typechecker::errors::TypeError,
) -> String {
    x_typechecker::format::format_type_error(file, source, error)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn format_parse_error_includes_location_and_snippet() {
        let file = "test.x";
        let source = "let x =\n";
        let parser = x_parser::parser::XParser::new();
        let err = parser.parse(source).expect_err("should fail");
        let msg = format_parse_error(file, source, &err);
        assert!(msg.contains("test.x:"), "{msg}");
        assert!(msg.contains(":1:"), "{msg}");
        assert!(msg.contains("="), "{msg}");
    }

    #[test]
    fn test_lexer_tokenization() {
        let source = "let x = 42;";
        let lexer = x_lexer::new_lexer(source);
        let tokens: Vec<_> = lexer.map(|t| t.unwrap().0).collect();
        // Verify key tokens are present
        assert!(tokens
            .iter()
            .any(|t| matches!(t, x_lexer::token::Token::Let)));
        assert!(tokens
            .iter()
            .any(|t| matches!(t, x_lexer::token::Token::Ident(_))));
    }

    #[test]
    fn test_parser_basic_program() {
        let source = "let x = 42;";
        let parser = x_parser::parser::XParser::new();
        let result = parser.parse(source);
        assert!(result.is_ok(), "Basic program should parse");
    }

    #[test]
    fn test_typechecker_basic_types() {
        let source = "let x: integer = 42;";
        let parser = x_parser::parser::XParser::new();
        let ast = parser.parse(source).expect("Should parse");
        // Type check should succeed
        let result = x_typechecker::type_check(&ast);
        assert!(
            result.is_ok(),
            "Type checking should pass for valid program"
        );
    }
}
