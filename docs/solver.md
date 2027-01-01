# Method of the solver

`Merit.Solver` solves the quadratic program (QP) that [Problem](problem.md) defines. This document describes the method.
No proof shows that the solver finds the optimum: `Merit.Checker` decides if a solution is accepted.

GNATprove proves these properties of `Solve`, for any bits in the problem, the limits of the solver and the start:

- It has no run-time errors.
- It stops after at most `Max_Iterations` iterations.
- Each number in the answer is valid.
- Each multiplier that is not zero belongs to a limit that exists. Thus the checker does not return `Missing_Limit`.

The method is the dual active-set method of Goldfarb and Idnani [1], in the least-distance form of Arnström, Bemporad
and Axehill [2]. The code is not a port of an existing solver.

## Use

1. Set the multipliers in `Answer` to zero for a cold start. For a warm start, keep the multipliers of the previous
   solution.
2. Call `Solve`.
3. Give `Answer` to `Merit.Checker.Verify`. Use the solution only if the checker accepts it.

The [C interface](c-interface.md#solve), the [C++ interface](cpp-interface.md) and the
[Rust interface](rust-interface.md) use the same steps.

| Status | Meaning | Content of `Answer` |
|---|---|---|
| `Solved` | The solver found no limit outside the working set with a violation above `Violation`. The limits in the working set can have rounding errors. | The solution |
| `Iteration_Limit` | The solver stopped after `Max_Iterations`. | The last complete point |
| `Infeasible` | The limits contradict each other. | The last complete point |
| `Not_Convex` | The Hessian is not positive definite, or the slack weight is not more than zero. | Zeros |
| `Invalid_Data` | A number or an index in the problem or in the limits of the solver is not valid, or `Violation` is negative. | Zeros |
| `Too_Large` | An intermediate value is above `2^100`. | The last complete point, or zeros |

`Solved` and `Infeasible` are results of floating-point arithmetic. They are not proven.

A complete point and its multipliers belong together: they meet the optimality condition, except for rounding errors.
Only the limits can be violated. Thus the largest move that the checker measures shows how much a point at the iteration
limit violates the limits. The first complete point is the optimum without limits, with zero multipliers.

The multipliers are the only state between two calls. The start changes the number of iterations. It does not change the
optimum, because a strictly convex problem has only one. If a number in `Answer` is not valid, the start is cold.

`Violation` is in the units of the limits. The recommended value is 1e-7, if the checker uses a tolerance of 1e-5 for
the largest move.

## Least-distance form

The Hessian has the factorization `H = R' R`. The new variables are

    w = R u + v              with  v = R'^-1 g
    w_k = sqrt(W) (s_k + 1)  for each slack, with the slack weight W

The objective is then `1/2 |w|²` plus a constant. The optimum without limits is `w = 0`.

`R` is a **lower** triangular matrix. Thus `R^-1` is also lower triangular, and an expression that uses only the first
`k` inputs uses only the first `k` elements of `w`. In control problems, a value at an early time does not depend on
later inputs. If the inputs are in the order of time, many products are short.

Each expression `e_j` is `t_j' (w - v)`. For an input, `t_j` is a row of `R^-1`. For a form `f_j`, it is
`t_j' = f_j' R^-1`. A row of the problem has the direction `c1 t[first] + c2 t[second]` and the slack part
`c3 / sqrt(W)`. The solver divides each direction by its length. Then the limit pair `i` is

    l_i <= m_i' w <= b_i     with  |m_i| = 1

A row with zero length does not depend on the variables. If its limits permit the value 0, the solver ignores it.
Otherwise the problem is infeasible. The solver uses zero for a length below `2^-50`, and for a length below 1e-12
relative to the parts of the row.

The problem is also infeasible if a lower limit is above its upper limit. Both tests permit a difference of `Violation`.
The solver does them before the first iteration.

## Working set

The working set contains the limits that the solver holds as equations. `M` has the directions `m_i` of these limits
as rows, and `d` has the limits. The optimum for these equations is

    w = -M' λ     with  M M' λ = -d

The solver keeps the factorization `M M' = L D L'`, where `L` has ones on its diagonal.

- **Append a limit:** one solution with `L` gives the new row of `L` and the new pivot in `D`. The pivot is the squared
  distance of the new direction from the space of the other directions.
- **Remove a limit:** the rows of `L` after it move up by one row. An update of rank one corrects them.
- **Dependent limit:** if the pivot is at most 1e-10, the new direction depends on the others. Only the last limit of
  the working set can be dependent. The solver does not use its pivot.

The limits `s_k >= 0` are orthogonal to each other. If they are the first limits of the working set, their part of `L`
is the identity matrix, and the solver does not calculate it.

## Start

1. Each multiplier that is not zero puts its limit into the working set, if the limit exists. The sign selects the
   lower or the upper limit. The multiplier is the first value of `λ` for this limit.
2. A limit `s_k >= 0` also starts in the working set if no starting row uses the slack `k`. Its multiplier is `-W`.
3. The solver ignores a starting limit that depends on the limits before it.

With zero multipliers, the working set contains all limits `s_k >= 0`. This is the cold start.

## Iterations

Each iteration adds a limit to the working set, removes one, or ends the calculation. A multiplier has the correct sign
if it is not negative at an upper limit and not positive at a lower limit.

If no limit is dependent:

1. Calculate the target `λ*` from `M M' λ* = -d`.
2. If a target has the wrong sign, move `λ` toward `λ*` until the first of these multipliers is zero. Remove its limit.
   This ends the iteration.
3. Otherwise, `λ*` and its point `w` are a complete point. Store them.
4. Find the limit with the largest violation relative to the length of its row. Consider only violations above
   `Violation`.
5. If there is none, the problem is solved. Otherwise, append the limit with the multiplier zero.

If the last limit is dependent, then `m = M' c` for the other limits:

1. Increase the size of the last multiplier, and change the others by `-c` times this increase. This does not change
   `w`.
2. Stop at the first multiplier that becomes zero, and remove its limit. Then append the last limit again, because
   its row of `L` is not accurate enough for the update of rank one.
3. If no multiplier becomes zero, the problem is infeasible.

## Arithmetic

- Each stored value is in the range `-2^100 .. 2^100`. The solver tests each result before it stores it. If a
  result is out of range, the status is `Too_Large`.
- GNATprove proves that no division has a divisor of zero, and that no result overflows.
- Each loop has a largest number of steps that is known before it starts.

## References

1. D. Goldfarb and A. Idnani. A numerically stable dual method for solving strictly convex quadratic programs.
   *Mathematical Programming* 27, 1983, pages 1 to 33.
2. D. Arnström, A. Bemporad and D. Axehill. A dual active-set solver for embedded quadratic programming using recursive
   LDL' updates. *IEEE Transactions on Automatic Control* 67(8), 2022, pages 4362 to 4369.
