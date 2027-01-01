# Theory of the checker

This document defines the values that the checker calculates and proves what they show. All arithmetic in this
document is exact. [Rounding](rounding.md) describes the floating-point calculation.

`Merit.Checker` calculates the values. GNATprove proves that the calculated values are bounds of the exact values, and
that the exact values of an accepted solution meet the [tolerances](#acceptance). The proofs in this document are on
paper. No tool checked them.

## Problem

The problem has the variables `x`, the symmetric Hessian `H`, the gradient `g`, and one row `a_i` of `A` for each
limit:

    minimize    1/2 x' H x + g' x
    subject to  l_i <= a_i x <= b_i     for each i

`H` is positive definite. A limit can be infinite.

A solver returns a point `x` and one multiplier `λ_i` for each row. A positive multiplier belongs to the upper limit
`b_i`. A negative multiplier belongs to the lower limit `l_i`. The point `x` is the optimum if and only if multipliers
exist that meet these conditions:

1. **Stationarity:** `H x + g + A' λ = 0`.
2. **Feasibility:** `l_i <= a_i x <= b_i` for each `i`.
3. **Complementarity:** `a_i x = b_i` if `λ_i > 0`, and `a_i x = l_i` if `λ_i < 0`.

These conditions are sufficient because the problem is convex. They are necessary because the constraints are linear.

## Calculated values

**Residual.** `r = H x + g + A' λ`.

**Largest move of a limit.** The moved limits `l*` and `b*` are the given limits with these changes:

- If `λ_i > 0`, then `b*_i = a_i x`.
- If `λ_i < 0`, then `l*_i = a_i x`.
- If `a_i x > b_i`, then `b*_i = a_i x`.
- If `a_i x < l_i`, then `l*_i = a_i x`.

`m` is the largest absolute difference between a given limit and its moved limit. If a multiplier that is not zero
belongs to an infinite limit, no finite move exists. The checker rejects the solution.

**Eigenvalue bound.** `μ` is a number with `0 < μ <= λ_min(H)`, where `λ_min(H)` is the smallest eigenvalue of `H`.
[Calculation of the eigenvalue bound](#calculation-of-the-eigenvalue-bound) gives the method.

The point `x` and the multipliers `λ` meet conditions 2 and 3 for the moved limits. Condition 2 holds because each
limit that `x` violates moves to `a_i x`, and no limit moves past `a_i x`. Condition 3 holds because each limit with a
multiplier that is not zero moves to `a_i x`.

## Theorem 1

`x` is the exact optimum of the problem with the moved limits and the gradient `g - r`.

**Proof.** The definition of `r` gives `H x + (g - r) + A' λ = 0`, which is condition 1 for the gradient `g - r`.
Conditions 2 and 3 hold for the moved limits. ∎

The proof uses no property of the solver. `λ` can be any vector.

Thus `x` solves a problem that differs from the given problem by at most `m` in each limit and by `r` in the gradient.

## Theorem 2

Let `y` be the optimum of the problem with the moved limits and the original gradient `g`. Then `|x - y| <= |r| / μ`,
where `|·|` is the Euclidean norm.

**Proof.** The optimum `y` exists and is unique, because `x` meets the moved limits and `H` is positive definite. Let
`λ^y` be multipliers of `y`, and let `d = x - y`. Subtract condition 1 for `y` from the definition of `r`:

    r = H d + A' (λ - λ^y)

Multiply by `d'`:

    d' r = d' H d + Σ (λ_i - λ^y_i) a_i d

Each term of the sum is zero or more:

- If `λ_i > 0`, then `a_i x = b*_i >= a_i y`, so `λ_i a_i d >= 0`.
- If `λ_i < 0`, then `a_i x = l*_i <= a_i y`, so `λ_i a_i d >= 0`.
- If `λ^y_i > 0`, then `a_i y = b*_i >= a_i x`, so `-λ^y_i a_i d >= 0`.
- If `λ^y_i < 0`, then `a_i y = l*_i <= a_i x`, so `-λ^y_i a_i d >= 0`.

Therefore:

    μ |d|² <= d' H d <= d' r <= |d| |r|

If `d` is not zero, divide by `μ |d|`. If `d` is zero, the inequality holds. ∎

## Calculation of the eigenvalue bound

The variables are the inputs `u` and the slacks `s`, as in [Problem](problem.md). No term of the objective contains
an input and a slack. Therefore, the smallest eigenvalue of `H` is the smaller one of these values:

- the slack weight `w`
- the smallest eigenvalue of the Hessian `H_u` of the `n` inputs

The caller gives a number `c` that it expects to be below the smallest eigenvalue of `H_u`. The checker does not trust
this number. It calculates a lower triangular matrix `L` with `L L' ≈ H_u - c I`, which is a Cholesky factorization.
Then it calculates a bound `d` of all entries of the deviation:

    E = H_u - c I - L L'        |E_ij| <= d for each i and j

## Theorem 3

`λ_min(H_u) >= c - n d`.

**Proof.** `H_u = c I + L L' + E`. The matrix `L L'` has no negative eigenvalue. By the theorem of Gershgorin, no
eigenvalue of the symmetric matrix `E` has an absolute value above its largest absolute row sum, which is at most
`n d`. Therefore `v' H_u v >= (c - n d) |v|²` for each vector `v`. ∎

The proof uses no property of `L`. Thus an error in `L` cannot cause a wrong bound. It only makes `d` larger. If `c` is
above the smallest eigenvalue, the bound is still correct, but it is usually far below this eigenvalue, and can be
negative.

## Acceptance

The caller gives the tolerance `t_m` for `m` and the tolerance `t_d` for `|r| / μ`. If `Merit.Checker.Verify` accepts a
solution, these conditions hold for the exact values:

1. `m <= t_m`, and no multiplier that is not zero belongs to an infinite limit.
2. `|r|² <= (t_d μ)²`, with `t_d >= 0`.
3. `0 < μ <= w`, and `n |E_ij| <= c - μ` for each entry of `E`.

GNATprove proves this statement. The function `Merit.Exact.Meets_Tolerances` contains it. The calculated value
`Finding.Curvature` is `μ`.

**Consequence.** If the checker accepts `x`, a problem exists that has the given objective and limits that differ from
the given limits by at most `t_m`. The distance from `x` to the optimum of this problem is at most `t_d`.

**Proof.** The problem is the one with the moved limits. Condition 1 bounds the moves. By theorem 3 and condition 3, `μ`
is a lower bound of the smallest eigenvalue of `H`. By theorem 2 and condition 2, the distance is at most
`|r| / μ <= t_d`. ∎

The statement has one direction only. The checker can reject a solution with exact values that are slightly below the
tolerances, because the calculated values contain margins for rounding.

A solver that stops at its iteration limit can return a point and multipliers that do not belong together. Then `m`,
`r` or both are large, or a multiplier belongs to an infinite limit.

## What the theorems do not show

The theorems do not bound the distance from `x` to the optimum of the problem with the original limits. That distance
depends on the sensitivity of the problem: a small change of a limit can move the optimum far.

For control, the limits are physical quantities. If a change of `m` in a limit has no physical effect, the solution is
usable.

## Why the checker does not use the duality gap

For a feasible point and dual feasible multipliers, the duality gap `δ` also bounds the distance to the optimum:

    |x - y| <= sqrt(2 δ / μ)

The square root makes this bound sensitive to rounding. For example, with `μ = 0.1`, a rounding
error of `1e-10` in `δ` gives a distance of approximately `4.5e-5`. The bound in theorem 2 is linear in the error.
