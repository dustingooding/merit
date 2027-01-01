# Problem and recorded problems

This document defines the problem and the solution for the solver and the checker. It also defines the layout of the
recorded problems for the tests. The package `Merit.Problems` contains the types.

## Problem

The variables are the inputs `u` and the slacks `s`:

    minimize    1/2 u' H u + g' u + w * sum(s_k + 1/2 s_k²)
    subject to  input_lower <= u <= input_upper
                s >= 0
                lower <= c1 * e[first] + c2 * e[second] + c3 * s[slack] <= upper     for each row

The expressions `e` are the inputs `u`, then the forms `f_j' u`. A row uses one or two expressions, and no slack or one
slack.

| Item | Rule |
|---|---|
| Count | The numbers of inputs, forms, slacks and rows are in the range `0 .. 65536`. |
| Index | Starts at 0. The value -1 means that the row does not use the second expression or the slack. |
| Expression index | A value `i` below the number of inputs is the input `u_i`. The value `inputs + j` is the form `j`. |
| Hessian `H` | Only the lower triangle counts. In Ada, the entries above the diagonal must also be valid numbers. The C interface does not read them. |
| Slack weight `w` | More than zero. |
| Limit | An upper limit of `1e30` or more, and a lower limit of `-1e30` or less, is no limit. |
| Number | In the range `-2^100 .. 2^100`. IEEE infinities and NaN are not valid. |

## Solution

A solution contains the inputs, the slacks and one multiplier for each limit pair. The order of the multipliers is:
inputs, slacks, rows. A multiplier is positive at an upper limit, negative at a lower limit, and zero for a limit pair
that is not active.

A solver can return a very small multiplier with the wrong sign, for example 1e-11. If the limit for this sign does not
exist, the checker rejects the solution with the status `Missing_Limit`. The caller can set such a multiplier to zero
before the check. This is safe for a multiplier of any size, because the theorems hold for all multipliers. If
the solution needs the multiplier, the residual becomes large, and the checker rejects the solution.

[Theory of the checker](theory.md) uses one vector `x` for all variables. Here, `x` is `u` followed by `s`.

## Recorded problems

The recorded problems are in one [HDF5](https://www.hdfgroup.org/solutions/hdf5/) file. Each group at the root
contains one problem and one solution. `n` is the number of inputs, `f` the number of forms, `p` the number of slacks,
and `m` the number of rows. The shapes are in the C order: the last index changes fastest.

| Dataset | Type | Shape | Content |
|---|---|---|---|
| `slack_weight` | `float64` | scalar | `w` |
| `hessian` | `float64` | `n, n` | `H`, with zeros above the diagonal |
| `gradient` | `float64` | `n` | `g` |
| `input_lower`, `input_upper` | `float64` | `n` | Limits of the inputs |
| `forms` | `float64` | `f, n` | One form in each row |
| `row_expressions` | `int32` | `m, 2` | `first`, `second` |
| `row_slack` | `int32` | `m` | `slack` |
| `row_coefficients` | `float64` | `m, 3` | `c1`, `c2`, `c3` |
| `row_lower`, `row_upper` | `float64` | `m` | Limits of the rows |
| `solution_inputs` | `float64` | `n` | `u` |
| `solution_slacks` | `float64` | `p` | `s` |
| `multipliers` | `float64` | `n + p + m` | In the order inputs, slacks, rows |
| `solver_status` | `int32` | scalar | 0: solved. 1: solved, but the solver ignored violations at the level of rounding. 2: stopped at the iteration limit. |

If a row does not use the second expression or the slack, its coefficient is 0. A limit that does not exist is `1e30` or
`-1e30`.
