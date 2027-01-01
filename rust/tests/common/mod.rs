//! The problem that the tests of the checker and the solver use.

use merit::{Matrix, Problem, Row, Shape, Sizes, Tolerances};

pub const SIZES: Sizes = Sizes { inputs: 2, forms: 3, slacks: 1, rows: 2 };
pub const SQUARE: Shape = Shape { rows: 2, columns: 2 };
pub const FORMS: Shape = Shape { rows: 3, columns: 2 };
pub const LARGEST_COUNT: usize = 65_536;

/// A problem with a known optimum at u = (1, 2), s = 0.5. The first input and both rows are at their upper limits. The
/// rows use only the first form. The entry of the Hessian above the diagonal is not a number.
pub struct Example {
    pub hessian_by_rows: [f64; 4],
    pub hessian_by_columns: [f64; 4],
    pub gradient: [f64; 2],
    pub input_lower: [f64; 2],
    pub input_upper: [f64; 2],
    pub forms_by_rows: [f64; 6],
    pub forms_by_columns: [f64; 6],
    pub rows: [Row; 2],
    pub inputs: [f64; 2],
    pub slacks: [f64; 1],
    pub multipliers: [f64; 5],
    pub tolerances: Tolerances,
}

impl Example {
    pub fn new() -> Self {
        Self {
            hessian_by_rows: [2.0, f64::NAN, 1.0, 3.0],
            hessian_by_columns: [2.0, 1.0, f64::NAN, 3.0],
            gradient: [-6.0, -11.0],
            input_lower: [-5.0, -5.0],
            input_upper: [1.0, 5.0],
            forms_by_rows: [1.0, 2.0, 3.0, 4.0, 5.0, 6.0],
            forms_by_columns: [1.0, 3.0, 5.0, 2.0, 4.0, 6.0],
            rows: [
                Row::new(0, 1.0).with_second(2, 0.5).with_upper(3.5),
                Row::new(1, 1.0).with_slack(0, -1.0).with_lower(-4.0).with_upper(1.5),
            ],
            inputs: [1.0, 2.0],
            slacks: [0.5],
            multipliers: [0.5, 0.0, 0.0, 1.0, 3.0],
            tolerances: Tolerances { limit_move: 1e-9, distance: 1e-9 },
        }
    }

    pub fn problem(&self) -> Problem<'_> {
        Problem {
            slack_weight: 2.0,
            hessian: Matrix::by_rows(&self.hessian_by_rows, SQUARE),
            gradient: &self.gradient,
            input_lower: &self.input_lower,
            input_upper: &self.input_upper,
            forms: Matrix::by_rows(&self.forms_by_rows, FORMS),
            rows: &self.rows,
            curvature_claim: 1.0,
        }
    }
}
