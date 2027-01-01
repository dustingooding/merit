# merit

`merit` is a library for real-time control, written in Ada/SPARK. It solves strictly convex quadratic programs (QPs)
and checks each solution with proven code.

**Status: early release.** The solver and the checker are ready for evaluation, from Ada, C, C++ and Rust. The
interfaces can change before version 1.0.

## Design

The checker and the solver are independent. The checker accepts the solution of any solver. It calculates three
values:

- the residual of the optimality condition
- the largest change of a limit that makes the solution consistent with its multipliers
- a lower bound of the smallest eigenvalue of the Hessian

These values bound the error of the solution. [docs/theory.md](docs/theory.md) gives the theorems and their proofs.
The checker also uses floating-point arithmetic, so it calculates intervals that contain the exact values.
[docs/rounding.md](docs/rounding.md) describes the method.

The solver uses a dual active-set method with a warm start. The caller sets the largest number of iterations. No proof
shows that the solver finds the optimum, so give each solution to the checker. [docs/solver.md](docs/solver.md)
describes the method.

[docs/problem.md](docs/problem.md) defines the problem and the solution.
[docs/cpp-interface.md](docs/cpp-interface.md) describes the use from C++,
[docs/rust-interface.md](docs/rust-interface.md) the use from Rust, and [docs/c-interface.md](docs/c-interface.md) the
use from C.

The library does not allocate memory, does not raise exceptions, and does not use the Ada run-time library. The
C++ and Rust interfaces allocate memory, but only when the program makes a solver or a checker. The C++ constructors can
throw.

Ada programs use the packages [`Merit.Solver`](src/merit-solver.ads) and [`Merit.Checker`](src/merit-checker.ads)
directly. The contracts in these files state what the caller must do.

## Assurance

| Claim | Evidence |
|---|---|
| The library has no run-time errors, for any bits in the problem, the solution, the tolerances and the limits of the solver. | Proven by GNATprove |
| The measured residual and the measured change of the limits are not below the exact values. | Proven by GNATprove, and tested against rational arithmetic |
| The deviation of the factorization from the Hessian is within the bound that [theorem 3](docs/theory.md#theorem-3) needs. | Proven by GNATprove |
| If the checker accepts a solution, the exact residual and the exact change of the limits meet the tolerances of the caller. | Proven by GNATprove |
| The solver stops after at most the number of iterations that the caller permits. | Proven by GNATprove |
| Each multiplier of the solver belongs to a limit that exists. | Proven by GNATprove |
| The solver finds the optimum. | Tested only. The checker examines each solution. |
| The measured values are near the exact values. | Tested only |
| The checker accepts correct solutions and rejects incorrect solutions of recorded problems. | Tested only |
| The C and C++ interfaces give the data of the caller to the solver and the checker without a change. | Tested only |
| The C and C++ interfaces return the results without a change. | Tested only |
| The Rust interface gives the data of the caller to the solver and the checker without a change. | Tested only |
| The Rust interface returns the results without a change. | Tested only |
| The library needs no external symbols. | Tested only |
| Theorems 1, 2 and 3 in `docs/theory.md` are correct. | Proven on paper |

These claims depend on the following assumptions:

- GNATprove and its provers are correct.
- The compiler is correct, and the build uses the switches in `merit.gpr`.
- The processor uses IEEE 754 binary64 arithmetic and rounds to nearest, ties to even.
- The processor does not replace subnormal numbers with zero. Some programs set this mode for speed, for example with
  `-ffast-math`.
- An Ada caller obeys the preconditions. The compiled library does not check them.
- A C or C++ caller obeys the rules of the [C interface](docs/c-interface.md#what-the-caller-must-do) or the
  [C++ interface](docs/cpp-interface.md#what-the-caller-must-do).
- A Rust caller obeys the rules of the [Rust interface](docs/rust-interface.md#what-the-caller-must-do).

## Build

[docs/development.md](docs/development.md) describes the installation of the tools.

```sh
cmake --preset=default
cmake --build --preset=default
ctest --preset=default
```

## License

[Apache-2.0 WITH LLVM-exception](LICENSE)
