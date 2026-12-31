# Development

## Tools

The build needs CMake 3.25 or later, Make, and these Ada tools:

| Tool | Version |
|---|---|
| `gnat_native` | 16.1.0 |
| `gprbuild` | 26.0.1 |
| `gnatprove` | 16.1.0 |

[Alire](https://alire.ada.dev) 2.1.1 installs the Ada tools in `~/.alire`:

```sh
alr install gnat_native=16.1.0 gprbuild=26.0.1 gnatprove=16.1.0
```

CMake looks in `~/.alire/bin` first, then on the `PATH`. Do not add `~/.alire/bin` to the `PATH`: it also contains
`gcc` and `g++`, which would replace the system compilers.

## Commands

| Command | Result |
|---|---|
| `cmake --preset=default` | Configures the build in `out/build/default`. |
| `cmake --build --preset=default` | Builds the library and the tests. |
| `ctest --preset=default` | Runs the tests and the proof. |
| `ctest --preset=unit` | Runs the tests only. |
| `ctest --preset=proof` | Runs the proof only. |

The proof fails if GNATprove cannot prove a check.

Ada projects can also use `merit` as an Alire crate. To build the crate and its tests, run `alr build` in `tests/`.

## Method of work

1. Write the contract and the tests.
2. Make sure that the proof and the tests fail.
3. Write the body.
4. Change the body in ways that make it incorrect. Make sure that the proof fails each time.

## Rules for the library code

- All code in `src/` is in SPARK.
- The library does not use the heap, global state, exceptions, or the Ada run-time library. The test
  `no_external_symbols` checks the last rule.
- `merit.adc` prohibits `pragma Assume` and `pragma Annotate`, because they can hide a check that is not proven.
- `-ffp-contract=off` prevents fused operations. The proof assumes that each operation rounds.
- `-gnatp` removes the run-time checks. The proof shows that they cannot fail.

## Files

| Path | Content |
|---|---|
| `src/` | The library |
| `tests/` | The tests, a separate Alire crate |
| `docs/` | The documentation. GitHub Pages publishes it from `main`. |
| `gpr/` | The SPARKlib project for CMake builds |
| `merit.gpr`, `merit.adc` | The project file and the language restrictions |
| `paseo.json` | The setup and the scripts for Paseo worktrees |
