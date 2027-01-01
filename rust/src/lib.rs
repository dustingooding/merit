//! `merit` checks solutions of strictly convex quadratic programs with proven code. The checker is written in
//! Ada/SPARK, and this crate is its Rust interface.
//!
//! [problem.md](https://github.com/dustingooding/merit/blob/main/docs/problem.md) defines the problem and the solution.
//! [rust-interface.md](https://github.com/dustingooding/merit/blob/main/docs/rust-interface.md) describes this crate.
//!
//! ```
//! use merit::{Checker, Matrix, Problem, Row, Shape, Sizes, Solution, Tolerances};
//!
//! // Once, before the control loop starts. This allocates all memory.
//! let mut checker = Checker::new(Sizes { inputs: 2, forms: 0, slacks: 0, rows: 1 })?;
//!
//! // Minimize u0² + u1² - 2 u0 - 4 u1, with u0 + u1 <= 2.
//! let problem = Problem {
//!     slack_weight: 1.0,
//!     hessian: Matrix::by_rows(&[2.0, 0.0, 0.0, 2.0], Shape { rows: 2, columns: 2 }),
//!     gradient: &[-2.0, -4.0],
//!     input_lower: &[-merit::INFINITE_LIMIT; 2],
//!     input_upper: &[merit::INFINITE_LIMIT; 2],
//!     forms: Matrix::EMPTY,
//!     rows: &[Row::new(0, 1.0).with_second(1, 1.0).with_upper(2.0)],
//!     curvature_claim: 1.0,
//! };
//! let solution = Solution { inputs: &[0.5, 1.5], slacks: &[], multipliers: &[0.0, 0.0, 1.0] };
//!
//! // In the control loop. This allocates nothing. The result is `Ok` only if the checker accepts the solution.
//! let finding = checker.verify(&problem, &solution, &Tolerances { limit_move: 1e-5, distance: 1e-6 })?;
//! assert!(finding.distance() <= 1e-6);
//! # Ok::<(), Box<dyn std::error::Error>>(())
//! ```

#[cfg(not(target_pointer_width = "64"))]
compile_error!("merit supports only targets with 64-bit pointers: the calculations of the memory sizes need them");

mod checker;
mod ffi;
mod layout;
mod matrix;
mod problem;

pub use checker::{Checker, Finding, InvalidSizes, Rejection, Tolerances};
pub use matrix::{Matrix, Shape};
pub use problem::{INFINITE_LIMIT, Problem, Row, Sizes, Solution};
