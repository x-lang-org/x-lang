use crate::pipeline;
use crate::project::Project;
use std::path::Path;
use std::time::Instant;

pub fn exec(file: Option<&str>, all_targets: bool) -> Result<(), String> {
    if let Some(f) = file {
        return check_file(f);
    }

    let project = Project::find()?;
    let start = Instant::now();

    crate::utils::status(
        "Checking",
        &format!(
            "{} v{} ({})",
            project.name(),
            project.version(),
            project.root.display()
        ),
    );

    let source_files = project.source_files();
    let mut error_count = 0;

    for path in &source_files {
        check_single_file(path, &mut error_count)?;
    }

    if all_targets {
        for path in project.test_files() {
            check_single_file(&path, &mut error_count)?;
        }
        for path in project.example_files() {
            check_single_file(&path, &mut error_count)?;
        }
    }

    let elapsed = start.elapsed();
    if error_count > 0 {
        Err(format!("检查发现 {} 个错误", error_count))
    } else {
        crate::utils::status(
            "Finished",
            &format!(
                "`dev` profile [unoptimized + debuginfo] target(s) in {}",
                crate::utils::elapsed_str(elapsed)
            ),
        );
        Ok(())
    }
}

/// Runs parse, import/prelude preparation, and type checking through the
/// driver, returning a formatted diagnostic on failure.
fn check_content(label: &str, content: &str, project_dir: &Path) -> Result<(), String> {
    let (session, file) = pipeline::create_session(content, project_dir)?;

    let parsed = session
        .parse_outcome(file)
        .map_err(|error| error.to_string())?;
    if let Some(failure) = &parsed.failure {
        return Err(pipeline::format_parse_failure(label, content, failure));
    }

    match session.check_outcome(file) {
        Ok(outcome) => match &outcome.failure {
            Some(error) => Err(pipeline::format_type_error(label, content, error)),
            None => Ok(()),
        },
        Err(error) => Err(format!("模块解析错误: {error}")),
    }
}

fn check_file(file: &str) -> Result<(), String> {
    let content =
        std::fs::read_to_string(file).map_err(|e| format!("无法读取文件 {}: {}", file, e))?;

    let project_dir = Path::new(file)
        .parent()
        .unwrap_or_else(|| Path::new("."))
        .to_path_buf();

    check_content(file, &content, &project_dir)?;

    crate::utils::status("Finished", "检查通过（语法 + 类型）");
    Ok(())
}

fn check_single_file(path: &std::path::Path, error_count: &mut usize) -> Result<(), String> {
    let content =
        std::fs::read_to_string(path).map_err(|e| format!("无法读取 {}: {}", path.display(), e))?;

    let path_str = path.display().to_string();
    let project_dir = path
        .parent()
        .unwrap_or_else(|| Path::new("."))
        .to_path_buf();

    if let Err(e) = check_content(&path_str, &content, &project_dir) {
        crate::utils::error(&e);
        *error_count += 1;
    }

    Ok(())
}
