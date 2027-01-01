# C interface

C programs use the solver and the checker with the header
[`merit/merit.h`](https://github.com/dustingooding/merit/blob/main/c_api/include/merit/merit.h)
and the static library `libmerit.a`. For C++ programs, use the [C++ interface](cpp-interface.md): it finds more errors
of the caller.

- [Problem](problem.md) defines the problem and the solution.
- [Method of the solver](solver.md) describes the solver.
- [Theory of the checker](theory.md#acceptance) shows what acceptance means.

## Add merit to a CMake project

```cmake
include(FetchContent)
FetchContent_Declare(
  merit
  URL https://github.com/dustingooding/merit/archive/<commit>.tar.gz
  URL_HASH SHA256=<hash>)
FetchContent_MakeAvailable(merit)
target_link_libraries(controller PRIVATE merit::merit)
```

The build needs all [Ada tools](development.md#tools). GNATprove is one of them, because its installation contains
SPARKlib, which the contracts use. The build does not run the proof or the tests, and it does not need HDF5. The program
does not need an Ada run-time library.

## Functions

| Function | Result |
|---|---|
| `merit_solver_memory_size` | The number of bytes that `merit_solve` needs for a problem of a given size |
| `merit_solve` | Solves a problem |
| `merit_memory_size` | The number of bytes that `merit_verify` needs for a problem of a given size |
| `merit_verify` | Measures a solution and compares it with the tolerances |

The functions for the memory size return 0 if a count is not in the range `0 .. MERIT_LARGEST_COUNT` (65,536).

The checker accepts the solution of any solver. The result of `merit_solve` is not proven, so give each answer to
`merit_verify`.

## Solve

```c
/* Once, before the control loop starts */
size_t size =
  merit_solver_memory_size(problem.input_count, problem.form_count, problem.slack_count, problem.row_count);
void *memory = malloc(size);

/* The arrays inputs, slacks and multipliers belong to the caller. Zeros in multipliers give a cold start. */
merit_answer answer = { .inputs = inputs, .slacks = slacks, .multipliers = multipliers };
merit_solver_limits limits = { .max_iterations = 500, .violation = 1e-7 };
int32_t iterations;
merit_solver_status status = merit_solve(&problem, &answer, &limits, memory, size, &iterations);

merit_solution solution = { .inputs = inputs, .slacks = slacks, .multipliers = multipliers }; /* For merit_verify */
```

The array `multipliers` is input and output. The multipliers before the call are the start. For a warm start, keep the
multipliers of the previous solution. `merit_solve` does not read the arrays `inputs` and `slacks`. If a multiplier is
not a valid number, the start is cold.

| Result | Meaning | Arrays of the answer |
|---|---|---|
| `MERIT_SOLVER_SOLVED` | The solver found a solution. | The solution |
| `MERIT_SOLVER_ITERATION_LIMIT` | The solver stopped after `max_iterations`. | The last complete point |
| `MERIT_SOLVER_INFEASIBLE` | The limits contradict each other. | The last complete point |
| `MERIT_SOLVER_NOT_CONVEX` | The Hessian is not positive definite, or the slack weight is not more than zero. | Zeros |
| `MERIT_SOLVER_INVALID_DATA` | A number or an index of the problem is not valid, or a value in `limits` is negative or not valid. | Zeros |
| `MERIT_SOLVER_TOO_LARGE` | An intermediate value is too large for the arithmetic. | The last complete point, or zeros |
| `MERIT_SOLVER_INVALID_CALL` | A pointer, a count or the memory is not valid. | Not written |

[Method of the solver](solver.md#use) describes the results and the value `violation`. The value of
`MERIT_SOLVER_INVALID_CALL` is 0.

## Verify

```c
size_t size = merit_memory_size(problem.input_count, problem.form_count, problem.slack_count, problem.row_count);
void *memory = malloc(size); /* Once, before the control loop starts */

merit_tolerances tolerances = { .move = 1e-5, .distance = 1e-6 };
merit_finding finding;
merit_status status = merit_verify(&problem, &solution, 0.05, &tolerances, memory, size, &finding);
if (status != MERIT_ACCEPTED) {
  /* Do not use the solution. */
}
```

The third argument is the number `c` of the [eigenvalue bound](theory.md#calculation-of-the-eigenvalue-bound). Give a
number that you expect to be below the smallest eigenvalue of the Hessian, for example half of the smallest weight on
its diagonal.

| Result | Meaning | `finding` |
|---|---|---|
| `MERIT_ACCEPTED` | The exact values meet the tolerances. | Valid |
| `MERIT_OUT_OF_TOLERANCE` | A measured value does not meet the tolerances, or a tolerance is not a valid number. | Valid |
| `MERIT_INVALID_DATA` | A number or an index of the problem or the solution is not valid. | No meaning |
| `MERIT_MISSING_LIMIT` | A multiplier belongs to a limit that does not exist. | No meaning |
| `MERIT_TOO_LARGE` | An intermediate value is too large for the arithmetic. | No meaning |
| `MERIT_INVALID_CALL` | A pointer, a count, the number `c` or the memory is not valid. | Not written |

The value of `MERIT_INVALID_CALL` is 0. Thus a status that is only set to zero does not mean acceptance.

## Memory

- The library does not allocate memory. The caller allocates it once and uses it for each call.
- For a problem with 60 inputs, 91 forms, 90 slacks and 1,049 rows, `merit_solve` needs 506,984 bytes, and
  `merit_verify` needs 182,208 bytes.
- The content of the memory has no meaning between two calls. Thus both functions can use the same memory, if it is
  large enough for both.
- Both functions copy the problem to this memory. `merit_verify` also copies the solution, and `merit_solve` the
  multipliers.
- Threads can call the functions at the same time if each thread has its own memory.

## Cost

This table has the approximate cost for a problem with 60 inputs, 91 forms, 90 slacks and 1,049 rows:

| Part | Instructions |
|---|---|
| Copy of the data, in each call | 100,000 |
| `merit_verify` | 1.3 million |
| `merit_solve` with one iteration | 2 to 3 million |
| Each further iteration | 0.12 million |

## Conventions

- Matrices are in row-major order.
- The functions read only the lower triangle of the Hessian.
- A limit of `1e30` or more is no limit, but an IEEE infinity is invalid data.

## What the caller must do

The C interface is not in SPARK. It examines the counts, the number `c`, the size and the alignment of the memory, and
finds null pointers. The caller must make sure that:

- each pointer points to an array with the stated number of elements, aligned for its type
- the memory does not overlap the other arguments
- the arrays of `merit_answer` do not overlap the other arguments
- no other thread changes the arguments during the call
- the processor rounds to nearest, and does not replace subnormal numbers with zero
