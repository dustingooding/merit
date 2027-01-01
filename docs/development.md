# Development

## Tools

CI builds, tests and proves `merit` on Ubuntu 24.04 with an x86-64 processor. Other platforms are not tested.

The build needs CMake 3.25 or later, Make, a C and a C++20 compiler for the tests, and these Ada tools:

| Tool | Version |
|---|---|
| `gnat_native` | 16.1.0 |
| `gprbuild` | 26.0.1 |
| `gnatprove` | 16.1.0 |

[Alire](https://alire.ada.dev) 2.1.1 installs the Ada tools in `~/.alire`:

```sh
alr install gnat_native=16.1.0 gprbuild=26.0.1 gnatprove=16.1.0
```

The tests with recorded problems need the HDF5 C library. On Ubuntu, install the package `libhdf5-dev`. To build
without these tests, configure with `-DMERIT_RECORDED_TESTS=OFF`. The library itself does not use HDF5.

The tests of the Rust interface need Rust 1.85 or later. To build without these tests, configure with
`-DMERIT_RUST_TESTS=OFF`.

To build only the library, configure with `-DBUILD_TESTING=OFF`. This build needs all Ada tools, but no C or C++
compiler, Rust or HDF5. It has no tests and no proof.

CMake looks in `~/.alire/bin` first, then on the `PATH`. Do not add `~/.alire/bin` to the `PATH`: it also contains
`gcc` and `g++`, which would replace the system compilers.

## Commands

| Command | Result |
|---|---|
| `cmake --preset=default` | Configures the build in `out/build/default`. |
| `cmake --build --preset=default` | Builds the library and the tests. |
| `ctest --preset=default` | Runs the tests and both proofs. |
| `ctest --preset=unit` | Runs the tests only. |
| `ctest --preset=proof` | Runs the proof of the library only. |
| `ctest --preset=theory` | Runs the proof of the theory only. The library does not depend on it. |

The preset `sanitize` runs the tests of the C and C++ interfaces with AddressSanitizer and UndefinedBehaviorSanitizer, in
`out/build/sanitize`. The sanitizers examine the tests and the headers, but not the Ada code:

```sh
cmake --preset=sanitize
cmake --build --preset=sanitize
ctest --preset=sanitize
```

A proof fails if GNATprove cannot prove a check. The first proof of the library takes approximately 30 minutes. After a
change, GNATprove uses the results of the checks that did not change.

Ada projects can also use `merit` as an Alire crate. To build the crate and its tests, run `alr build` in `tests/`.

## Method of work

1. Write the contract and the tests.
2. Make sure that the proof and the tests fail.
3. Write the body.
4. Change the body in ways that make it incorrect. Make sure that the proof fails each time.

To add a test program in Ada, write `tests/src/test_<name>.adb` and add it to `tests/merit_tests.gpr` and
`tests/alire.toml`. CMake finds the file, and the test fails if `merit_tests.gpr` does not build it.

## Recorded problems

`tests/recorded/data/recorded.h5` contains 96 problems of the vehicle controller in `ugv-nav`, with the solutions of the
solver DAQP. DAQP stopped at its iteration limit for 45 of them. The checker must accept the other 51 and reject
these 45. The test `recorded` also compares these numbers with the content of the file. `Merit.Solver` must solve all 96, also with changed data and from other starts.
[Problem](problem.md#recorded-problems) describes the layout of the file. The tool `record_qps` in `ugv-nav` writes it.

## Rules for the library code

- All code in `src/` is in SPARK. The code in `c_api/` is not, because it uses addresses from C programs.
- The library does not use the heap, global state, exceptions, or the Ada run-time library. The test
  `no_external_symbols` checks the last rule.
- `merit.adc` prohibits `pragma Assume` and `pragma Annotate`, because they can hide a check that is not proven.
- `-ffp-contract=off` prevents fused operations. The proof assumes that each operation rounds.
- `-fno-tree-loop-distribute-patterns` prevents calls of `memset` and `memcpy`.
- `-gnatp` removes the run-time checks. The proof shows that they cannot fail.

## Rules for the proofs

- If the provers need too much time, do not increase the time limit. Decrease the number of facts that they see. The
  package `Merit.Factor_Facts` hides definitions in its body for this reason.
- A quantified condition that a subprogram only passes on must be a function with a postcondition, and not an
  expression function.
- Each fact about a large record costs many prover steps, even a simple one. Put the data of one task into a record and
  a package of its own, and hide the definition of its invariant in the body. `Merit.Working_Set` is an example.
- Compare prover steps, not prover times. The times depend on the load of the computer.
- The provers do not find the relation between a record component and an array parameter. Pass an array as a parameter
  of its own if a quantified postcondition contains it.

## Files

| Path | Content |
|---|---|
| `src/` | The library |
| `c_api/` | The C interface |
| `c_api/include/merit/` | The C and C++ headers |
| `rust/` | The Rust interface and its tests, a Cargo crate |
| `theory/` | The machine proof of the [theory](theory.md), which is not complete. It is not a part of the library. |
| `tests/` | The tests, a separate Alire crate |
| `tests/c/` | The tests of the C interface from C |
| `tests/cpp/` | The tests of the C++ interface |
| `tests/recorded/` | The tests with recorded problems, which need HDF5 |
| `docs/` | The documentation. GitHub Pages publishes it from `main`. |
| `gpr/` | The SPARKlib project for CMake builds |
| `merit.gpr`, `merit.adc` | The project file and the language restrictions |
| `paseo.json` | The setup and the scripts for Paseo worktrees |
