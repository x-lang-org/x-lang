use crate::pipeline;
use crate::project::Project;
use crate::utils;
use std::time::Instant;

pub fn exec(filter: Option<&str>, no_run: bool) -> Result<(), String> {
    let project = Project::find()?;
    let start = Instant::now();

    utils::status(
        "Benchmarking",
        &format!("{} v{}", project.name(), project.version()),
    );

    let mut bench_files = project.bench_files();

    if bench_files.is_empty() {
        utils::note("未找到基准测试文件");
        utils::note("在 benches/ 目录下创建 .x 文件来添加基准测试");
        return Ok(());
    }

    if let Some(pattern) = filter {
        bench_files.retain(|p| p.to_str().is_some_and(|s| s.contains(pattern)));
    }

    for path in &bench_files {
        let name = path
            .strip_prefix(&project.root)
            .unwrap_or(path)
            .display()
            .to_string();

        let content = match std::fs::read_to_string(path) {
            Ok(c) => c,
            Err(e) => {
                utils::error(&format!("{}: 无法读取: {}", name, e));
                continue;
            }
        };

        let project_dir = path.parent().unwrap_or_else(|| std::path::Path::new("."));
        let (session, file_id) = match pipeline::create_session(&content, project_dir) {
            Ok(pair) => pair,
            Err(e) => {
                utils::error(&format!("{}: 无法创建编译会话: {}", name, e));
                continue;
            }
        };

        match session.parse_outcome(file_id) {
            Ok(outcome) => {
                if let Some(failure) = &outcome.failure {
                    utils::error(&pipeline::format_parse_failure(
                        &path.display().to_string(),
                        &content,
                        failure,
                    ));
                    continue;
                }
            }
            Err(e) => {
                utils::error(&format!("{}: 解析失败: {}", name, e));
                continue;
            }
        }

        let program = match session.prepare(file_id) {
            Ok(program) => program,
            Err(e) => {
                utils::error(&format!("{}: 无法加载 prelude/模块: {}", name, e));
                continue;
            }
        };

        if let Err(e) = session.check(file_id) {
            utils::error(&format!("{}: 类型检查失败: {}", name, e));
            continue;
        }

        if !no_run {
            let bench_start = Instant::now();
            let mut interpreter = x_interpreter::Interpreter::new();
            match interpreter.run(&program) {
                Ok(_) => {
                    let bench_elapsed = bench_start.elapsed();
                    println!("bench {} ... {} ns/iter", name, bench_elapsed.as_nanos());
                }
                Err(e) => {
                    utils::error(&format!("{}: {}", name, e));
                }
            }
        }
    }

    let elapsed = start.elapsed();
    utils::status(
        "Finished",
        &format!("bench target(s) in {}", utils::elapsed_str(elapsed)),
    );
    Ok(())
}
