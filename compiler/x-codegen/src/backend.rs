//! Backend contract and registry.
//!
//! XCA2 replaces the LIR-based [`CodeGenerator`](crate::CodeGenerator) path
//! with backends that consume XIR plus `x-abi`. This module defines that
//! contract:
//!
//! - [`Backend`] describes capabilities and separates legalization, emission,
//!   and linking (linking is optional).
//! - [`BackendRegistry`] keeps type-erased backends keyed by name so the driver
//!   can select one without knowing its configuration type.
//!
//! Existing backends still implement [`CodeGenerator`](crate::CodeGenerator);
//! they migrate one at a time once they can consume XIR.

use std::collections::BTreeMap;
use std::fmt;
use std::io::Write;
use std::path::Path;

use x_abi::TargetSpec;
use x_xir::{Context, Module, VerifyError};

pub use x_abi::Endian;

/// Backend performance tier.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Tier {
    /// Native-quality backend: consumes XIR + `x-abi`, passes conformance.
    Tier1,
    /// Portable source backend: correct and debuggable, not optimized.
    Tier2,
}

/// SIMD capability advertised by a backend.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SimdLevel {
    /// No SIMD.
    None,
    /// Baseline vector types.
    Baseline,
    /// Target-specific vector extensions.
    Full,
}

/// Debug-information level a backend can produce.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DebugInfoLevel {
    /// No debug information.
    None,
    /// Line tables only.
    LineTables,
    /// Line tables plus variables and types.
    Full,
}

/// What a backend can do. The driver consults this before passing XIR to it.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct BackendCapabilities {
    /// Performance tier.
    pub tier: Tier,
    /// The backend needs structured control flow instead of raw CFG.
    pub structured_cfg: bool,
    /// Exceptions are available for FFI boundaries.
    pub exceptions: bool,
    /// Threads are supported.
    pub threads: bool,
    /// SIMD level.
    pub simd: SimdLevel,
    /// Debug-information level.
    pub debug_info: DebugInfoLevel,
    /// Pointer width in bits.
    pub pointer_width: u8,
    /// Target endianness.
    pub endian: Endian,
}

impl Default for BackendCapabilities {
    fn default() -> Self {
        Self {
            tier: Tier::Tier2,
            structured_cfg: true,
            exceptions: false,
            threads: true,
            simd: SimdLevel::None,
            debug_info: DebugInfoLevel::None,
            pointer_width: 64,
            endian: Endian::Little,
        }
    }
}

/// Kind of file produced by [`emit`](Backend::emit).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ArtifactKind {
    /// Generated source code.
    Source,
    /// Object file or other relocatable artifact.
    Object,
    /// Final executable.
    Executable,
    /// Interface/metadata file.
    Interface,
    /// Debug information.
    DebugInfo,
    /// Anything else.
    Other,
}

/// One emitted file.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Artifact {
    /// File name, without directories.
    pub name: String,
    /// File contents.
    pub bytes: Vec<u8>,
    /// Artifact category.
    pub kind: ArtifactKind,
}

impl Artifact {
    /// Creates an artifact.
    #[must_use]
    pub fn new(name: impl Into<String>, bytes: Vec<u8>, kind: ArtifactKind) -> Self {
        Self {
            name: name.into(),
            bytes,
            kind,
        }
    }

    /// Creates a source artifact from UTF-8 text.
    #[must_use]
    pub fn source(name: impl Into<String>, text: &str) -> Self {
        Self::new(name, text.as_bytes().to_vec(), ArtifactKind::Source)
    }
}

/// Everything a backend produced in one emission.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct EmitOutput {
    /// Main artifact, when the backend emits one.
    pub primary: Option<Artifact>,
    /// Additional artifacts (source maps, interface files, ...).
    pub files: Vec<Artifact>,
    /// Inline runtime or support files the caller must link.
    pub dependencies: Vec<Artifact>,
    /// Non-fatal diagnostics (for example an explicit Tier2 difference).
    pub diagnostics: Vec<String>,
}

/// Options for [`Backend::link`].
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LinkOptions {
    /// Target being linked.
    pub target: TargetSpec,
    /// Optimize the final artifact.
    pub optimize: bool,
    /// Keep debug information.
    pub debug_info: bool,
    /// Extra libraries to link.
    pub libraries: Vec<String>,
}

impl Default for LinkOptions {
    fn default() -> Self {
        Self {
            target: TargetSpec::x86_64_linux(),
            optimize: true,
            debug_info: false,
            libraries: Vec::new(),
        }
    }
}

/// Backend failure.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum BackendError {
    /// The backend cannot do this at all (for example linking in a pure
    /// source backend).
    Unsupported {
        /// Missing capability.
        feature: String,
    },
    /// Legalization rejected the module.
    Legalize {
        /// Description of the rejection.
        message: String,
    },
    /// Emission failed atomically.
    Emit {
        /// Description of the failure.
        message: String,
    },
    /// Linking failed.
    Link {
        /// Description of the failure.
        message: String,
    },
    /// The module did not verify before emission.
    Verification {
        /// Verification errors.
        errors: Vec<VerifyError>,
    },
    /// An I/O operation failed.
    Io {
        /// Description of the failure.
        message: String,
    },
}

impl fmt::Display for BackendError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Unsupported { feature } => write!(f, "backend does not support {feature}"),
            Self::Legalize { message } => write!(f, "legalization failed: {message}"),
            Self::Emit { message } => write!(f, "emission failed: {message}"),
            Self::Link { message } => write!(f, "linking failed: {message}"),
            Self::Verification { errors } => {
                write!(f, "module failed verification: ")?;
                for (index, error) in errors.iter().enumerate() {
                    if index != 0 {
                        write!(f, "; ")?;
                    }
                    write!(f, "{error}")?;
                }
                Ok(())
            }
            Self::Io { message } => write!(f, "I/O failed: {message}"),
        }
    }
}

impl std::error::Error for BackendError {}

impl BackendError {
    /// Wraps an I/O error.
    #[must_use]
    pub fn io(error: &std::io::Error) -> Self {
        Self::Io {
            message: error.to_string(),
        }
    }
}

/// Contract for an XIR-consuming backend.
///
/// `link` is optional: source backends return
/// [`BackendError::Unsupported`] and let the driver call external tools.
pub trait Backend {
    /// Backend-specific construction/configuration.
    type Config;

    /// Reports what this backend supports.
    fn capabilities(&self) -> BackendCapabilities;

    /// Rewrites the module into the subset this backend accepts.
    ///
    /// # Errors
    ///
    /// Returns [`BackendError::Legalize`] when the module cannot be legalized.
    fn legalize(
        &self,
        context: &mut Context,
        module: &mut Module,
        target: &TargetSpec,
    ) -> Result<(), BackendError>;

    /// Emits the module.
    ///
    /// # Errors
    ///
    /// Returns [`BackendError`] when emission fails.
    fn emit(
        &mut self,
        context: &Context,
        module: &Module,
        out: &mut dyn Write,
    ) -> Result<EmitOutput, BackendError>;

    /// Links artifacts into `out`.
    ///
    /// # Errors
    ///
    /// Returns [`BackendError::Unsupported`] for pure source backends.
    fn link(
        &self,
        inputs: &[Artifact],
        out: &Path,
        options: &LinkOptions,
    ) -> Result<(), BackendError>;
}

/// Object-safe view of a [`Backend`], used by [`BackendRegistry`].
///
/// The associated `Config` never appears in these methods, so every backend
/// can be type-erased regardless of its configuration type.
pub trait DynBackend {
    /// Reports what this backend supports.
    fn capabilities(&self) -> BackendCapabilities;
    /// Rewrites the module into the backend's legal subset.
    ///
    /// # Errors
    ///
    /// Returns [`BackendError::Legalize`] on failure.
    fn legalize(
        &self,
        context: &mut Context,
        module: &mut Module,
        target: &TargetSpec,
    ) -> Result<(), BackendError>;
    /// Emits the module.
    ///
    /// # Errors
    ///
    /// Returns [`BackendError`] on failure.
    fn emit(
        &mut self,
        context: &Context,
        module: &Module,
        out: &mut dyn Write,
    ) -> Result<EmitOutput, BackendError>;
    /// Links artifacts.
    ///
    /// # Errors
    ///
    /// Returns [`BackendError::Unsupported`] for pure source backends.
    fn link(
        &self,
        inputs: &[Artifact],
        out: &Path,
        options: &LinkOptions,
    ) -> Result<(), BackendError>;
}

impl<T: Backend> DynBackend for T {
    fn capabilities(&self) -> BackendCapabilities {
        Backend::capabilities(self)
    }

    fn legalize(
        &self,
        context: &mut Context,
        module: &mut Module,
        target: &TargetSpec,
    ) -> Result<(), BackendError> {
        Backend::legalize(self, context, module, target)
    }

    fn emit(
        &mut self,
        context: &Context,
        module: &Module,
        out: &mut dyn Write,
    ) -> Result<EmitOutput, BackendError> {
        Backend::emit(self, context, module, out)
    }

    fn link(
        &self,
        inputs: &[Artifact],
        out: &Path,
        options: &LinkOptions,
    ) -> Result<(), BackendError> {
        Backend::link(self, inputs, out, options)
    }
}

/// Name-keyed backend registry with deterministic iteration order.
#[derive(Default)]
pub struct BackendRegistry {
    backends: BTreeMap<String, Box<dyn DynBackend>>,
}

impl fmt::Debug for BackendRegistry {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("BackendRegistry")
            .field("names", &self.names().collect::<Vec<_>>())
            .finish()
    }
}

impl BackendRegistry {
    /// Creates an empty registry.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Registers `backend` under `name`, returning any previous backend.
    pub fn register<B: Backend + 'static>(
        &mut self,
        name: impl Into<String>,
        backend: B,
    ) -> Option<Box<dyn DynBackend>> {
        self.backends.insert(name.into(), Box::new(backend))
    }

    /// Returns a registered backend.
    #[must_use]
    pub fn get(&self, name: &str) -> Option<&dyn DynBackend> {
        self.backends.get(name).map(Box::as_ref)
    }

    /// Returns a registered backend for mutation.
    #[must_use]
    pub fn get_mut(&mut self, name: &str) -> Option<&mut Box<dyn DynBackend>> {
        self.backends.get_mut(name)
    }

    /// Returns the capabilities of a registered backend.
    #[must_use]
    pub fn capabilities(&self, name: &str) -> Option<BackendCapabilities> {
        self.get(name).map(DynBackend::capabilities)
    }

    /// Returns registered names in sorted order.
    pub fn names(&self) -> impl Iterator<Item = &str> {
        self.backends.keys().map(String::as_str)
    }

    /// Number of registered backends.
    #[must_use]
    pub fn len(&self) -> usize {
        self.backends.len()
    }

    /// Returns whether the registry is empty.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.backends.is_empty()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[derive(Default)]
    struct EchoBackend {
        emitted: bool,
    }

    impl Backend for EchoBackend {
        type Config = ();

        fn capabilities(&self) -> BackendCapabilities {
            BackendCapabilities {
                tier: Tier::Tier1,
                debug_info: DebugInfoLevel::LineTables,
                ..BackendCapabilities::default()
            }
        }

        fn legalize(
            &self,
            _context: &mut Context,
            _module: &mut Module,
            _target: &TargetSpec,
        ) -> Result<(), BackendError> {
            Ok(())
        }

        fn emit(
            &mut self,
            _context: &Context,
            _module: &Module,
            out: &mut dyn Write,
        ) -> Result<EmitOutput, BackendError> {
            out.write_all(b"ok")
                .map_err(|error| BackendError::io(&error))?;
            self.emitted = true;
            Ok(EmitOutput {
                primary: Some(Artifact::source("out.txt", "ok")),
                diagnostics: vec!["echo".to_string()],
                ..EmitOutput::default()
            })
        }

        fn link(
            &self,
            _inputs: &[Artifact],
            _out: &Path,
            _options: &LinkOptions,
        ) -> Result<(), BackendError> {
            Err(BackendError::Unsupported {
                feature: "link".to_string(),
            })
        }
    }

    #[test]
    fn a_registered_backend_is_reachable_through_the_trait_object() {
        let mut registry = BackendRegistry::new();
        assert!(registry.is_empty());
        registry.register("echo", EchoBackend::default());
        assert_eq!(registry.len(), 1);
        assert_eq!(registry.names().collect::<Vec<_>>(), vec!["echo"]);

        let capabilities = registry.capabilities("echo").expect("registered");
        assert_eq!(capabilities.tier, Tier::Tier1);
        assert_eq!(capabilities.debug_info, DebugInfoLevel::LineTables);

        let context = Context::new();
        let module = Module::new();
        let backend = registry.get_mut("echo").expect("registered");
        let mut output = Vec::new();
        let emitted = backend
            .emit(&context, &module, &mut output)
            .expect("emission succeeds");
        assert_eq!(output, b"ok");
        assert_eq!(emitted.primary.expect("primary").name, "out.txt");
        assert_eq!(emitted.diagnostics, vec!["echo".to_string()]);

        let link = backend.link(&[], Path::new("out"), &LinkOptions::default());
        assert!(matches!(link, Err(BackendError::Unsupported { .. })));
    }

    #[test]
    fn re_registering_a_name_replaces_the_old_backend() {
        let mut registry = BackendRegistry::new();
        assert!(registry.register("echo", EchoBackend::default()).is_none());
        assert!(registry.register("echo", EchoBackend::default()).is_some());
        assert_eq!(registry.len(), 1);
    }
}
