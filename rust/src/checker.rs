use std::error::Error;
use std::fmt;

use crate::ffi;
use crate::layout::ProblemLayout;
use crate::problem::{Problem, Sizes, Solution};

/// The largest values that the checker accepts.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Tolerances {
    /// For [`Finding::largest_move`].
    pub limit_move: f64,
    /// For [`Finding::distance`].
    pub distance: f64,
}

/// The measured values of a solution.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Finding {
    /// At least the square of the Euclidean norm of the residual.
    pub residual_squared: f64,
    /// At least the largest move of a limit.
    pub largest_move: f64,
    /// At most the smallest eigenvalue of the Hessian. It can be negative.
    pub curvature: f64,
}

impl Finding {
    /// The value that [`Tolerances::distance`] limits, for reports. This calculation has no margin for rounding.
    #[must_use]
    pub fn distance(&self) -> f64 {
        if self.curvature > 0.0 { self.residual_squared.sqrt() / self.curvature } else { f64::INFINITY }
    }
}

/// The reason why the checker did not accept a solution.
#[non_exhaustive]
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Rejection {
    /// A measured value does not meet the tolerances, or a tolerance is not a valid number.
    OutOfTolerance(Finding),
    /// A number or an index of the problem or the solution is not valid.
    InvalidData,
    /// A multiplier belongs to a limit that does not exist.
    MissingLimit,
    /// An intermediate value is too large for the arithmetic.
    TooLarge,
    /// [`Problem::curvature_claim`] is not a valid number.
    InvalidCurvatureClaim,
    /// A part of the problem or the solution does not have the size of the checker.
    WrongSize {
        /// The name of the field in [`Problem`] or [`Solution`].
        field: &'static str,
    },
    /// The library returned a status that this crate does not know. The library and the crate have different versions.
    UnknownStatus(i32),
}

impl fmt::Display for Rejection {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::OutOfTolerance(finding) => write!(
                formatter,
                "the solution is out of tolerance: the largest move of a limit is {:e}, and the distance is {:e}",
                finding.largest_move,
                finding.distance()
            ),
            Self::InvalidData => {
                formatter.write_str("a number or an index of the problem or the solution is not valid")
            }
            Self::MissingLimit => formatter.write_str("a multiplier belongs to a limit that does not exist"),
            Self::TooLarge => formatter.write_str("an intermediate value is too large for the arithmetic"),
            Self::InvalidCurvatureClaim => formatter.write_str("the curvature claim is not a valid number"),
            Self::WrongSize { field } => {
                write!(formatter, "the size of `{field}` does not agree with the sizes of the checker")
            }
            Self::UnknownStatus(status) => write!(formatter, "the library returned the unknown status {status}"),
        }
    }
}

impl Error for Rejection {}

/// A number in [`Sizes`] is above 65,536.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct InvalidSizes;

impl fmt::Display for InvalidSizes {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.write_str("a size is above 65,536")
    }
}

impl Error for InvalidSizes {}

/// Checks solutions of problems of one size.
pub struct Checker {
    // The elements are f64 for the alignment. The content has no meaning.
    memory: Vec<f64>,
    layout: ProblemLayout,
}

impl Checker {
    /// Allocates all memory for the checks.
    ///
    /// # Errors
    ///
    /// Returns [`InvalidSizes`] if a size is above 65,536.
    pub fn new(sizes: Sizes) -> Result<Self, InvalidSizes> {
        let count = |size: usize| i32::try_from(size).map_err(|_| InvalidSizes);
        let bytes =
            ffi::merit_memory_size(count(sizes.inputs)?, count(sizes.forms)?, count(sizes.slacks)?, count(sizes.rows)?);
        if bytes == 0 {
            return Err(InvalidSizes);
        }
        Ok(Self { memory: vec![0.0; bytes.div_ceil(size_of::<f64>())], layout: ProblemLayout::new(sizes) })
    }

    /// Measures the solution and compares it with the tolerances. The result is `Ok` only if the checker accepts the
    /// solution.
    ///
    /// This function allocates nothing. The checker keeps no data of the problem for the next call.
    ///
    /// # Errors
    ///
    /// Returns a [`Rejection`] if the checker does not accept the solution. Do not use the solution in this case.
    pub fn verify(
        &mut self,
        problem: &Problem,
        solution: &Solution,
        tolerances: &Tolerances,
    ) -> Result<Finding, Rejection> {
        let c_problem = self.layout.convert_problem(problem)?;
        let c_solution = self.layout.convert_solution(solution)?;
        let c_tolerances = ffi::Tolerances { limit_move: tolerances.limit_move, distance: tolerances.distance };
        let mut c_finding = ffi::Finding::default();

        // SAFETY: the conversions make sure that each pointer points to the number of elements that the counts state.
        // The data of the caller and the layout stay borrowed until the function returns. The memory and the finding
        // belong to this function alone, so they do not overlap the other arguments. The function keeps no pointer.
        let status = unsafe {
            ffi::merit_verify(
                &c_problem,
                &c_solution,
                problem.curvature_claim,
                &c_tolerances,
                self.memory.as_mut_ptr().cast(),
                size_of_val(self.memory.as_slice()),
                &mut c_finding,
            )
        };

        let finding = Finding {
            residual_squared: c_finding.residual_squared,
            largest_move: c_finding.largest_move,
            curvature: c_finding.curvature,
        };
        match status {
            ffi::ACCEPTED => Ok(finding),
            ffi::OUT_OF_TOLERANCE => Err(Rejection::OutOfTolerance(finding)),
            ffi::INVALID_DATA => Err(Rejection::InvalidData),
            ffi::MISSING_LIMIT => Err(Rejection::MissingLimit),
            ffi::TOO_LARGE => Err(Rejection::TooLarge),
            // The pointers, the counts and the memory are valid, so only the claim can be the cause.
            ffi::INVALID_CALL => Err(Rejection::InvalidCurvatureClaim),
            unknown => Err(Rejection::UnknownStatus(unknown)),
        }
    }
}

impl fmt::Debug for Checker {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.debug_struct("Checker").field("sizes", &self.layout.sizes()).finish_non_exhaustive()
    }
}
