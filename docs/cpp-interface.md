# C++ interface

C++20 programs use the solver and the checker with the header
[`merit/merit.hpp`](https://github.com/dustingooding/merit/blob/main/c_api/include/merit/merit.hpp). Its types use
`std::span` and not raw pointers. It needs only the C++ standard library and the C interface.

- [Add merit to a CMake project](c-interface.md#add-merit-to-a-cmake-project) is the same for C and C++.
- [Problem](problem.md) defines the problem and the solution.
- [Method of the solver](solver.md) describes the solver.
- [Theory of the checker](theory.md#acceptance) shows what acceptance means.

## Example

```cpp
#include "merit/merit.hpp"

// Once, before the control loop starts. The constructors allocate all memory.
const merit::Sizes sizes{ .inputs = 60, .forms = 91, .slacks = 90, .rows = 1049 };
merit::Solver solver{ sizes };
merit::Checker checker{ sizes };
std::vector<double> inputs(60);
std::vector<double> slacks(90);
std::vector<double> multipliers(60 + 90 + 1049); // zeros: the first start is cold

// In the control loop. This allocates nothing and does not throw.
const merit::Problem problem{
  .slack_weight = 1000.0,
  .hessian = merit::Matrix::by_columns(hessian, { .rows = 60, .columns = 60 }),
  .gradient = gradient,
  .input_lower = input_lower,
  .input_upper = input_upper,
  .forms = merit::Matrix::by_rows(forms, { .rows = 91, .columns = 60 }),
  .rows = rows, // a contiguous range of merit::Row, for example a std::vector
  .curvature_claim = 0.05,
};
const merit::Answer answer{ .inputs = inputs, .slacks = slacks, .multipliers = multipliers };
const merit::SolverResult solved = solver.solve(problem, answer, { .max_iterations = 500, .violation = 1e-7 });
const merit::Result result = checker.verify(problem, answer, { .move = 1e-5, .distance = 1e-6 });
if (not result.accepted()) {
  // Do not use the solution. solved.status, result.status and result.finding show the reason.
}
```

`solve` reads the start from `multipliers`, and writes all arrays of the answer. Thus each solve in this example starts
from the previous answer. To get a cold start, set the multipliers to zero.

The constructors throw `std::invalid_argument` if a size is negative or above 65,536.

The checker also accepts the solution of a different solver. `merit::Solution` contains views of constant data for this
purpose.

`curvature_claim` is the number `c` of the [eigenvalue bound](theory.md#calculation-of-the-eigenvalue-bound). Give a
number that you expect to be below the smallest eigenvalue of the Hessian, for example half of the smallest weight on
its diagonal. If the claim is too high, the checker can reject correct solutions. If the weights of the problem can
change, calculate the claim from the weights. Do not use a constant. The solver does not use the claim.

A different solver can return small multipliers with the wrong sign, which cause the status `missing_limit`.
[Solution](problem.md#solution) describes them.

## Matrices

The type `merit::Matrix` contains the order of the elements in memory. The solver and the checker accept both orders.

| Function | Elements that are adjacent in memory |
|---|---|
| `Matrix::by_rows` | The elements of a row, as in a C array |
| `Matrix::by_columns` | The elements of a column, as in Eigen by default |

A program that does not state the order does not compile. `transposed()` exchanges the rows and the columns without a
copy. Use it if each column of a matrix contains one form, because each row of `forms` must be one form:

```cpp
.forms = merit::Matrix::by_columns(forms, { .rows = input_count, .columns = form_count }).transposed()
```

`merit::Matrix` cannot find a wrong order that the caller states. For Eigen, get the order from the matrix type:

```cpp
template<typename Derived>
auto view(const Eigen::PlainObjectBase<Derived>& matrix) -> merit::Matrix
{
  const std::span elements{ matrix.data(), static_cast<std::size_t>(matrix.size()) };
  const merit::Shape shape{ static_cast<std::size_t>(matrix.rows()), static_cast<std::size_t>(matrix.cols()) };
  return Derived::IsRowMajor ? merit::Matrix::by_rows(elements, shape) : merit::Matrix::by_columns(elements, shape);
}
```

## Results

`merit::SolverStatus` and `merit::Status` have the values of the C interface for [`merit_solve`](c-interface.md#solve)
and [`merit_verify`](c-interface.md#verify). `SolverResult::solved()` is the opinion of the solver, not a proof.
Only `Result::accepted()` shows that a solution meets the tolerances.

`Result::finding` is empty if the measured values have no meaning. `Finding::distance()` gives the value that the
tolerance `distance` limits.

If the size of an array or a matrix is not the size of the solver or the checker, the status is `invalid_call`. The
functions do not read or write the data in this case.

## Cost

`Solver` and `Checker` give a matrix with adjacent rows to the C interface without a copy. They copy a matrix with
adjacent columns, and the rows of the problem, to the layout of the C interface. This table has the cost of one call
for a problem with 60 inputs, 91 forms, 90 slacks and 1,049 rows. The cost of the
[C interface](c-interface.md#memory) is not in the table.

| Hessian | Forms | Instructions of `Solver` or `Checker` |
|---|---|---|
| `by_rows` | `by_rows` | 18,000 |
| `by_columns` | `by_rows`, or `by_columns` with `transposed()` | 30,000 |
| `by_columns` | `by_columns` | 64,000 |

## What the caller must do

The headers and the C interface are not in SPARK. The caller must make sure that:

- the data exists until `solve` or `verify` returns, and no other thread changes it during the call
- each thread has its own solver and its own checker
- the arrays of the answer do not overlap the other data
- the stated order of each matrix is correct
- the processor rounds to nearest, and does not replace subnormal numbers with zero
