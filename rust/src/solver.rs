use std::error::Error;
use std::fmt;

use crate::ffi;
use crate::layout::{ProblemLayout, WrongSize, allocate};
use crate::problem::{Answer, InvalidSizes, Problem, Sizes};

/// The limits of the solver.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct SolverLimits {
    /// The solver stops after this number of iterations. A number above `i32::MAX` has the effect of `i32::MAX`.
    pub max_iterations: u32,
    /// The largest violation of a limit that the solver leaves. Not negative.
    pub violation: f64,
}

/// The solver found a solution. This is the opinion of the solver, not a proof.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Solved {
    /// The number of iterations.
    pub iterations: u32,
}

/// The reason why the solver found no solution. This is the opinion of the solver, not a proof.
#[non_exhaustive]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SolverFailure {
    /// The solver stopped after [`SolverLimits::max_iterations`]. The answer is the last complete point.
    IterationLimit {
        /// The number of iterations.
        iterations: u32,
    },
    /// The limits contradict each other. The answer is the last complete point.
    Infeasible {
        /// The number of iterations.
        iterations: u32,
    },
    /// The Hessian is not positive definite, or the slack weight is not more than zero. The answer contains zeros.
    NotConvex,
    /// A number or an index of the problem or the solver limits is not valid. The answer contains zeros.
    InvalidData,
    /// An intermediate value is too large for the arithmetic. The answer is the last complete point, or contains zeros.
    TooLarge {
        /// The number of iterations.
        iterations: u32,
    },
    /// A part of the problem or the answer does not have the size of the solver. The solver did not write the answer.
    WrongSize {
        /// The name of the field in [`Problem`] or [`Answer`].
        field: &'static str,
    },
    /// The library returned a status that this crate does not expect. The library and the crate have different versions.
    UnknownStatus(i32),
}

impl fmt::Display for SolverFailure {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::IterationLimit { iterations } => {
                write!(formatter, "the solver stopped at the iteration limit (after {iterations} iterations)")
            }
            Self::Infeasible { iterations } => {
                write!(formatter, "the limits contradict each other (found after {iterations} iterations)")
            }
            Self::NotConvex => {
                formatter.write_str("the Hessian is not positive definite, or the slack weight is not more than zero")
            }
            Self::InvalidData => {
                formatter.write_str("a number or an index of the problem or the solver limits is not valid")
            }
            Self::TooLarge { iterations } => write!(
                formatter,
                "an intermediate value is too large for the arithmetic (found after {iterations} iterations)"
            ),
            Self::WrongSize { field } => {
                write!(formatter, "the size of `{field}` does not agree with the sizes of the solver")
            }
            Self::UnknownStatus(status) => write!(formatter, "the library returned the unexpected status {status}"),
        }
    }
}

impl Error for SolverFailure {}

impl From<WrongSize> for SolverFailure {
    fn from(WrongSize { field }: WrongSize) -> Self {
        Self::WrongSize { field }
    }
}

/// Solves problems of one size.
/// [solver.md](https://github.com/dustingooding/merit/blob/main/docs/solver.md) describes the method.
pub struct Solver {
    // The content has no meaning.
    memory: Vec<f64>,
    layout: ProblemLayout,
}

impl Solver {
    /// Allocates all memory for the solver.
    ///
    /// # Errors
    ///
    /// Returns [`InvalidSizes`] if a size is above 65,536.
    pub fn new(sizes: Sizes) -> Result<Self, InvalidSizes> {
        let memory = allocate(sizes, ffi::merit_solver_memory_size)?;
        Ok(Self { memory, layout: ProblemLayout::new(sizes) })
    }

    /// Reads the start from the multipliers of the answer, and writes all arrays of the answer.
    ///
    /// `Ok` is not a proof. Give the answer to [`Checker::verify`](crate::Checker::verify), and use it only if the
    /// checker accepts it. The checker can also accept the answer after [`SolverFailure::IterationLimit`].
    ///
    /// This function allocates nothing. The solver keeps no state for the next call: the start is in the answer.
    ///
    /// # Errors
    ///
    /// Returns a [`SolverFailure`] if the solver found no solution.
    pub fn solve(
        &mut self,
        problem: &Problem,
        answer: &mut Answer,
        limits: &SolverLimits,
    ) -> Result<Solved, SolverFailure> {
        let c_problem = self.layout.convert_problem(problem)?;
        let c_answer = self.layout.convert_answer(answer)?;
        let c_limits = ffi::SolverLimits {
            max_iterations: i32::try_from(limits.max_iterations).unwrap_or(i32::MAX),
            violation: limits.violation,
        };
        let mut c_iterations = 0;

        // SAFETY: the conversions make sure that each pointer points to the number of elements that the counts state.
        // The data of the caller and the layout stay borrowed until the function returns. The answer is borrowed
        // exclusively, and the memory and the iterations belong to this function alone, so the function writes nothing
        // that overlaps the other arguments. The function keeps no pointer.
        let status = unsafe {
            ffi::merit_solve(
                &c_problem,
                &c_answer,
                &c_limits,
                self.memory.as_mut_ptr().cast(),
                size_of_val(self.memory.as_slice()),
                &mut c_iterations,
            )
        };

        let iterations = c_iterations.unsigned_abs(); // never negative
        match status {
            ffi::SOLVER_SOLVED => Ok(Solved { iterations }),
            ffi::SOLVER_ITERATION_LIMIT => Err(SolverFailure::IterationLimit { iterations }),
            ffi::SOLVER_INFEASIBLE => Err(SolverFailure::Infeasible { iterations }),
            ffi::SOLVER_NOT_CONVEX => Err(SolverFailure::NotConvex),
            ffi::SOLVER_INVALID_DATA => Err(SolverFailure::InvalidData),
            ffi::SOLVER_TOO_LARGE => Err(SolverFailure::TooLarge { iterations }),
            // This includes the invalid call: the pointers, the counts and the memory are valid, thus a library of the
            // same version does not return it.
            unknown => Err(SolverFailure::UnknownStatus(unknown)),
        }
    }
}

impl fmt::Debug for Solver {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.debug_struct("Solver").field("sizes", &self.layout.sizes()).finish_non_exhaustive()
    }
}
