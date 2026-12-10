//! Dialect conversion.
//!
//! A [`ConversionTarget`] declares which operations and types are legal. The
//! [`apply_conversion`] driver repeatedly rewrites illegal operations with the
//! supplied [`RewritePattern`]s until the module reaches a fixed point or an
//! illegal operation has no pattern. Illegal operations are never skipped.
//!
//! Patterns rewrite one operation in place. A replacement must define the same
//! number of results as the original, so existing SSA uses stay valid; changing
//! a value's type is a separate concern left to a later type converter.

use std::collections::HashSet;
use std::fmt;

use x_base::Symbol;

use crate::context::Context;
use crate::id::{LocationId, OpName, TypeId};
use crate::ir::{Module, Operation, Region};

/// Maximum number of whole-module rewrite rounds before the driver gives up.
const MAX_ROUNDS: usize = 1024;

/// Declares which operations and types a conversion accepts.
#[derive(Clone, Debug, Default)]
pub struct ConversionTarget {
    /// Individually legal operations.
    pub legal_ops: HashSet<OpName>,
    /// Legal types. An empty set accepts every type.
    pub legal_types: HashSet<TypeId>,
    /// Dialects whose operations are all legal.
    pub legal_dialects: HashSet<Symbol>,
}

impl ConversionTarget {
    /// Creates a target where nothing is legal.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Marks one operation legal.
    pub fn legal_op(&mut self, name: OpName) -> &mut Self {
        self.legal_ops.insert(name);
        self
    }

    /// Marks every operation of `dialect` legal.
    pub fn legal_dialect(&mut self, dialect: Symbol) -> &mut Self {
        self.legal_dialects.insert(dialect);
        self
    }

    /// Marks one type legal.
    pub fn legal_type(&mut self, ty: TypeId) -> &mut Self {
        self.legal_types.insert(ty);
        self
    }

    /// Returns whether `name` is legal by operation or dialect.
    #[must_use]
    pub fn is_legal_op(&self, name: OpName) -> bool {
        self.legal_ops.contains(&name) || self.legal_dialects.contains(&name.dialect)
    }

    /// Returns whether `ty` is legal. An empty type set accepts everything.
    #[must_use]
    pub fn is_legal_type(&self, ty: TypeId) -> bool {
        self.legal_types.is_empty() || self.legal_types.contains(&ty)
    }

    /// Returns whether the target restricts types at all.
    #[must_use]
    pub fn checks_types(&self) -> bool {
        !self.legal_types.is_empty()
    }
}

/// Why conversion failed.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ConversionError {
    /// No pattern rewrote an illegal operation.
    IllegalOp {
        /// Qualified operation name.
        op: String,
        /// Source location of the operation.
        location: LocationId,
    },
    /// An operation is legal by name but produces a type the target rejects.
    IllegalType {
        /// Qualified operation name.
        op: String,
        /// The offending type.
        ty: TypeId,
        /// Source location of the operation.
        location: LocationId,
    },
    /// A pattern replaced an operation with a different number of results.
    ResultCountMismatch {
        /// Qualified operation name of the original operation.
        op: String,
        /// Number of results in the original operation.
        expected: usize,
        /// Number of results in the replacement.
        actual: usize,
        /// Source location of the original operation.
        location: LocationId,
    },
    /// Rewriting did not reach a fixed point.
    DidNotConverge { rounds: usize },
}

impl fmt::Display for ConversionError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::IllegalOp { op, location } => {
                write!(f, "no pattern can legalize operation `{op}` ({location})")
            }
            Self::IllegalType { op, ty, location } => write!(
                f,
                "operation `{op}` has illegal type {ty} after conversion ({location})"
            ),
            Self::ResultCountMismatch {
                op,
                expected,
                actual,
                location,
            } => write!(
                f,
                "pattern changed the result count of `{op}` from {expected} to {actual} ({location})"
            ),
            Self::DidNotConverge { rounds } => {
                write!(f, "conversion did not converge after {rounds} rounds")
            }
        }
    }
}

impl std::error::Error for ConversionError {}

/// One rewrite rule. Called for illegal operations only.
pub trait RewritePattern {
    /// Returns a replacement for `op`, or `None` when the pattern does not
    /// apply. The replacement must define the same number of results.
    fn match_and_rewrite(&self, op: &Operation, context: &mut Context) -> Option<Operation>;
}

/// Legalizes every illegal operation in `module`.
///
/// The driver converts nested regions before their parent operation, repeats
/// whole-module rounds until no operation changes, and reports the first
/// illegal operation that no pattern can rewrite.
///
/// # Errors
///
/// Returns [`ConversionError`] for unlegalizable operations, illegal result
/// types, patterns that change the result count, or non-convergence.
pub fn apply_conversion(
    context: &mut Context,
    module: &mut Module,
    target: &ConversionTarget,
    patterns: &[Box<dyn RewritePattern>],
) -> Result<(), ConversionError> {
    for _ in 0..MAX_ROUNDS {
        if !convert_module(context, module, target, patterns)? {
            return Ok(());
        }
    }
    Err(ConversionError::DidNotConverge { rounds: MAX_ROUNDS })
}

fn convert_module(
    context: &mut Context,
    module: &mut Module,
    target: &ConversionTarget,
    patterns: &[Box<dyn RewritePattern>],
) -> Result<bool, ConversionError> {
    let mut changed = false;
    for op in &mut module.ops {
        changed |= convert_operation(context, op, target, patterns)?;
    }
    Ok(changed)
}

fn convert_region(
    context: &mut Context,
    region: &mut Region,
    target: &ConversionTarget,
    patterns: &[Box<dyn RewritePattern>],
) -> Result<bool, ConversionError> {
    let mut changed = false;
    for block in &mut region.blocks {
        if target.checks_types() {
            for &arg in &block.args {
                if let Some(ty) = context.value_type(arg) {
                    if !target.is_legal_type(ty) {
                        return Err(ConversionError::IllegalType {
                            op: "block argument".to_string(),
                            ty,
                            location: LocationId::default(),
                        });
                    }
                }
            }
        }
        for op in &mut block.ops {
            changed |= convert_operation(context, op, target, patterns)?;
        }
        if let Some(terminator) = &mut block.terminator {
            changed |= convert_operation(context, terminator, target, patterns)?;
        }
    }
    Ok(changed)
}

fn convert_operation(
    context: &mut Context,
    op: &mut Operation,
    target: &ConversionTarget,
    patterns: &[Box<dyn RewritePattern>],
) -> Result<bool, ConversionError> {
    let mut changed = false;
    for region in &mut op.regions {
        changed |= convert_region(context, region, target, patterns)?;
    }

    let name_legal = target.is_legal_op(op.name);
    let illegal_type = if target.checks_types() {
        op.results.iter().find_map(|&value| {
            let ty = context.value_type(value)?;
            (!target.is_legal_type(ty)).then_some(ty)
        })
    } else {
        None
    };
    if name_legal && illegal_type.is_none() {
        return Ok(changed);
    }

    for pattern in patterns {
        if let Some(replacement) = pattern.match_and_rewrite(op, context) {
            if replacement.results.len() != op.results.len() {
                return Err(ConversionError::ResultCountMismatch {
                    op: operation_name(context, op.name),
                    expected: op.results.len(),
                    actual: replacement.results.len(),
                    location: op.location,
                });
            }
            *op = replacement;
            return Ok(true);
        }
    }

    Err(match illegal_type {
        Some(ty) => ConversionError::IllegalType {
            op: operation_name(context, op.name),
            ty,
            location: op.location,
        },
        None => ConversionError::IllegalOp {
            op: operation_name(context, op.name),
            location: op.location,
        },
    })
}

fn operation_name(context: &Context, name: OpName) -> String {
    let dialect = context.resolve(name.dialect).unwrap_or("<?>");
    let op = context.resolve(name.op).unwrap_or("<?>");
    format!("{dialect}.{op}")
}
