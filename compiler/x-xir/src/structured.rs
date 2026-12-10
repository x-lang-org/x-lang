//! Structured control-flow reconstruction.
//!
//! Source backends (Zig, JavaScript, JVM, .NET, C, ...) cannot emit raw CFG
//! edges; they need `if`/`switch`/`loop` constructs. This module converts an
//! XIR region into a state machine that is structurally valid for every CFG,
//! including irreducible ones:
//!
//! ```text
//! var state = entry;
//! loop {
//!     switch (state) {
//!         case b: <block ops>; <edge assignments>; state = t; break;
//!         ...
//!         case r: return <value>;
//!     }
//! }
//! ```
//!
//! Block arguments become mutable slots. Every successor edge assigns the
//! target's slots from the values the edge passes, so the standard
//! phi-at-block-entry semantics are preserved. The entry block's slots are the
//! structured function's parameters.
//!
//! This dispatch form is the architecture's mandatory fallback for irreducible
//! CFGs. [`reloop_region`] additionally builds a direct `if`/`loop`/`switch`
//! tree for the reducible shapes SSA lowering normally produces (straight-line
//! chains, diamonds, `while(cond)` loops, switch-to-merge); anything else
//! returns `None` and the caller must use the dispatch form above. The tree
//! never silently mis-lowers: shapes it cannot prove are refused.
//!
//! Terminators are recognized by `x.core` operation name. An unknown terminator
//! is an error, never a silent mis-lowering.

use std::collections::HashSet;
use std::fmt;

use x_base::Symbol;

use crate::attr::AttrValue;
use crate::context::Context;
use crate::dialect::DIALECT_CORE;
use crate::id::{BlockId, ValueId};
use crate::ir::{Operation, Region, Successor};

/// How one structured state continues.
#[derive(Clone, Debug, PartialEq)]
pub enum Transition {
    /// Unconditional jump with edge assignments.
    Goto(Edge),
    /// Two-way branch with edge assignments on both sides.
    CondBranch {
        /// Branch condition.
        condition: ValueId,
        /// Taken edge.
        then_edge: Edge,
        /// Fallthrough edge.
        else_edge: Edge,
    },
    /// Multi-way integer switch.
    Switch {
        /// Scrutinee.
        value: ValueId,
        /// One edge per case label, in declaration order.
        cases: Vec<(i64, Edge)>,
        /// Default edge.
        default: Edge,
    },
    /// Return from the structured function.
    Return {
        /// Returned value.
        value: Option<ValueId>,
    },
    /// No successor; the program is unreachable here.
    Unreachable,
}

/// A control-flow edge and the block-argument assignments executed on it.
#[derive(Clone, Debug, PartialEq)]
pub struct Edge {
    /// Target state.
    pub target: BlockId,
    /// Assignments to the target block's slots, in argument order.
    pub assignments: Vec<Assignment>,
}

/// One `slot <- value` assignment performed on an edge.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Assignment {
    /// Slot for the target block argument.
    pub slot: ValueId,
    /// Value carried by the edge.
    pub value: ValueId,
}

/// One block of the dispatch loop.
#[derive(Clone, Debug, PartialEq)]
pub struct StructuredState {
    /// Original XIR block whose operations run in this state.
    pub block: BlockId,
    /// Slots holding this block's arguments, in argument order.
    ///
    /// Operations and transitions keep referring to the original block-argument
    /// values; a backend resolves such a value through this list when emitting
    /// the state body.
    pub args: Vec<ValueId>,
    /// Where the state continues after the block.
    pub transition: Transition,
}

/// Region lowered to a dispatch state machine.
#[derive(Clone, Debug, PartialEq)]
pub struct StructuredFlow {
    /// Entry block; the state variable starts here.
    pub entry: BlockId,
    /// Whether the source CFG was reducible.
    ///
    /// The current implementation always emits a dispatch machine, which is
    /// correct for both cases. Consumers may use this flag to decide whether a
    /// future direct `if`/`loop` lowering applies.
    pub reducible: bool,
    /// Slots for the entry block's arguments, initialized by the caller.
    pub params: Vec<ValueId>,
    /// One state per block, in block order.
    pub states: Vec<StructuredState>,
}

/// Why structured reconstruction failed.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum StructureError {
    /// A region must have at least one block.
    EmptyRegion,
    /// A block has no terminator.
    MissingTerminator { block: usize },
    /// A terminator names a block outside the region.
    UnknownBlock { block: usize, target: u32 },
    /// A successor passes the wrong number of values.
    ArityMismatch {
        block: usize,
        target: u32,
        expected: usize,
        actual: usize,
    },
    /// The terminator has the wrong number of successors.
    SuccessorCount {
        block: usize,
        op: String,
        expected: usize,
        actual: usize,
    },
    /// The terminator is not a recognized `x.core` control-flow operation.
    UnsupportedTerminator { block: usize, op: String },
    /// `cond_br` has no condition operand.
    MissingCondition { block: usize },
    /// `switch` has no scrutinee operand.
    MissingSwitchValue { block: usize },
    /// `switch` has no case-label attribute.
    MissingSwitchCases { block: usize },
    /// The number of switch labels does not match the successor list.
    SwitchCaseArity {
        block: usize,
        expected: usize,
        actual: usize,
    },
    /// A block argument has no type in the context.
    UnknownValueType { block: usize, value: ValueId },
}

impl fmt::Display for StructureError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::EmptyRegion => write!(f, "cannot structure an empty region"),
            Self::MissingTerminator { block } => {
                write!(f, "block {block} has no terminator")
            }
            Self::UnknownBlock { block, target } => {
                write!(f, "block {block} branches to unknown block {target}")
            }
            Self::ArityMismatch {
                block,
                target,
                expected,
                actual,
            } => write!(
                f,
                "edge {block} -> {target} passes {actual} value(s), expected {expected}"
            ),
            Self::SuccessorCount {
                block,
                op,
                expected,
                actual,
            } => write!(
                f,
                "block {block} `{op}` has {actual} successor(s), expected {expected}"
            ),
            Self::UnsupportedTerminator { block, op } => {
                write!(f, "block {block} has unsupported terminator `{op}`")
            }
            Self::MissingCondition { block } => {
                write!(f, "block {block} cond_br has no condition operand")
            }
            Self::MissingSwitchValue { block } => {
                write!(f, "block {block} switch has no value operand")
            }
            Self::MissingSwitchCases { block } => {
                write!(f, "block {block} switch has no `cases` attribute")
            }
            Self::SwitchCaseArity {
                block,
                expected,
                actual,
            } => write!(
                f,
                "block {block} switch has {actual} case label(s), expected {expected}"
            ),
            Self::UnknownValueType { block, value } => {
                write!(f, "block {block} argument {value} has no type")
            }
        }
    }
}

impl std::error::Error for StructureError {}

/// Reconstructs structured control flow for `region`.
///
/// New slot values are allocated in `context` and are not part of any
/// operation; they describe where the backend should keep block arguments.
///
/// # Errors
///
/// Returns [`StructureError`] for malformed regions and terminators outside the
/// supported `x.core` set.
pub fn structure_region(
    context: &mut Context,
    region: &Region,
) -> Result<StructuredFlow, StructureError> {
    if region.blocks.is_empty() {
        return Err(StructureError::EmptyRegion);
    }

    let cases_key = context.intern("cases");

    let mut slots: Vec<Vec<ValueId>> = Vec::with_capacity(region.blocks.len());
    for (block_index, block) in region.blocks.iter().enumerate() {
        let mut block_slots = Vec::with_capacity(block.args.len());
        for &arg in &block.args {
            let ty = context
                .value_type(arg)
                .ok_or(StructureError::UnknownValueType {
                    block: block_index,
                    value: arg,
                })?;
            block_slots.push(context.alloc_value(ty));
        }
        slots.push(block_slots);
    }

    let params = slots.first().cloned().unwrap_or_default();
    let reducible = crate::analysis::analyze_reducibility(region).reducible;
    let mut states = Vec::with_capacity(region.blocks.len());
    for (block_index, block) in region.blocks.iter().enumerate() {
        let terminator = block
            .terminator
            .as_ref()
            .ok_or(StructureError::MissingTerminator { block: block_index })?;
        let transition = lower_terminator(context, block_index, terminator, &slots, cases_key)?;
        states.push(StructuredState {
            block: BlockId::new(u32::try_from(block_index).unwrap_or(u32::MAX)),
            args: slots[block_index].clone(),
            transition,
        });
    }

    Ok(StructuredFlow {
        entry: BlockId::new(0),
        reducible,
        params,
        states,
    })
}

fn lower_terminator(
    context: &Context,
    block_index: usize,
    terminator: &Operation,
    slots: &[Vec<ValueId>],
    cases_key: Symbol,
) -> Result<Transition, StructureError> {
    let dialect = context.resolve(terminator.name.dialect).unwrap_or("");
    let op = context.resolve(terminator.name.op).unwrap_or("");
    if dialect != DIALECT_CORE {
        return Err(StructureError::UnsupportedTerminator {
            block: block_index,
            op: format!("{dialect}.{op}"),
        });
    }

    match op {
        "br" => {
            require_successors(block_index, op, terminator, 1)?;
            let edge = edge(block_index, &terminator.successors[0], slots)?;
            Ok(Transition::Goto(edge))
        }
        "cond_br" => {
            require_successors(block_index, op, terminator, 2)?;
            let condition = *terminator
                .operands
                .first()
                .ok_or(StructureError::MissingCondition { block: block_index })?;
            let then_edge = edge(block_index, &terminator.successors[0], slots)?;
            let else_edge = edge(block_index, &terminator.successors[1], slots)?;
            Ok(Transition::CondBranch {
                condition,
                then_edge,
                else_edge,
            })
        }
        "switch" => {
            let value = *terminator
                .operands
                .first()
                .ok_or(StructureError::MissingSwitchValue { block: block_index })?;
            let labels = match terminator.attrs.get(cases_key) {
                Some(AttrValue::IntegerArray(labels)) => labels.clone(),
                _ => return Err(StructureError::MissingSwitchCases { block: block_index }),
            };
            let expected = terminator.successors.len().saturating_sub(1);
            if labels.len() != expected {
                return Err(StructureError::SwitchCaseArity {
                    block: block_index,
                    expected,
                    actual: labels.len(),
                });
            }
            let mut cases = Vec::with_capacity(labels.len());
            for (index, label) in labels.into_iter().enumerate() {
                cases.push((
                    label,
                    edge(block_index, &terminator.successors[index], slots)?,
                ));
            }
            let default = edge(
                block_index,
                &terminator.successors[terminator.successors.len() - 1],
                slots,
            )?;
            Ok(Transition::Switch {
                value,
                cases,
                default,
            })
        }
        "ret" => Ok(Transition::Return {
            value: terminator.operands.first().copied(),
        }),
        "unreachable" => Ok(Transition::Unreachable),
        _ => Err(StructureError::UnsupportedTerminator {
            block: block_index,
            op: format!("{dialect}.{op}"),
        }),
    }
}

fn require_successors(
    block: usize,
    op: &str,
    terminator: &Operation,
    expected: usize,
) -> Result<(), StructureError> {
    if terminator.successors.len() == expected {
        Ok(())
    } else {
        Err(StructureError::SuccessorCount {
            block,
            op: op.to_string(),
            expected,
            actual: terminator.successors.len(),
        })
    }
}

fn edge(
    block: usize,
    successor: &Successor,
    slots: &[Vec<ValueId>],
) -> Result<Edge, StructureError> {
    let target_slots = slots
        .get(successor.block.index())
        .ok_or(StructureError::UnknownBlock {
            block,
            target: successor.block.raw(),
        })?;
    if target_slots.len() != successor.args.len() {
        return Err(StructureError::ArityMismatch {
            block,
            target: successor.block.raw(),
            expected: target_slots.len(),
            actual: successor.args.len(),
        });
    }
    Ok(Edge {
        target: successor.block,
        assignments: target_slots
            .iter()
            .copied()
            .zip(successor.args.iter().copied())
            .map(|(slot, value)| Assignment { slot, value })
            .collect(),
    })
}

/// One node of a direct structured tree produced by [`reloop_region`].
///
/// A `Vec<Reloop>` sequence executes top to bottom. `Step.edge` assignments
/// run after the block's operations and before control moves on; a `Step`
/// whose target is the enclosing loop header is the loop `continue`, and one
/// inside a branch whose target leaves the branch is its fallthrough.
#[derive(Clone, Debug, PartialEq)]
pub enum Reloop {
    /// Run the block, apply the edge assignments, continue with the next node.
    Step {
        /// Block whose operations run.
        block: BlockId,
        /// Outgoing edge (assignments execute after the block).
        edge: Edge,
    },
    /// Run the block, then execute exactly one branch.
    If {
        /// Block whose operations run before the branch.
        block: BlockId,
        /// Branch condition.
        condition: ValueId,
        /// Edge taken when the condition holds.
        then_edge: Edge,
        /// Then-branch sequence (ends at the merge or terminates).
        then_branch: Vec<Reloop>,
        /// Edge taken when the condition does not hold.
        else_edge: Edge,
        /// Else-branch sequence (ends at the merge or terminates).
        else_branch: Vec<Reloop>,
    },
    /// `while` loop: the header block runs, and while `condition` holds the
    /// body runs; an edge back to the header inside the body repeats it.
    Loop {
        /// Header block (contains the condition evaluation).
        header: BlockId,
        /// Loop condition from the header's `cond_br`.
        condition: ValueId,
        /// Edge from the header into the body (empty body = self-loop).
        body_edge: Edge,
        /// Body sequence; back-edges to the header appear as `Step`s to it.
        body: Vec<Reloop>,
        /// Edge leaving the loop to the continuation after the loop.
        exit_edge: Edge,
    },
    /// Multi-way branch whose cases reconverge at one merge block.
    Switch {
        /// Block whose operations run before the switch.
        block: BlockId,
        /// Scrutinee.
        value: ValueId,
        /// One branch per case label, in declaration order.
        cases: Vec<(i64, Edge, Vec<Reloop>)>,
        /// Default branch.
        default: (Edge, Vec<Reloop>),
    },
    /// Return from the function.
    Return {
        /// Block containing the `ret`.
        block: BlockId,
        /// Returned value.
        value: Option<ValueId>,
    },
    /// Unreachable end of block.
    Unreachable {
        /// Block containing the `unreachable` terminator.
        block: BlockId,
    },
}

/// Builds the direct `if`/`loop`/`switch` tree for a structured flow.
///
/// Returns `None` for shapes outside the fast path (irreducible CFGs, loops
/// whose header is not a `cond_br`, branches that cannot be proven to
/// reconverge, blocks visited twice, or reachable blocks the tree did not
/// cover). Callers must fall back to the dispatch states in that case; the
/// tree is never an approximation.
#[must_use]
pub fn reloop_region(flow: &StructuredFlow) -> Option<Vec<Reloop>> {
    if flow.states.is_empty() || !flow.reducible {
        return None;
    }
    let graph = FlowGraph::new(flow);
    let mut builder = Relooper {
        flow,
        graph: &graph,
        visited: HashSet::new(),
    };
    let (tree, _) = builder.build(flow.entry.index(), &HashSet::new())?;
    // Every block reachable from the entry must be covered exactly once.
    if graph.reachable.iter().enumerate().any(|(index, &seen)| {
        seen && !builder.visited.contains(&(index as u32)) && index != graph.exit
    }) {
        return None;
    }
    Some(tree)
}

struct FlowGraph {
    successors: Vec<Vec<usize>>,
    reachable: Vec<bool>,
    dominators: Vec<HashSet<usize>>,
    postdominators: Vec<HashSet<usize>>,
    exit: usize,
}

impl FlowGraph {
    fn new(flow: &StructuredFlow) -> Self {
        let count = flow.states.len();
        let exit = count; // virtual exit node
        let mut successors = vec![Vec::new(); count + 1];
        for (index, state) in flow.states.iter().enumerate() {
            match &state.transition {
                Transition::Goto(edge) => successors[index].push(edge.target.index()),
                Transition::CondBranch {
                    then_edge,
                    else_edge,
                    ..
                } => {
                    successors[index].push(then_edge.target.index());
                    successors[index].push(else_edge.target.index());
                }
                Transition::Switch { cases, default, .. } => {
                    for (_, edge) in cases {
                        successors[index].push(edge.target.index());
                    }
                    successors[index].push(default.target.index());
                }
                Transition::Return { .. } | Transition::Unreachable => {
                    successors[index].push(exit);
                }
            }
        }
        let mut predecessors = vec![Vec::new(); count + 1];
        for (index, targets) in successors.iter().enumerate() {
            for &target in targets {
                if target < count {
                    predecessors[target].push(index);
                }
            }
        }
        for block in 0..count {
            if successors[block].contains(&exit) {
                predecessors[exit].push(block);
            }
        }

        let mut reachable = vec![false; count + 1];
        let mut stack = vec![0];
        reachable[0] = true;
        while let Some(node) = stack.pop() {
            for &next in &successors[node] {
                if !reachable[next] {
                    reachable[next] = true;
                    stack.push(next);
                }
            }
        }

        let dominators = compute_sets(count + 1, &predecessors, 0);
        let postdominators = compute_sets(count + 1, &successors, exit);
        Self {
            successors,
            reachable,
            dominators,
            postdominators,
            exit,
        }
    }

    /// Immediate post-dominator of `block` among real blocks, if one exists.
    fn immediate_postdominator(&self, block: usize) -> Option<usize> {
        let strict: Vec<usize> = self.postdominators[block]
            .iter()
            .copied()
            .filter(|&candidate| candidate != block && candidate != self.exit)
            .collect();
        strict.iter().copied().find(|&candidate| {
            strict
                .iter()
                .all(|&other| other == candidate || self.postdominators[other].contains(&candidate))
        })
    }

    /// Whether `target` can reach `header` (the header absorbs the search).
    fn can_reach(&self, target: usize, header: usize) -> bool {
        if target == header {
            return true;
        }
        let mut seen = HashSet::new();
        let mut stack = vec![target];
        seen.insert(target);
        while let Some(node) = stack.pop() {
            for &next in &self.successors[node] {
                if next == header {
                    return true;
                }
                if next < self.successors.len() - 1 && seen.insert(next) {
                    stack.push(next);
                }
            }
        }
        false
    }
}

/// Iterative dominator/post-dominator sets over the flow graph.
///
/// With `forward = true` the start set is the entry and intersection runs over
/// predecessors; otherwise it is the virtual exit over successors.
fn compute_sets(count: usize, neighbors: &[Vec<usize>], start: usize) -> Vec<HashSet<usize>> {
    let all: HashSet<usize> = (0..count).collect();
    let mut sets: Vec<HashSet<usize>> = vec![all; count];
    sets[start] = HashSet::from([start]);
    loop {
        let mut changed = false;
        for node in 0..count {
            if node == start {
                continue;
            }
            let preds: Vec<usize> = neighbors[node].clone();
            if preds.is_empty() {
                continue;
            }
            let mut intersection: Option<HashSet<usize>> = None;
            for &pred in &preds {
                intersection = Some(match intersection {
                    None => sets[pred].clone(),
                    Some(current) => current.intersection(&sets[pred]).copied().collect(),
                });
            }
            let mut next = intersection.unwrap_or_default();
            next.insert(node);
            if next != sets[node] {
                sets[node] = next;
                changed = true;
            }
        }
        if !changed {
            return sets;
        }
    }
}

struct Relooper<'a> {
    flow: &'a StructuredFlow,
    graph: &'a FlowGraph,
    visited: HashSet<u32>,
}

impl Relooper<'_> {
    /// Builds the sequence starting at `block`, stopping at blocks in `stop`.
    ///
    /// Returns the nodes plus the fallthrough block the sequence ended at
    /// (`Some(stop_block)`, or `None` when it ended in return/unreachable).
    fn build(
        &mut self,
        block: usize,
        stop: &HashSet<usize>,
    ) -> Option<(Vec<Reloop>, Option<usize>)> {
        let mut seq = Vec::new();
        let mut current = block;
        loop {
            if stop.contains(&current) {
                return Some((seq, Some(current)));
            }
            if current >= self.flow.states.len() || !self.visited.insert(current as u32) {
                return None;
            }
            let state = &self.flow.states[current];
            let block_id = state.block;
            match &state.transition {
                Transition::Goto(edge) => {
                    let next = edge.target.index();
                    seq.push(Reloop::Step {
                        block: block_id,
                        edge: edge.clone(),
                    });
                    current = next;
                }
                Transition::CondBranch {
                    condition,
                    then_edge,
                    else_edge,
                } => {
                    if let Some(loop_node) =
                        self.try_loop(current, *condition, then_edge, else_edge, stop)?
                    {
                        let exit_target = loop_node_exit(&loop_node);
                        seq.push(loop_node);
                        current = exit_target;
                        continue;
                    }
                    let merge = self.graph.immediate_postdominator(current);
                    let mut branch_stop = stop.clone();
                    if let Some(merge) = merge {
                        branch_stop.insert(merge);
                    }
                    let (then_branch, then_fall) =
                        self.build(then_edge.target.index(), &branch_stop)?;
                    let (else_branch, else_fall) =
                        self.build(else_edge.target.index(), &branch_stop)?;
                    seq.push(Reloop::If {
                        block: block_id,
                        condition: *condition,
                        then_edge: then_edge.clone(),
                        then_branch,
                        else_edge: else_edge.clone(),
                        else_branch,
                    });
                    match (merge, then_fall, else_fall) {
                        (Some(merge), _, _) => current = merge,
                        (None, Some(a), Some(b)) if a == b => return Some((seq, Some(a))),
                        (None, None, None) | (None, Some(_), None) | (None, None, Some(_)) => {
                            return Some((seq, None));
                        }
                        _ => return None,
                    }
                }
                Transition::Switch {
                    value,
                    cases,
                    default,
                } => {
                    let merge = self.graph.immediate_postdominator(current)?;
                    let mut branch_stop = stop.clone();
                    branch_stop.insert(merge);
                    let mut case_trees = Vec::with_capacity(cases.len());
                    for (label, edge) in cases {
                        let (tree, fall) = self.build(edge.target.index(), &branch_stop)?;
                        if fall.is_some() && fall != Some(merge) {
                            return None;
                        }
                        case_trees.push((*label, edge.clone(), tree));
                    }
                    let (default_tree, fall) = self.build(default.target.index(), &branch_stop)?;
                    if fall.is_some() && fall != Some(merge) {
                        return None;
                    }
                    seq.push(Reloop::Switch {
                        block: block_id,
                        value: *value,
                        cases: case_trees,
                        default: (default.clone(), default_tree),
                    });
                    current = merge;
                }
                Transition::Return { value } => {
                    seq.push(Reloop::Return {
                        block: block_id,
                        value: *value,
                    });
                    return Some((seq, None));
                }
                Transition::Unreachable => {
                    seq.push(Reloop::Unreachable { block: block_id });
                    return Some((seq, None));
                }
            }
        }
    }

    /// Recognizes a `while(cond)` loop headed by `header`, if it is one.
    ///
    /// The header must be a `cond_br` whose one successor is the body (which
    /// can edge back to the header) and whose other successor leaves the loop.
    fn try_loop(
        &mut self,
        header: usize,
        condition: ValueId,
        then_edge: &Edge,
        else_edge: &Edge,
        stop: &HashSet<usize>,
    ) -> Option<Option<Reloop>> {
        let candidates = [(then_edge, else_edge, true), (else_edge, then_edge, false)];
        for (body_edge, exit_edge, _) in &candidates {
            let body_target = body_edge.target.index();
            let is_loop = body_target == header
                || (self.graph.dominators[body_target].contains(&header)
                    && self.graph.can_reach(body_target, header));
            if !is_loop {
                continue;
            }
            let mut body_stop = stop.clone();
            body_stop.insert(header);
            let (body, _) = self.build(body_target, &body_stop)?;
            return Some(Some(Reloop::Loop {
                header: self.flow.states[header].block,
                condition,
                body_edge: (*body_edge).clone(),
                body,
                exit_edge: (*exit_edge).clone(),
            }));
        }
        Some(None)
    }
}

fn loop_node_exit(node: &Reloop) -> usize {
    match node {
        Reloop::Loop { exit_edge, .. } => exit_edge.target.index(),
        _ => unreachable!("try_loop only produces Loop nodes"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::id::LocationId;
    use crate::ir::Block;
    use crate::types::Type;
    use crate::Context;

    fn int(context: &mut Context) -> crate::id::TypeId {
        context.types.intern(Type::Int(64))
    }

    fn bool_type(context: &mut Context) -> crate::id::TypeId {
        context.types.intern(Type::Bool)
    }

    fn op(context: &mut Context, name: &str) -> Operation {
        let name = context.op_name(DIALECT_CORE, name);
        Operation::new(name, LocationId::default())
    }

    fn block_with_terminator(args: Vec<ValueId>, terminator: Operation) -> Block {
        let mut block = Block::new(args);
        assert!(block.terminate(terminator));
        block
    }

    fn diamond_region(context: &mut Context) -> Region {
        let int_ty = int(context);
        let bool_ty = bool_type(context);
        let a = context.alloc_value(int_ty);
        let b = context.alloc_value(int_ty);
        let condition = context.alloc_value(bool_ty);
        let x = context.alloc_value(int_ty);
        let y = context.alloc_value(int_ty);
        let join_arg = context.alloc_value(int_ty);

        let mut entry = op(context, "cond_br");
        entry.operands.push(condition);
        entry
            .successors
            .push(Successor::with_args(BlockId::new(1), vec![a]));
        entry
            .successors
            .push(Successor::with_args(BlockId::new(2), vec![b]));

        let mut then_br = op(context, "br");
        then_br
            .successors
            .push(Successor::with_args(BlockId::new(3), vec![x]));

        let mut else_br = op(context, "br");
        else_br
            .successors
            .push(Successor::with_args(BlockId::new(3), vec![y]));

        let mut ret = op(context, "ret");
        ret.operands.push(join_arg);

        Region {
            blocks: vec![
                block_with_terminator(vec![a, b], entry),
                block_with_terminator(vec![x], then_br),
                block_with_terminator(vec![y], else_br),
                block_with_terminator(vec![join_arg], ret),
            ],
        }
    }

    #[test]
    fn a_diamond_becomes_a_conditional_dispatch() {
        let mut context = Context::new();
        let region = diamond_region(&mut context);
        let flow = structure_region(&mut context, &region).unwrap();

        assert_eq!(flow.entry, BlockId::new(0));
        assert_eq!(flow.states.len(), 4);
        assert!(flow.reducible);
        assert_eq!(
            flow.params,
            vec![ValueId::new(6), ValueId::new(7)],
            "entry slots are allocated after the six original values"
        );

        match &flow.states[0].transition {
            Transition::CondBranch {
                condition,
                then_edge,
                else_edge,
            } => {
                let expected_type = bool_type(&mut context);
                assert_eq!(*condition, ValueId::new(2));
                assert_eq!(context.value_type(*condition), Some(expected_type));
                assert_eq!(
                    then_edge,
                    &Edge {
                        target: BlockId::new(1),
                        assignments: vec![Assignment {
                            slot: ValueId::new(8),
                            value: ValueId::new(0),
                        }],
                    }
                );
                assert_eq!(
                    else_edge,
                    &Edge {
                        target: BlockId::new(2),
                        assignments: vec![Assignment {
                            slot: ValueId::new(9),
                            value: ValueId::new(1),
                        }],
                    }
                );
            }
            other => panic!("expected cond_br, got {other:?}"),
        }

        assert_eq!(flow.states[1].args, vec![ValueId::new(8)]);
        assert_eq!(
            flow.states[1].transition,
            Transition::Goto(Edge {
                target: BlockId::new(3),
                assignments: vec![Assignment {
                    slot: ValueId::new(10),
                    value: ValueId::new(3),
                }],
            })
        );
        assert_eq!(
            flow.states[2].transition,
            Transition::Goto(Edge {
                target: BlockId::new(3),
                assignments: vec![Assignment {
                    slot: ValueId::new(10),
                    value: ValueId::new(4),
                }],
            })
        );
        assert_eq!(flow.states[3].args, vec![ValueId::new(10)]);
        assert_eq!(
            flow.states[3].transition,
            Transition::Return {
                value: Some(ValueId::new(5)),
            },
            "block-argument references stay as written; the backend maps %5 to slot %10"
        );
    }

    #[test]
    fn a_self_edge_stays_a_goto_back_to_the_same_state() {
        let mut context = Context::new();
        let bool_ty = bool_type(&mut context);
        let condition = context.alloc_value(bool_ty);

        let mut entry_br = op(&mut context, "br");
        entry_br.successors.push(Successor::new(BlockId::new(1)));

        let mut loop_cond = op(&mut context, "cond_br");
        loop_cond.operands.push(condition);
        loop_cond.successors.push(Successor::new(BlockId::new(1)));
        loop_cond.successors.push(Successor::new(BlockId::new(2)));

        let ret = op(&mut context, "ret");

        let region = Region {
            blocks: vec![
                block_with_terminator(Vec::new(), entry_br),
                block_with_terminator(Vec::new(), loop_cond),
                block_with_terminator(Vec::new(), ret),
            ],
        };

        let flow = structure_region(&mut context, &region).unwrap();
        assert!(flow.reducible);
        match &flow.states[1].transition {
            Transition::CondBranch { then_edge, .. } => {
                assert_eq!(then_edge.target, BlockId::new(1));
            }
            other => panic!("expected cond_br, got {other:?}"),
        }
        assert!(flow.params.is_empty());
    }

    #[test]
    fn an_irreducible_region_still_becomes_a_dispatch_machine() {
        let mut context = Context::new();
        let bool_ty = bool_type(&mut context);
        let condition = context.alloc_value(bool_ty);

        let mut entry = op(&mut context, "cond_br");
        entry.operands.push(condition);
        entry.successors.push(Successor::new(BlockId::new(1)));
        entry.successors.push(Successor::new(BlockId::new(2)));

        let mut left = op(&mut context, "br");
        left.successors.push(Successor::new(BlockId::new(3)));

        let mut right = op(&mut context, "br");
        right.successors.push(Successor::new(BlockId::new(3)));

        let mut merge = op(&mut context, "cond_br");
        merge.operands.push(condition);
        merge.successors.push(Successor::new(BlockId::new(1)));
        merge.successors.push(Successor::new(BlockId::new(4)));

        let region = Region {
            blocks: vec![
                block_with_terminator(Vec::new(), entry),
                block_with_terminator(Vec::new(), left),
                block_with_terminator(Vec::new(), right),
                block_with_terminator(Vec::new(), merge),
                block_with_terminator(Vec::new(), op(&mut context, "ret")),
            ],
        };

        let flow =
            structure_region(&mut context, &region).expect("fallback handles irreducible CFGs");
        assert!(!flow.reducible, "two entries into the cycle");
        assert_eq!(flow.states.len(), 5);
        match &flow.states[3].transition {
            Transition::CondBranch {
                then_edge,
                else_edge,
                ..
            } => {
                assert_eq!(then_edge.target, BlockId::new(1));
                assert_eq!(else_edge.target, BlockId::new(4));
            }
            other => panic!("expected the merge branch, got {other:?}"),
        }
    }

    #[test]
    fn a_switch_keeps_labels_and_the_default_edge() {
        let mut context = Context::new();
        let int_ty = int(&mut context);
        let value = context.alloc_value(int_ty);
        let cases_key = context.intern("cases");

        let mut switch = op(&mut context, "switch");
        switch.operands.push(value);
        switch.successors.push(Successor::new(BlockId::new(1)));
        switch.successors.push(Successor::new(BlockId::new(2)));
        switch.successors.push(Successor::new(BlockId::new(3)));
        switch
            .attrs
            .set(cases_key, AttrValue::IntegerArray(vec![0, 1]));

        let ret = op(&mut context, "ret");
        let region = Region {
            blocks: vec![
                block_with_terminator(Vec::new(), switch),
                block_with_terminator(Vec::new(), op(&mut context, "unreachable")),
                block_with_terminator(Vec::new(), op(&mut context, "unreachable")),
                block_with_terminator(Vec::new(), ret),
            ],
        };

        let flow = structure_region(&mut context, &region).unwrap();
        match &flow.states[0].transition {
            Transition::Switch { cases, default, .. } => {
                assert_eq!(cases.len(), 2);
                assert_eq!(cases[0].0, 0);
                assert_eq!(cases[0].1.target, BlockId::new(1));
                assert_eq!(cases[1].0, 1);
                assert_eq!(cases[1].1.target, BlockId::new(2));
                assert_eq!(default.target, BlockId::new(3));
            }
            other => panic!("expected switch, got {other:?}"),
        }
    }

    #[test]
    fn an_unknown_terminator_is_an_error() {
        let mut context = Context::new();
        let mut drop = op(&mut context, "frobnicate");
        drop.name = context.op_name(crate::dialect::DIALECT_MIR, "drop");
        let region = Region {
            blocks: vec![block_with_terminator(Vec::new(), drop)],
        };
        assert_eq!(
            structure_region(&mut context, &region),
            Err(StructureError::UnsupportedTerminator {
                block: 0,
                op: "x.mir.drop".to_string(),
            })
        );
    }

    #[test]
    fn an_edge_with_the_wrong_argument_count_is_an_error() {
        let mut context = Context::new();
        let mut br = op(&mut context, "br");
        br.successors.push(Successor::new(BlockId::new(1)));
        let int_ty = int(&mut context);
        let arg = context.alloc_value(int_ty);
        let region = Region {
            blocks: vec![
                block_with_terminator(Vec::new(), br),
                block_with_terminator(vec![arg], op(&mut context, "unreachable")),
            ],
        };
        assert_eq!(
            structure_region(&mut context, &region),
            Err(StructureError::ArityMismatch {
                block: 0,
                target: 1,
                expected: 1,
                actual: 0,
            })
        );
    }

    #[test]
    fn a_diamond_reloops_to_an_if_tree() {
        let mut context = Context::new();
        let region = diamond_region(&mut context);
        let flow = structure_region(&mut context, &region).unwrap();
        let tree = reloop_region(&flow).expect("diamond fast path");

        assert_eq!(tree.len(), 2, "if node, then the merge return: {tree:?}");
        match &tree[0] {
            Reloop::If {
                block,
                then_branch,
                else_branch,
                ..
            } => {
                assert_eq!(*block, BlockId::new(0));
                assert!(
                    matches!(&then_branch[..], [Reloop::Step { block, .. }] if *block == BlockId::new(1))
                );
                assert!(
                    matches!(&else_branch[..], [Reloop::Step { block, .. }] if *block == BlockId::new(2))
                );
            }
            other => panic!("expected If, got {other:?}"),
        }
        assert!(matches!(
            &tree[1],
            Reloop::Return { block, .. } if *block == BlockId::new(3)
        ));
    }

    #[test]
    fn a_self_edge_reloops_to_a_while_loop() {
        let mut context = Context::new();
        let bool_ty = bool_type(&mut context);
        let condition = context.alloc_value(bool_ty);

        let mut entry_br = op(&mut context, "br");
        entry_br.successors.push(Successor::new(BlockId::new(1)));
        let mut loop_cond = op(&mut context, "cond_br");
        loop_cond.operands.push(condition);
        loop_cond.successors.push(Successor::new(BlockId::new(1)));
        loop_cond.successors.push(Successor::new(BlockId::new(2)));
        let region = Region {
            blocks: vec![
                block_with_terminator(Vec::new(), entry_br),
                block_with_terminator(Vec::new(), loop_cond),
                block_with_terminator(Vec::new(), op(&mut context, "ret")),
            ],
        };

        let flow = structure_region(&mut context, &region).unwrap();
        let tree = reloop_region(&flow).expect("self-loop fast path");
        assert!(matches!(&tree[0], Reloop::Step { block, .. } if *block == BlockId::new(0)));
        match &tree[1] {
            Reloop::Loop {
                header,
                body,
                exit_edge,
                ..
            } => {
                assert_eq!(*header, BlockId::new(1));
                assert!(body.is_empty(), "self-edge body is just the continue");
                assert_eq!(exit_edge.target, BlockId::new(2));
            }
            other => panic!("expected Loop, got {other:?}"),
        }
    }

    #[test]
    fn a_while_loop_with_a_body_reloops() {
        let mut context = Context::new();
        let bool_ty = bool_type(&mut context);
        let condition = context.alloc_value(bool_ty);

        let mut entry_br = op(&mut context, "br");
        entry_br.successors.push(Successor::new(BlockId::new(1)));
        let mut head = op(&mut context, "cond_br");
        head.operands.push(condition);
        head.successors.push(Successor::new(BlockId::new(2)));
        head.successors.push(Successor::new(BlockId::new(3)));
        let mut body_br = op(&mut context, "br");
        body_br.successors.push(Successor::new(BlockId::new(1)));
        let region = Region {
            blocks: vec![
                block_with_terminator(Vec::new(), entry_br),
                block_with_terminator(Vec::new(), head),
                block_with_terminator(Vec::new(), body_br),
                block_with_terminator(Vec::new(), op(&mut context, "ret")),
            ],
        };

        let flow = structure_region(&mut context, &region).unwrap();
        let tree = reloop_region(&flow).expect("while fast path");
        match &tree[1] {
            Reloop::Loop {
                header,
                body,
                exit_edge,
                ..
            } => {
                assert_eq!(*header, BlockId::new(1));
                assert!(
                    matches!(&body[..], [Reloop::Step { block, edge }] if *block == BlockId::new(2) && edge.target == BlockId::new(1)),
                    "body steps back to the header: {body:?}"
                );
                assert_eq!(exit_edge.target, BlockId::new(3));
            }
            other => panic!("expected Loop, got {other:?}"),
        }
        assert!(matches!(&tree[2], Reloop::Return { block, .. } if *block == BlockId::new(3)));
    }

    #[test]
    fn a_switch_to_a_merge_reloops() {
        let mut context = Context::new();
        let int_ty = int(&mut context);
        let value = context.alloc_value(int_ty);
        let cases_key = context.intern("cases");

        let mut switch = op(&mut context, "switch");
        switch.operands.push(value);
        switch.successors.push(Successor::new(BlockId::new(1)));
        switch.successors.push(Successor::new(BlockId::new(2)));
        switch.successors.push(Successor::new(BlockId::new(3)));
        switch
            .attrs
            .set(cases_key, AttrValue::IntegerArray(vec![0, 1]));
        let br = |target: u32, context: &mut Context| {
            let mut branch = op(context, "br");
            branch.successors.push(Successor::new(BlockId::new(target)));
            branch
        };
        let region = Region {
            blocks: vec![
                block_with_terminator(Vec::new(), switch),
                block_with_terminator(Vec::new(), br(4, &mut context)),
                block_with_terminator(Vec::new(), br(4, &mut context)),
                block_with_terminator(Vec::new(), br(4, &mut context)),
                block_with_terminator(Vec::new(), op(&mut context, "ret")),
            ],
        };

        let flow = structure_region(&mut context, &region).unwrap();
        let tree = reloop_region(&flow).expect("switch-to-merge fast path");
        match &tree[0] {
            Reloop::Switch { cases, default, .. } => {
                assert_eq!(cases.len(), 2);
                assert_eq!(cases[0].0, 0);
                assert_eq!(cases[0].1.target, BlockId::new(1));
                assert_eq!(default.0.target, BlockId::new(3));
                assert!(
                    matches!(&default.1[..], [Reloop::Step { block, .. }] if *block == BlockId::new(3))
                );
            }
            other => panic!("expected Switch, got {other:?}"),
        }
        assert!(matches!(&tree[1], Reloop::Return { block, .. } if *block == BlockId::new(4)));
    }

    #[test]
    fn an_irreducible_region_has_no_reloop_tree() {
        let mut context = Context::new();
        let bool_ty = bool_type(&mut context);
        let condition = context.alloc_value(bool_ty);

        let mut entry = op(&mut context, "cond_br");
        entry.operands.push(condition);
        entry.successors.push(Successor::new(BlockId::new(1)));
        entry.successors.push(Successor::new(BlockId::new(2)));
        let mut left = op(&mut context, "br");
        left.successors.push(Successor::new(BlockId::new(3)));
        let mut right = op(&mut context, "br");
        right.successors.push(Successor::new(BlockId::new(3)));
        let mut merge = op(&mut context, "cond_br");
        merge.operands.push(condition);
        merge.successors.push(Successor::new(BlockId::new(1)));
        merge.successors.push(Successor::new(BlockId::new(4)));
        let region = Region {
            blocks: vec![
                block_with_terminator(Vec::new(), entry),
                block_with_terminator(Vec::new(), left),
                block_with_terminator(Vec::new(), right),
                block_with_terminator(Vec::new(), merge),
                block_with_terminator(Vec::new(), op(&mut context, "ret")),
            ],
        };

        let flow = structure_region(&mut context, &region).unwrap();
        assert!(reloop_region(&flow).is_none(), "dispatch fallback only");
    }

    #[test]
    fn a_switch_without_labels_is_an_error() {
        let mut context = Context::new();
        let int_ty = int(&mut context);
        let value = context.alloc_value(int_ty);
        let mut switch = op(&mut context, "switch");
        switch.operands.push(value);
        switch.successors.push(Successor::new(BlockId::new(1)));
        let region = Region {
            blocks: vec![
                block_with_terminator(Vec::new(), switch),
                block_with_terminator(Vec::new(), op(&mut context, "unreachable")),
            ],
        };
        assert_eq!(
            structure_region(&mut context, &region),
            Err(StructureError::MissingSwitchCases { block: 0 })
        );
    }
}
