//! Disk-backed module loader.
//!
//! The resolution rules are the ones the CLI has always used:
//!
//! - `std.X`, `std::X`, `std_X`, or `std` resolve inside the standard library
//!   directory (`std` alone is the prelude).
//! - Every other module path resolves inside the project directory, first as
//!   `<path>.x`, then as `<path>/index.x`.
//!
//! Tools own *where* the standard library lives (installation, `X_ROOT`, ...);
//! this loader only performs the lookup once it is told the two roots.

use std::path::{Path, PathBuf};
use std::sync::Arc;

use crate::ModuleLoader;

/// Loads modules from a standard-library directory and a project directory.
#[derive(Clone, Debug)]
pub struct DiskModuleLoader {
    stdlib_dir: PathBuf,
    project_dir: PathBuf,
}

impl DiskModuleLoader {
    /// Creates a loader rooted at `stdlib_dir` and `project_dir`.
    #[must_use]
    pub fn new(stdlib_dir: impl Into<PathBuf>, project_dir: impl Into<PathBuf>) -> Self {
        Self {
            stdlib_dir: stdlib_dir.into(),
            project_dir: project_dir.into(),
        }
    }

    /// Returns the standard-library root.
    #[must_use]
    pub fn stdlib_dir(&self) -> &Path {
        &self.stdlib_dir
    }

    /// Returns the project root used for non-`std` imports.
    #[must_use]
    pub fn project_dir(&self) -> &Path {
        &self.project_dir
    }

    /// Resolves `module_path` to an existing file, if any.
    #[must_use]
    pub fn resolve(&self, module_path: &str) -> Option<PathBuf> {
        let path_lower = module_path.to_lowercase();
        let is_std = path_lower.starts_with("std.")
            || path_lower.starts_with("std::")
            || path_lower == "std"
            || path_lower.starts_with("std_");

        if is_std {
            let module_name = module_path
                .trim_start_matches("std.")
                .trim_start_matches("std::")
                .trim_start_matches("std")
                .trim_start_matches("STD.")
                .trim_start_matches("STD::")
                .trim_start_matches("STD");
            let module_name = if let Some(stripped) = module_name.strip_prefix('_') {
                stripped
            } else if module_name.is_empty() {
                "prelude"
            } else {
                module_name
            };

            let direct = self.stdlib_dir.join(format!("{module_name}.x"));
            if direct.exists() {
                return Some(direct);
            }

            let nested = self
                .stdlib_dir
                .join(module_name.replace('.', "/"))
                .with_extension("x");
            if nested.exists() {
                return Some(nested);
            }
        }

        let module_file = self
            .project_dir
            .join(module_path.replace('.', "/"))
            .with_extension("x");
        if module_file.exists() {
            return Some(module_file);
        }

        let directory_module = self
            .project_dir
            .join(module_path.replace('.', "/"))
            .join("index.x");
        if directory_module.exists() {
            return Some(directory_module);
        }

        None
    }

    /// Resolves `module_path` to its sibling `.xif`, if the source and
    /// interface both exist.
    #[must_use]
    pub fn resolve_interface(&self, module_path: &str) -> Option<PathBuf> {
        self.resolve(module_path)
            .map(|path| path.with_extension("xif"))
            .filter(|path| path.exists())
    }

    fn read(path: &Path) -> Result<Arc<str>, String> {
        std::fs::read_to_string(path)
            .map(Arc::from)
            .map_err(|error| format!("cannot read module {}: {error}", path.display()))
    }
}

impl ModuleLoader for DiskModuleLoader {
    fn load_module(&self, module_path: &str) -> Result<Option<Arc<str>>, String> {
        match self.resolve(module_path) {
            Some(path) => Self::read(&path).map(Some),
            None => Ok(None),
        }
    }

    fn load_prelude(&self) -> Result<Arc<str>, String> {
        Self::read(&self.stdlib_dir.join("prelude.x"))
    }

    fn load_interface(&self, module_path: &str) -> Result<Option<Vec<u8>>, String> {
        match self.resolve_interface(module_path) {
            Some(path) => std::fs::read(&path)
                .map(Some)
                .map_err(|error| format!("cannot read interface {}: {error}", path.display())),
            None => Ok(None),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn stdlib() -> PathBuf {
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../library/stdlib")
    }

    fn project_dir() -> PathBuf {
        let unique = format!(
            "x-driver-disk-{}-{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .map_or(0, |duration| duration.as_nanos())
        );
        let dir = std::env::temp_dir().join(unique);
        std::fs::create_dir_all(&dir).expect("create temp project dir");
        std::fs::write(
            dir.join("utils.x"),
            "function add(a: integer) -> integer { a }\n",
        )
        .expect("write module");
        std::fs::create_dir_all(dir.join("nested")).expect("create nested dir");
        std::fs::write(
            dir.join("nested").join("index.x"),
            "function nested() -> integer { 1 }\n",
        )
        .expect("write nested module");
        dir
    }

    #[test]
    fn resolves_std_modules_and_prelude() {
        let loader = DiskModuleLoader::new(stdlib(), ".");
        assert_eq!(loader.resolve("std.types"), Some(stdlib().join("types.x")));
        assert_eq!(loader.resolve("std"), Some(stdlib().join("prelude.x")));
        assert!(loader.resolve("std.does_not_exist").is_none());
    }

    #[test]
    fn resolves_project_modules_and_directory_index() {
        let dir = project_dir();
        let loader = DiskModuleLoader::new(stdlib(), &dir);

        assert_eq!(loader.resolve("utils"), Some(dir.join("utils.x")));
        assert_eq!(loader.resolve("nested"), Some(dir.join("nested/index.x")));
        assert!(loader.resolve("missing").is_none());

        let text = loader
            .load_module("utils")
            .expect("load ok")
            .expect("module exists");
        assert!(text.contains("function add"));

        std::fs::remove_dir_all(dir).expect("clean temp project dir");
    }
}
