# merit

`merit` is a library for real-time control, written in Ada/SPARK. It solves strictly convex quadratic programs and
checks each solution with proven code.

**Status: early release.** The solver and the checker are ready for evaluation, from Ada, C and C++. From Rust, only the
checker is available. The interfaces can change before version 1.0.

- [Theory of the checker](theory.md): the values that the checker calculates, and what they show
- [Problem](problem.md): the problem, the solution, and the layout of the recorded problems
- [Method of the solver](solver.md): how the solver works, and the meaning of its results
- [C++ interface](cpp-interface.md): how C++ programs use the solver and the checker
- [C interface](c-interface.md): how C programs use the solver and the checker
- [Rust interface](rust-interface.md): how Rust programs use the checker
- [Rounding](rounding.md): how floating-point calculations give proven intervals
- [Development](development.md): tools, commands and rules

The [README](https://github.com/dustingooding/merit#assurance) lists what is proven, what is tested and what is assumed.
