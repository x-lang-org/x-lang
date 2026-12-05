/* Binary-trees benchmark — C reference implementation.
 *
 * Same algorithm and observable output as binary-trees.toml. The tree shape is
 * built and checked recursively; allocation cost per node is the point of the
 * benchmark. Nothing is freed (the process exits), matching the X version.
 */
#include <stdio.h>
#include <stdlib.h>

#ifndef MAX_DEPTH
#define MAX_DEPTH 10
#endif

typedef struct TreeNode {
    struct TreeNode *left;
    struct TreeNode *right;
} TreeNode;

static TreeNode *bottom_up_tree(int depth) {
    TreeNode *n = (TreeNode *)malloc(sizeof(TreeNode));
    if (depth > 0) {
        n->left = bottom_up_tree(depth - 1);
        n->right = bottom_up_tree(depth - 1);
    } else {
        n->left = NULL;
        n->right = NULL;
    }
    return n;
}

static long long item_check(const TreeNode *n) {
    if (n->left == NULL)
        return 1;
    return 1 + item_check(n->left) + item_check(n->right);
}

static long long power_of_two(int p) {
    long long res = 1;
    for (int i = 0; i < p; i++)
        res *= 2;
    return res;
}

int main(void) {
    const int min_depth = 4;
    const int max_depth = MAX_DEPTH;
    const int stretch_depth = max_depth + 1;

    TreeNode *stretch = bottom_up_tree(stretch_depth);
    printf("stretch tree of depth %d check: %lld\n", stretch_depth,
           item_check(stretch));

    TreeNode *long_lived = bottom_up_tree(max_depth);

    for (int depth = min_depth; depth <= max_depth; depth += 2) {
        long long iterations = power_of_two(max_depth - depth + min_depth);
        long long check = 0;
        for (long long i = 0; i < iterations; i++) {
            TreeNode *t = bottom_up_tree(depth);
            check += item_check(t);
        }
        printf("%lld trees of depth %d check: %lld\n", iterations, depth, check);
    }

    printf("long lived tree of depth %d check: %lld\n", max_depth,
           item_check(long_lived));
    return 0;
}
