# C interface

C programs use the checker with the header
[`merit/merit.h`](https://github.com/dustingooding/merit/blob/main/c_api/include/merit/merit.h)
and the static library `libmerit.a`. [problem.md](problem.md) defines the problem and the solution.
[theory.md](theory.md#acceptance) shows what acceptance means. For C++ programs, use the
[C++ interface](cpp-interface.md): it finds more errors of the caller.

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

The build needs the Ada tools in [development.md](development.md#tools), also GNATprove: its installation contains
SPARKlib, which the contracts use. The build does not run the proof or the tests, and it does not need HDF5. The program
does not need an Ada run-time library.

## Functions

| Function | Result |
|---|---|
| `merit_memory_size` | The number of bytes that `merit_verify` needs for a problem of a given size |
| `merit_verify` | Measures a solution and compares it with the tolerances |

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

The third argument is the number `c` in [theory.md](theory.md#calculation-of-the-eigenvalue-bound).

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

- The library does not allocate memory. The caller allocates it once and uses it for each check.
- A problem with 60 inputs, 91 forms, 90 slacks and 1,049 rows needs 182,208 bytes.
- `merit_verify` copies the problem and the solution to this memory. For a problem of this size, the copy takes
  approximately 100,000 instructions, and the check takes approximately 1.3 million.
- Threads can call `merit_verify` at the same time if each thread has its own memory.

## Conventions

- Matrices are in row-major order.
- `merit_verify` reads only the lower triangle of the Hessian.
- A limit of `1e30` or more is no limit, but an IEEE infinity is invalid data.

## What the caller must do

The C interface is not in SPARK. It examines the counts, the number `c`, the size and the alignment of the memory, and
finds null pointers. The caller must make sure that:

- each pointer points to an array with the stated number of elements, aligned for its type
- the memory does not overlap the other arguments
- no other thread changes the arguments during the call
- the processor rounds to nearest, and does not replace subnormal numbers with zero
