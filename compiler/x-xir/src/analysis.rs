//! Reusable control-flow analyses.
//!
//! These functions are deliberately batch-style: they take a region and return
//! plain data. A pass may call them directly or cache the results itself; the
//! pass manager does not yet keep an analysis cache.

use crate::id::BlockId;
use crate::ir::Region;

/// Whether a region's control-flow graph is reducible, plus its back edges.
///
/// A flow graph is reducible when every cycle is entered through a single
/// header that dominates its nodes. Equivalently: after removing every edge
/// whose target dominates its source (the back edges), no cycle remains. Only
/// reachable blocks participate.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Reducibility {
    /// True when the graph is reducible.
    pub reducible: bool,
    /// Edges whose target dominates their source, in block order.
    pub back_edges: Vec<(BlockId, BlockId)>,
}

/// Classifies a region as reducible or irreducible.
///
/// Irreducible regions cannot be rendered as ordinary `if`/`loop` trees and
/// must use structured-control-flow's dispatch state machine.
#[must_use]
pub fn analyze_reducibility(region: &Region) -> Reducibility {
    let block_count = region.blocks.len();
    if block_count == 0 {
        return Reducibility {
            reducible: true,
            back_edges: Vec::new(),
        };
    }

    let mut successors: Vec<Vec<usize>> = vec![Vec::new(); block_count];
    let mut predecessors: Vec<Vec<usize>> = vec![Vec::new(); block_count];
    for (block, body) in region.blocks.iter().enumerate() {
        if let Some(terminator) = &body.terminator {
            for successor in &terminator.successors {
                let target = successor.block.index();
                if target < block_count {
                    successors[block].push(target);
                    predecessors[target].push(block);
                }
            }
        }
    }

    let reachable = reachable_blocks(region);
    let dominators = compute_dominators(block_count, &predecessors, &reachable);

    let mut back_edges = Vec::new();
    for (source, targets) in successors.iter().enumerate() {
        if !reachable[source] {
            continue;
        }
        for &target in targets {
            if reachable[target] && dominators[source][target] {
                back_edges.push((
                    BlockId::new(u32::try_from(source).unwrap_or(u32::MAX)),
                    BlockId::new(u32::try_from(target).unwrap_or(u32::MAX)),
                ));
            }
        }
    }

    // Kahn's algorithm on the graph without back edges: a cycle means the
    // region is irreducible.
    let mut indegree = vec![0usize; block_count];
    let mut retained: Vec<Vec<usize>> = vec![Vec::new(); block_count];
    for (source, targets) in successors.iter().enumerate() {
        if !reachable[source] {
            continue;
        }
        for &target in targets {
            if reachable[target] && !dominators[source][target] {
                retained[source].push(target);
                indegree[target] += 1;
            }
        }
    }

    let reachable_count = reachable.iter().filter(|block| **block).count();
    let mut ready: Vec<usize> = (0..block_count)
        .filter(|block| reachable[*block] && indegree[*block] == 0)
        .collect();
    let mut processed = 0usize;
    while let Some(block) = ready.pop() {
        processed += 1;
        for &target in &retained[block] {
            indegree[target] -= 1;
            if indegree[target] == 0 {
                ready.push(target);
            }
        }
    }

    Reducibility {
        reducible: processed == reachable_count,
        back_edges,
    }
}

/// Blocks reachable from entry block 0 through terminator successors.
#[must_use]
pub fn reachable_blocks(region: &Region) -> Vec<bool> {
    let block_count = region.blocks.len();
    let mut reachable = vec![false; block_count];
    if block_count == 0 {
        return reachable;
    }
    let mut stack = vec![0usize];
    reachable[0] = true;
    while let Some(block) = stack.pop() {
        if let Some(terminator) = &region.blocks[block].terminator {
            for successor in &terminator.successors {
                let target = successor.block.index();
                if target < block_count && !reachable[target] {
                    reachable[target] = true;
                    stack.push(target);
                }
            }
        }
    }
    reachable
}

/// Iterative dominator sets. Entry block 0 dominates itself; unreachable
/// blocks dominate only themselves.
///
/// `predecessors[block]` lists every block with an edge to `block`. Entries for
/// out-of-range targets must be filtered by the caller.
#[must_use]
pub fn compute_dominators(
    block_count: usize,
    predecessors: &[Vec<usize>],
    reachable: &[bool],
) -> Vec<Vec<bool>> {
    let mut dominators = vec![vec![false; block_count]; block_count];
    for block in 0..block_count {
        if block == 0 || !reachable[block] {
            dominators[block][block] = true;
            continue;
        }
        for dominator in 0..block_count {
            dominators[block][dominator] = true;
        }
    }

    let mut changed = true;
    while changed {
        changed = false;
        for block in 1..block_count {
            if !reachable[block] {
                continue;
            }
            let live_predecessors: Vec<usize> = predecessors
                .get(block)
                .map(|entries| {
                    entries
                        .iter()
                        .copied()
                        .filter(|predecessor| reachable[*predecessor])
                        .collect()
                })
                .unwrap_or_default();
            let mut next = vec![false; block_count];
            if let Some(&first) = live_predecessors.first() {
                next.clone_from(&dominators[first]);
                for predecessor in &live_predecessors[1..] {
                    for dominator in 0..block_count {
                        next[dominator] &= dominators[*predecessor][dominator];
                    }
                }
            }
            next[block] = true;
            if next != dominators[block] {
                dominators[block] = next;
                changed = true;
            }
        }
    }
    dominators
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::dialect::DIALECT_CORE;
    use crate::{Block, BlockId, Context, LocationId, Operation, Successor, ValueId};

    fn br(context: &mut Context, target: u32) -> Operation {
        let mut op = Operation::new(context.op_name(DIALECT_CORE, "br"), LocationId::default());
        op.successors.push(Successor::new(BlockId::new(target)));
        op
    }

    fn cond_br(context: &mut Context, then_target: u32, else_target: u32) -> Operation {
        let mut op = Operation::new(
            context.op_name(DIALECT_CORE, "cond_br"),
            LocationId::default(),
        );
        op.successors
            .push(Successor::new(BlockId::new(then_target)));
        op.successors
            .push(Successor::new(BlockId::new(else_target)));
        op
    }

    #[test]
    fn a_natural_loop_is_reducible() {
        let mut context = Context::new();
        let mut region = Region::new();
        let mut entry = Block::new(Vec::new());
        assert!(entry.terminate(br(&mut context, 1)));
        let mut header = Block::new(Vec::new());
        assert!(header.terminate(cond_br(&mut context, 2, 3)));
        let mut latch = Block::new(Vec::new());
        assert!(latch.terminate(br(&mut context, 1)));
        let mut exit = Block::new(Vec::new());
        assert!(exit.terminate(Operation::new(
            context.op_name(DIALECT_CORE, "ret"),
            LocationId::default()
        )));
        region.push(entry);
        region.push(header);
        region.push(latch);
        region.push(exit);

        let reducibility = analyze_reducibility(&region);
        assert!(reducibility.reducible);
        assert_eq!(
            reducibility.back_edges,
            vec![(BlockId::new(2), BlockId::new(1))]
        );
    }

    #[test]
    fn a_two_entry_cycle_is_irreducible() {
        let mut context = Context::new();
        let mut region = Region::new();
        let mut entry = Block::new(Vec::new());
        assert!(entry.terminate(cond_br(&mut context, 1, 2)));
        let mut left = Block::new(Vec::new());
        assert!(left.terminate(br(&mut context, 3)));
        let mut right = Block::new(Vec::new());
        assert!(right.terminate(br(&mut context, 3)));
        let mut merge = Block::new(Vec::new());
        assert!(merge.terminate(cond_br(&mut context, 1, 4)));
        let mut exit = Block::new(Vec::new());
        assert!(exit.terminate(Operation::new(
            context.op_name(DIALECT_CORE, "ret"),
            LocationId::default()
        )));
        region.push(entry);
        region.push(left);
        region.push(right);
        region.push(merge);
        region.push(exit);

        let reducibility = analyze_reducibility(&region);
        assert!(!reducibility.reducible);
        assert!(reducibility.back_edges.is_empty());
    }

    #[test]
    fn a_diamond_has_the_expected_dominators() {
        let mut context = Context::new();
        let mut region = Region::new();

        let mut entry = Block::new(Vec::new());
        let mut branch = br(&mut context, 1);
        branch.successors.push(Successor::new(BlockId::new(2)));
        assert!(entry.terminate(branch));
        let mut left = Block::new(Vec::new());
        assert!(left.terminate(br(&mut context, 3)));
        let mut right = Block::new(Vec::new());
        assert!(right.terminate(br(&mut context, 3)));
        let mut join = Block::new(Vec::new());
        let mut ret = Operation::new(context.op_name(DIALECT_CORE, "ret"), LocationId::default());
        ret.operands.push(ValueId::new(0));
        assert!(join.terminate(ret));

        region.push(entry);
        region.push(left);
        region.push(right);
        region.push(join);
        region.push(Block::new(Vec::new()));

        let reachable = reachable_blocks(&region);
        assert_eq!(reachable, vec![true, true, true, true, false]);

        let mut predecessors = vec![Vec::new(); 5];
        predecessors[1].push(0);
        predecessors[2].push(0);
        predecessors[3].extend([1, 2]);
        let dominators = compute_dominators(5, &predecessors, &reachable);
        assert!(dominators[3][0]);
        assert!(!dominators[3][1]);
        assert!(!dominators[3][2]);
        assert!(dominators[3][3]);
        assert!(dominators[4][4]);
        assert!(!dominators[4][0]);
    }
}
