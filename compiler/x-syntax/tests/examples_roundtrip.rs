//! Byte-exact round-trip over every repository example.
//!
//! The lossless layer must never lose trivia or fail on real-world syntax.
//! Examples are the broadest corpus the repository has, so they double as a
//! regression suite until the spec corpus lands.

use std::path::{Path, PathBuf};

use x_syntax::{ItemKind, NodeKind, SyntaxTree, format_source};

fn collect_examples(dir: &Path, files: &mut Vec<PathBuf>) -> std::io::Result<()> {
    for entry in std::fs::read_dir(dir)? {
        let path = entry?.path();
        if path.is_dir() {
            collect_examples(&path, files)?;
        } else if path.extension().is_some_and(|extension| extension == "x") {
            files.push(path);
        }
    }
    Ok(())
}

#[test]
fn every_example_roundtrips_byte_for_byte() {
    let examples = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../examples");
    let mut files = Vec::new();
    collect_examples(&examples, &mut files).expect("walk examples");
    assert!(
        !files.is_empty(),
        "no examples found at {}",
        examples.display()
    );

    for path in files {
        let source = std::fs::read_to_string(&path).expect("read example");
        let tree = SyntaxTree::parse(source.as_str());
        assert_eq!(
            tree.to_source(),
            source,
            "lossless round-trip failed for {}",
            path.display()
        );

        let items = tree.items();
        assert!(!items.is_empty(), "no items for {}", path.display());
        assert_eq!(items[0].span().start, 0);
        assert_eq!(items[items.len() - 1].span().end, source.len());
        for item in items {
            assert_ne!(
                item.kind(),
                ItemKind::Unknown,
                "unclassified item in {} at {:?}",
                path.display(),
                item.span()
            );
        }
        for pair in items.windows(2) {
            assert_eq!(
                pair[0].span().end,
                pair[1].span().start,
                "items do not partition {}",
                path.display()
            );
        }
    }
}

#[test]
fn every_example_supports_incremental_append() {
    let examples = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../examples");
    let mut files = Vec::new();
    collect_examples(&examples, &mut files).expect("walk examples");

    for path in files {
        let source = std::fs::read_to_string(&path).expect("read example");
        let tree = SyntaxTree::parse(source.as_str());

        let mut edited = source.clone();
        edited.push_str("\n// incremental probe\n");
        let (updated, stats) = SyntaxTree::parse_incremental(&tree, edited.as_str());
        let full = SyntaxTree::parse(edited.as_str());

        assert_eq!(
            updated.to_source(),
            edited,
            "incremental round-trip failed for {}",
            path.display()
        );
        assert_eq!(
            updated.dump(),
            full.dump(),
            "incremental tree differs from full parse for {}",
            path.display()
        );
        assert_eq!(stats.total_bytes, edited.len());
        assert_eq!(stats.reparsed_items > 0, edited.len() > source.len());
    }
}

#[test]
fn formatter_is_idempotent_and_preserves_tokens() {
    let examples = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../examples");
    let mut files = Vec::new();
    collect_examples(&examples, &mut files).expect("walk examples");

    for path in files {
        let source = std::fs::read_to_string(&path).expect("read example");
        let formatted = format_source(source.as_str());
        let twice = format_source(formatted.as_str());
        assert_eq!(
            formatted,
            twice,
            "formatter is not idempotent for {}",
            path.display()
        );

        let before = SyntaxTree::parse(source.as_str());
        let after = SyntaxTree::parse(formatted.as_str());
        let before_tokens = before.tokens();
        let after_tokens = after.tokens();
        assert_eq!(
            before_tokens.len(),
            after_tokens.len(),
            "formatter changed the token count for {}",
            path.display()
        );
        for (before_token, after_token) in before_tokens.iter().zip(after_tokens.iter()) {
            assert_eq!(
                before_token.token,
                after_token.token,
                "formatter changed a token in {}",
                path.display()
            );
            assert_eq!(
                before_token.text,
                after_token.text,
                "formatter changed token text in {}",
                path.display()
            );
        }
        assert_eq!(
            after.to_source(),
            formatted,
            "formatted output is not lossless for {}",
            path.display()
        );
    }
}

#[test]
fn structure_nests_and_covers_every_example() {
    let examples = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../examples");
    let mut files = Vec::new();
    collect_examples(&examples, &mut files).expect("walk examples");

    for path in files {
        let source = std::fs::read_to_string(&path).expect("read example");
        let tree = SyntaxTree::parse(source.as_str());
        let structure = tree.structure();

        let tokens = tree.tokens();
        let mut covered = vec![false; tokens.len()];
        for root in structure.roots() {
            for slot in covered
                .iter_mut()
                .take(root.end_token())
                .skip(root.first_token())
            {
                *slot = true;
            }
            fn check(node: &x_syntax::StructuredNode) {
                for child in node.children() {
                    assert!(child.first_token() >= node.first_token());
                    assert!(child.end_token() <= node.end_token());
                    check(child);
                }
            }
            check(root);
        }
        for (index, token) in tokens.iter().enumerate() {
            if matches!(token.token, x_syntax::Token::Eof) {
                continue;
            }
            assert!(
                covered[index],
                "token {index} {:?} is not covered by structure for {}",
                token.text,
                path.display()
            );
        }

        for root in structure.roots() {
            if root.kind() == NodeKind::Function
                && source[root.span().start..root.span().end].contains('{')
            {
                let mut has_block = false;
                root.walk(&mut |node| has_block |= node.kind() == NodeKind::Block);
                assert!(
                    has_block,
                    "function without a block node in {}",
                    path.display()
                );
            }
        }
    }
}
