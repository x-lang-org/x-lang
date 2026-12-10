//! `.xif` files for imported modules: write, read back, and freshness checks.

use std::path::{Path, PathBuf};

use x_base::FileId;
use x_driver::{DiskModuleLoader, InterfaceStatus, Session};

fn stdlib() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../library/stdlib")
}

fn temp_project() -> std::io::Result<PathBuf> {
    let unique = format!(
        "x-driver-interface-{}-{}",
        std::process::id(),
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map_or(0, |duration| duration.as_nanos())
    );
    let dir = std::env::temp_dir().join(unique);
    std::fs::create_dir_all(&dir)?;
    std::fs::write(
        dir.join("utils.x"),
        "export function add(a: integer, b: integer) -> integer { a + b }\n",
    )?;
    Ok(dir)
}

fn session_for(dir: &Path, source: &str) -> (Session, FileId) {
    let session = Session::new();
    let file = FileId::new(0);
    session.set_source(file, source);
    session.set_module_loader(std::sync::Arc::new(DiskModuleLoader::new(stdlib(), dir)));
    (session, file)
}

#[test]
fn writes_and_verifies_a_module_interface() {
    let dir = temp_project().expect("create temp project");
    let (session, _file) = session_for(&dir, "");

    let missing = session.module_interface("utils").expect("module interface");
    assert_eq!(missing.status, InterfaceStatus::Missing);
    assert!(
        missing
            .interface
            .functions
            .iter()
            .any(|function| function.name == "add")
    );

    let bytes = missing.interface.encode().expect("encode interface");
    std::fs::write(dir.join("utils.xif"), bytes).expect("write interface");

    let (verified_session, _file) = session_for(&dir, "");
    let verified = verified_session
        .module_interface("utils")
        .expect("module interface");
    assert_eq!(verified.status, InterfaceStatus::Verified);
    assert_eq!(*verified.interface, *missing.interface);

    std::fs::remove_dir_all(dir).expect("clean temp project dir");
}

#[test]
fn stale_interface_is_reported_without_blocking_the_pipeline() {
    let dir = temp_project().expect("create temp project");
    let (session, _file) = session_for(&dir, "");
    let interface = session.module_interface("utils").expect("module interface");
    std::fs::write(
        dir.join("utils.xif"),
        interface.interface.encode().expect("encode interface"),
    )
    .expect("write interface");

    std::fs::write(
        dir.join("utils.x"),
        "export function add(a: integer, b: integer) -> string { \"changed\" }\n",
    )
    .expect("rewrite module");

    let (stale_session, _file) = session_for(&dir, "");
    let stale = stale_session
        .module_interface("utils")
        .expect("module interface");
    assert_eq!(stale.status, InterfaceStatus::Stale);
    assert_eq!(
        stale.interface.functions[0].return_type,
        Some(x_xif::TypeRepr::String)
    );

    std::fs::remove_dir_all(dir).expect("clean temp project dir");
}

#[test]
fn corrupt_interface_is_reported() {
    let dir = temp_project().expect("create temp project");
    std::fs::write(dir.join("utils.xif"), b"not an interface").expect("write corrupt interface");

    let (session, _file) = session_for(&dir, "");
    let corrupt = session.module_interface("utils").expect("module interface");
    assert!(
        matches!(corrupt.status, InterfaceStatus::Invalid(_)),
        "{:?}",
        corrupt.status
    );

    std::fs::remove_dir_all(dir).expect("clean temp project dir");
}

#[test]
fn import_report_resolves_each_module_path() {
    let dir = temp_project().expect("create temp project");
    let (session, _file) = session_for(&dir, "");
    let interface = session.module_interface("utils").expect("module interface");
    std::fs::write(
        dir.join("utils.xif"),
        interface.interface.encode().expect("encode interface"),
    )
    .expect("write interface");

    let (app_session, file) = session_for(&dir, "import utils\nimport missing\n");
    let report = app_session.import_interfaces(file).expect("import report");
    assert_eq!(report.len(), 2);
    assert_eq!(report[0].module_path, "utils");
    assert_eq!(report[0].status, InterfaceStatus::Verified);
    assert_eq!(report[1].module_path, "missing");
    assert!(
        matches!(report[1].status, InterfaceStatus::Unresolved(_)),
        "{:?}",
        report[1].status
    );

    std::fs::remove_dir_all(dir).expect("clean temp project dir");
}
