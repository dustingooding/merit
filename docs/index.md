# merit

`merit` is a library for real-time control, written in Ada/SPARK. It will solve strictly convex quadratic programs and
check each solution with proven code.

**Status: early release.** The checker is ready for evaluation, from Ada, C and C++. Its interfaces can change before
version 1.0. The solver does not exist yet.

- [Theory of the checker](theory.md): the values that the checker calculates, and what they show
- [Problem](problem.md): the problem, the solution, and the layout of the recorded problems
- [C++ interface](cpp-interface.md): how C++ programs use the checker
- [C interface](c-interface.md): how C programs use the checker
- [Rounding](rounding.md): how floating-point calculations give proven intervals
- [Development](development.md): tools, commands and rules

The [README](https://github.com/dustingooding/merit#assurance) lists what is proven, what is tested and what is assumed.
