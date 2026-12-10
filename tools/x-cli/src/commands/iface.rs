//! `x iface`: inspect, verify, or export a compiled `.xif` interface.

use std::fmt::Write as _;
use std::path::Path;

use crate::pipeline;

/// Runs the interface command.
///
/// Without `--output` the command prints a summary (crate name, function
/// count, payload hash). `--json` prints the interface as JSON, and
/// `--verify-imports` reports the freshness of every imported module's
/// `.xif`.
pub fn exec(
    file: &str,
    output: Option<&str>,
    json: bool,
    verify_imports: bool,
) -> Result<(), String> {
    let content =
        std::fs::read_to_string(file).map_err(|error| format!("无法读取文件 {file}: {error}"))?;
    let project_dir = Path::new(file).parent().unwrap_or_else(|| Path::new("."));
    let (session, file_id) = pipeline::create_session(&content, project_dir)?;

    let interface = session
        .interface(file_id)
        .map_err(|error| error.to_string())?;

    if verify_imports {
        let report = session
            .import_interfaces(file_id)
            .map_err(|error| error.to_string())?;
        if report.is_empty() {
            eprintln!("没有 import 声明");
        }
        for item in report.iter() {
            eprintln!("{}: {:?}", item.module_path, item.status);
        }
    }

    if json {
        print!("{}", interface.to_json());
        return Ok(());
    }

    if let Some(path) = output {
        let bytes = interface.encode().map_err(|error| error.to_string())?;
        std::fs::write(path, bytes).map_err(|error| format!("无法写入接口文件 {path}: {error}"))?;
        crate::utils::status("Wrote", path);
        return Ok(());
    }

    let hash = interface
        .content_hash()
        .map_err(|error| error.to_string())?;
    println!("crate: {}", interface.crate_name);
    println!("functions: {}", interface.functions.len());
    println!("hash: {}", hex(&hash));
    Ok(())
}

fn hex(bytes: &[u8]) -> String {
    bytes.iter().fold(String::new(), |mut out, byte| {
        // Writing into a String cannot fail.
        let _ = write!(out, "{byte:02x}");
        out
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn temp_path(name: &str) -> std::path::PathBuf {
        let unique = format!(
            "x-cli-iface-{}-{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .map_or(0, |duration| duration.as_nanos())
        );
        std::env::temp_dir().join(unique).join(name)
    }

    #[test]
    fn writes_a_decodable_interface_file() {
        let dir = temp_path("project");
        std::fs::create_dir_all(&dir).expect("create temp dir");
        let source_path = dir.join("sample.x");
        std::fs::write(
            &source_path,
            "export function add(a: integer, b: integer) -> integer { a + b }\n",
        )
        .expect("write source");
        let interface_path = dir.join("sample.xif");

        exec(
            source_path.to_str().expect("utf-8 path"),
            Some(interface_path.to_str().expect("utf-8 path")),
            false,
            false,
        )
        .expect("iface export");

        let bytes = std::fs::read(&interface_path).expect("read xif");
        assert!(bytes.starts_with(b"XIF\x1a"), "unexpected magic");
        assert!(bytes.len() > 32);

        std::fs::remove_dir_all(&dir).expect("clean temp dir");
    }
}
