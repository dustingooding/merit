# Rust interface

Rust programs use the checker with the crate [`merit`](https://github.com/dustingooding/merit/tree/main/rust). Its
functions are safe, and it has no dependencies. It needs Rust 1.85 or later and a target with 64-bit pointers.
[problem.md](problem.md) defines the problem and the solution. [theory.md](theory.md#acceptance) shows what acceptance
means.

The crate does not contain the solver.

## Add merit to a Cargo project

```toml
[dependencies]
merit = { git = "https://github.com/dustingooding/merit", rev = "<commit>" }
```

The crate builds the library with `gprbuild`. The build needs the Ada tools in [development.md](development.md#tools),
also GNATprove: its installation contains SPARKlib, which the contracts use. The build looks for the tools in
`~/.alire/bin` first, then on the `PATH`.

To use a library that exists, set the environment variable `MERIT_LIB_DIR` to the directory that contains `libmerit.a`.
Then the build does not need the Ada tools. The library and the crate must be from the same commit.

## Example

```rust
use merit::{Checker, Matrix, Problem, Row, Shape, Sizes, Solution, Tolerances};

// Once, before the control loop starts. This allocates all memory.
let mut checker = Checker::new(Sizes { inputs: 60, forms: 91, slacks: 90, rows: 1049 })?;

// In the control loop. This allocates nothing.
let problem = Problem {
    slack_weight: 1000.0,
    hessian: Matrix::by_columns(&hessian, Shape { rows: 60, columns: 60 }),
    gradient: &gradient,
    input_lower: &input_lower,
    input_upper: &input_upper,
    forms: Matrix::by_rows(&forms, Shape { rows: 91, columns: 60 }),
    rows: &rows, // a slice of Row
    curvature_claim: 0.05,
};
let solution = Solution { inputs: &inputs, slacks: &slacks, multipliers: &multipliers };
match checker.verify(&problem, &solution, &Tolerances { limit_move: 1e-5, distance: 1e-6 }) {
    Ok(finding) => { /* Use the solution. */ }
    Err(rejection) => { /* Do not use the solution. The rejection shows the reason. */ }
}
```

`curvature_claim` is the number `c` in [theory.md](theory.md#calculation-of-the-eigenvalue-bound).
If it is above the smallest eigenvalue, the checker can reject correct solutions. If the weights of the problem can
change, calculate the claim from the weights. Do not use a constant.

## Rows

`Row::new` makes a row with one expression and without limits. The other functions add the optional parts:

```rust
// -4 <= e[1] - s[0] <= 1.5
let row = Row::new(1, 1.0).with_slack(0, -1.0).with_lower(-4.0).with_upper(1.5);
```

The expressions are the inputs, then the forms. Thus the form `j` has the index `inputs + j`.

## Matrices

The type `Matrix` contains the order of the elements in memory. The checker accepts both orders.

| Function | Elements that are adjacent in memory |
|---|---|
| `Matrix::by_rows` | The elements of a row, as in `ndarray` by default |
| `Matrix::by_columns` | The elements of a column, as in `nalgebra` |

A program that does not state the order does not compile. `transposed()` exchanges the rows and the columns without a
copy. Use it if each column of a matrix contains one form, because each row of `forms` must be one form:

```rust
forms: Matrix::by_columns(&forms, Shape { rows: input_count, columns: form_count }).transposed(),
```

`Matrix` cannot find a wrong order that the caller states.

The crate gives a matrix with adjacent rows, and the rows of the problem, to the C interface without a copy. It copies a
matrix with adjacent columns.

## Results

`verify` returns `Ok` only if the checker accepts the solution. Thus the operator `?` also stops a solution that is out
of tolerance.

| `Rejection` | Meaning |
|---|---|
| `OutOfTolerance(finding)` | A measured value does not meet the tolerances, or a tolerance is not a valid number. |
| `InvalidData` | A number or an index of the problem or the solution is not valid. |
| `MissingLimit` | A multiplier belongs to a limit that does not exist. |
| `TooLarge` | An intermediate value is too large for the arithmetic. |
| `InvalidCurvatureClaim` | The curvature claim is not a valid number. |
| `WrongSize { field }` | This part of the problem or the solution does not have the size of the checker. |
| `UnknownStatus(status)` | The library and the crate have different versions. |

`Finding::distance()` gives the value that the tolerance `distance` limits. [problem.md](problem.md#solution) describes
small multipliers with the wrong sign, which cause `MissingLimit`.

## What the caller must do

The crate and the C interface are not in SPARK. The Rust compiler makes sure that the data exists during the call, and
that no other thread changes it. It also prevents the use of one checker by two threads at the same time.

The caller must make sure that:

- the stated order of each matrix is correct
- the processor rounds to nearest, and does not replace subnormal numbers with zero. A C library in the same program can
  change these modes.
