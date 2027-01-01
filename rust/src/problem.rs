use std::error::Error;
use std::fmt;

use crate::matrix::Matrix;

/// An upper limit of this value or more, and a lower limit of the negative value or less, is no limit.
///
/// An IEEE infinity is not a limit, but invalid data.
pub const INFINITE_LIMIT: f64 = 1e30;

/// The number of elements of each part of a problem. Each number can be 65,536 or less.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Sizes {
    /// The number of inputs.
    pub inputs: usize,
    /// The number of forms.
    pub forms: usize,
    /// The number of slacks.
    pub slacks: usize,
    /// The number of rows.
    pub rows: usize,
}

/// A number in [`Sizes`] is above 65,536.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct InvalidSizes;

impl fmt::Display for InvalidSizes {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.write_str("a size is above 65,536")
    }
}

impl Error for InvalidSizes {}

/// A pair of limits for a sum of one or two expressions and a slack:
///
/// `lower <= c1 * e[first] + c2 * e[second] + c3 * s[slack] <= upper`
///
/// The expressions `e` are the inputs, then the forms. Thus the form `j` has the index `inputs + j`. All indexes start
/// at 0. If an index does not exist, the solver and the checker report invalid
/// data.
///
/// ```
/// # use merit::Row;
/// // e[0] + 0.5 * e[2] - s[1] <= 3.5
/// let row = Row::new(0, 1.0).with_second(2, 0.5).with_slack(1, -1.0).with_upper(3.5);
/// ```
// The C interface reads this type directly. The fields have the order of `merit_row` in merit.h.
#[repr(C)]
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Row {
    first: i32,
    second: i32,
    slack: i32,
    first_coefficient: f64,
    second_coefficient: f64,
    slack_coefficient: f64,
    lower: f64,
    upper: f64,
}

impl Row {
    const NO_INDEX: i32 = -1;

    /// A row with one expression and without limits.
    #[must_use]
    pub const fn new(first: usize, coefficient: f64) -> Self {
        Self {
            first: to_c_index(first),
            second: Self::NO_INDEX,
            slack: Self::NO_INDEX,
            first_coefficient: coefficient,
            second_coefficient: 0.0,
            slack_coefficient: 0.0,
            lower: -INFINITE_LIMIT,
            upper: INFINITE_LIMIT,
        }
    }

    /// The same row with this second expression.
    #[must_use]
    pub const fn with_second(self, second: usize, coefficient: f64) -> Self {
        Self { second: to_c_index(second), second_coefficient: coefficient, ..self }
    }

    /// The same row with this slack.
    #[must_use]
    pub const fn with_slack(self, slack: usize, coefficient: f64) -> Self {
        Self { slack: to_c_index(slack), slack_coefficient: coefficient, ..self }
    }

    /// The same row with this lower limit.
    #[must_use]
    pub const fn with_lower(self, lower: f64) -> Self {
        Self { lower, ..self }
    }

    /// The same row with this upper limit.
    #[must_use]
    pub const fn with_upper(self, upper: f64) -> Self {
        Self { upper, ..self }
    }
}

/// An index that is too large for the C interface becomes the largest one. No problem has it, thus the
/// library finds it.
const fn to_c_index(index: usize) -> i32 {
    if index > i32::MAX as usize { i32::MAX } else { index as i32 }
}

/// Views of the data of a problem.
#[derive(Clone, Copy, Debug)]
pub struct Problem<'a> {
    /// The weight of the slacks. More than zero.
    pub slack_weight: f64,
    /// inputs x inputs. Only the lower triangle counts.
    pub hessian: Matrix<'a>,
    /// One element for each input.
    pub gradient: &'a [f64],
    /// One lower limit for each input.
    pub input_lower: &'a [f64],
    /// One upper limit for each input.
    pub input_upper: &'a [f64],
    /// forms x inputs: each row of the matrix is a form. [`Matrix::EMPTY`] if the problem has no forms.
    pub forms: Matrix<'a>,
    /// The rows.
    pub rows: &'a [Row],
    /// A number that the caller expects to be below the smallest eigenvalue of the Hessian, for example half of the
    /// smallest weight on its diagonal. The checker does not trust it, and the solver does not
    /// use it.
    pub curvature_claim: f64,
}

/// Views of the data of a solution.
#[derive(Clone, Copy, Debug)]
pub struct Solution<'a> {
    /// One value for each input.
    pub inputs: &'a [f64],
    /// One value for each slack.
    pub slacks: &'a [f64],
    /// One multiplier for each input, then for each slack, then for each row.
    pub multipliers: &'a [f64],
}

/// The arrays that the solver writes.
///
/// The multipliers are also the start of the solver. Zeros give a cold start, and the multipliers of a similar problem
/// give a warm start. The solver does not read the inputs and the slacks.
#[derive(Debug)]
pub struct Answer<'a> {
    /// One value for each input.
    pub inputs: &'a mut [f64],
    /// One value for each slack.
    pub slacks: &'a mut [f64],
    /// One multiplier for each input, then for each slack, then for each row.
    pub multipliers: &'a mut [f64],
}

impl Answer<'_> {
    /// A view of the answer for [`Checker::verify`](crate::Checker::verify).
    #[must_use]
    pub fn as_solution(&self) -> Solution<'_> {
        Solution { inputs: self.inputs, slacks: self.slacks, multipliers: self.multipliers }
    }
}
