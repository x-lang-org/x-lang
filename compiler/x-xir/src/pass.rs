//! Pass manager.
//!
//! Passes run in insertion order over a mutable [`Context`] and [`Module`]. The
//! manager can verify after every pass and can capture a deterministic textual
//! snapshot of each intermediate module for `--print-ir-after-all`.

use std::fmt;

use crate::context::Context;
use crate::ir::Module;
use crate::print::print_module;
use crate::verifier::{verify_module, VerifyError};

/// One transformation pass.
pub trait Pass {
    /// Stable pass name shown in snapshots and diagnostics.
    fn name(&self) -> &str;

    /// Runs the pass. Returning `Err` aborts the pipeline.
    fn run(&mut self, context: &mut Context, module: &mut Module) -> Result<(), String>;
}

/// Pass manager configuration.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct PassManagerOptions {
    /// Verify the module after every pass.
    pub verify_after_each: bool,
    /// Capture the printed module after every pass.
    pub print_after_each: bool,
}

impl Default for PassManagerOptions {
    fn default() -> Self {
        Self {
            verify_after_each: true,
            print_after_each: false,
        }
    }
}

impl PassManagerOptions {
    /// Default options: verification on, printing off.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Enables or disables per-pass verification.
    #[must_use]
    pub fn with_verification(mut self, enabled: bool) -> Self {
        self.verify_after_each = enabled;
        self
    }

    /// Enables or disables per-pass module snapshots.
    #[must_use]
    pub fn with_printing(mut self, enabled: bool) -> Self {
        self.print_after_each = enabled;
        self
    }
}

/// One printed module captured after a pass.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PassSnapshot {
    /// Name of the pass that produced this module.
    pub pass: String,
    /// Deterministic textual form of the module.
    pub module: String,
}

/// Output of a pass-manager run.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct PassReport {
    /// Snapshots in pass order; empty unless printing is enabled.
    pub snapshots: Vec<PassSnapshot>,
}

impl PassReport {
    /// Number of snapshots.
    #[must_use]
    pub fn len(&self) -> usize {
        self.snapshots.len()
    }

    /// Returns whether no snapshots were captured.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.snapshots.is_empty()
    }
}

/// Why a pass-manager run stopped.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum PassError {
    /// A pass returned an error.
    Failed {
        /// Pass name.
        pass: String,
        /// Error message from the pass.
        message: String,
    },
    /// The module failed verification after a pass.
    Verification {
        /// Pass name that produced the invalid module.
        pass: String,
        /// Verification failures.
        errors: Vec<VerifyError>,
    },
}

impl fmt::Display for PassError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Failed { pass, message } => write!(f, "pass `{pass}` failed: {message}"),
            Self::Verification { pass, errors } => {
                write!(f, "pass `{pass}` produced an invalid module: ")?;
                for (index, error) in errors.iter().enumerate() {
                    if index != 0 {
                        write!(f, "; ")?;
                    }
                    write!(f, "{error}")?;
                }
                Ok(())
            }
        }
    }
}

impl std::error::Error for PassError {}

/// Ordered pass pipeline.
pub struct PassManager {
    passes: Vec<Box<dyn Pass>>,
    options: PassManagerOptions,
}

impl Default for PassManager {
    fn default() -> Self {
        Self::new()
    }
}

impl fmt::Debug for PassManager {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let names: Vec<&str> = self.passes.iter().map(|pass| pass.name()).collect();
        f.debug_struct("PassManager")
            .field("passes", &names)
            .field("options", &self.options)
            .finish()
    }
}

impl PassManager {
    /// Creates an empty manager with default options.
    #[must_use]
    pub fn new() -> Self {
        Self {
            passes: Vec::new(),
            options: PassManagerOptions::default(),
        }
    }

    /// Creates an empty manager with explicit options.
    #[must_use]
    pub fn with_options(options: PassManagerOptions) -> Self {
        Self {
            passes: Vec::new(),
            options,
        }
    }

    /// Returns the current options.
    #[must_use]
    pub fn options(&self) -> PassManagerOptions {
        self.options
    }

    /// Appends a pass.
    pub fn add(&mut self, pass: Box<dyn Pass>) -> &mut Self {
        self.passes.push(pass);
        self
    }

    /// Number of passes.
    #[must_use]
    pub fn len(&self) -> usize {
        self.passes.len()
    }

    /// Returns whether the manager has no passes.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.passes.is_empty()
    }

    /// Runs every pass in order.
    ///
    /// # Errors
    ///
    /// Returns [`PassError::Failed`] when a pass fails and
    /// [`PassError::Verification`] when the module is invalid after a pass.
    pub fn run(
        &mut self,
        context: &mut Context,
        module: &mut Module,
    ) -> Result<PassReport, PassError> {
        let options = self.options;
        let mut report = PassReport::default();
        for pass in &mut self.passes {
            let name = pass.name().to_string();
            pass.run(context, module)
                .map_err(|message| PassError::Failed {
                    pass: name.clone(),
                    message,
                })?;
            if options.verify_after_each {
                if let Err(errors) = verify_module(context, module) {
                    return Err(PassError::Verification { pass: name, errors });
                }
            }
            if options.print_after_each {
                report.snapshots.push(PassSnapshot {
                    pass: name,
                    module: print_module(context, module),
                });
            }
        }
        Ok(report)
    }
}
