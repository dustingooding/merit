use crate::ffi;
use crate::matrix::{Matrix, Shape};
use crate::problem::{Answer, InvalidSizes, Problem, Sizes, Solution};

/// A part of the data does not have the size that the sizes of the problem need.
pub struct WrongSize {
    pub field: &'static str,
}

/// Allocates the memory for a function of the C interface. `memory_size` returns 0 bytes for invalid sizes.
pub fn allocate(
    sizes: Sizes,
    memory_size: extern "C" fn(i32, i32, i32, i32) -> usize,
) -> Result<Vec<f64>, InvalidSizes> {
    let count = |size: usize| i32::try_from(size).map_err(|_| InvalidSizes);
    let bytes = memory_size(count(sizes.inputs)?, count(sizes.forms)?, count(sizes.slacks)?, count(sizes.rows)?);
    // The elements are f64 for the alignment.
    if bytes == 0 { Err(InvalidSizes) } else { Ok(vec![0.0; bytes.div_ceil(size_of::<f64>())]) }
}

/// Gives problems of one size to the C interface.
pub struct ProblemLayout {
    sizes: Sizes,
    // The matrices in row-major order. A matrix with adjacent rows has this order already and needs no copy.
    hessian: Vec<f64>,
    forms: Vec<f64>,
}

impl ProblemLayout {
    /// The sizes must be in the range of the C interface.
    pub fn new(sizes: Sizes) -> Self {
        Self { sizes, hessian: vec![0.0; sizes.inputs * sizes.inputs], forms: vec![0.0; sizes.forms * sizes.inputs] }
    }

    pub fn sizes(&self) -> Sizes {
        self.sizes
    }

    /// Examines the sizes, and gives pointers to the data of the caller and of this object.
    pub fn convert_problem(&mut self, problem: &Problem) -> Result<ffi::Problem, WrongSize> {
        let Sizes { inputs, forms, slacks, rows } = self.sizes;
        require("hessian", problem.hessian.has_shape(Shape { rows: inputs, columns: inputs }))?;
        require("gradient", problem.gradient.len() == inputs)?;
        require("input_lower", problem.input_lower.len() == inputs)?;
        require("input_upper", problem.input_upper.len() == inputs)?;
        require("forms", problem.forms.has_shape(Shape { rows: forms, columns: inputs }))?;
        require("rows", problem.rows.len() == rows)?;

        Ok(ffi::Problem {
            input_count: inputs as i32,
            form_count: forms as i32,
            slack_count: slacks as i32,
            row_count: rows as i32,
            slack_weight: problem.slack_weight,
            hessian: self.hessian_by_rows(&problem.hessian).as_ptr(),
            gradient: problem.gradient.as_ptr(),
            input_lower: problem.input_lower.as_ptr(),
            input_upper: problem.input_upper.as_ptr(),
            forms: self.forms_by_rows(&problem.forms).as_ptr(),
            rows: problem.rows.as_ptr(),
        })
    }

    /// Examines the sizes, and gives pointers to the data of the caller.
    pub fn convert_solution(&self, solution: &Solution) -> Result<ffi::Solution, WrongSize> {
        self.require_solution_sizes(solution)?;
        Ok(ffi::Solution {
            inputs: solution.inputs.as_ptr(),
            slacks: solution.slacks.as_ptr(),
            multipliers: solution.multipliers.as_ptr(),
        })
    }

    /// Examines the sizes, and gives pointers to the data of the caller.
    pub fn convert_answer(&self, answer: &mut Answer) -> Result<ffi::Answer, WrongSize> {
        self.require_solution_sizes(&answer.as_solution())?;
        Ok(ffi::Answer {
            inputs: answer.inputs.as_mut_ptr(),
            slacks: answer.slacks.as_mut_ptr(),
            multipliers: answer.multipliers.as_mut_ptr(),
        })
    }

    fn require_solution_sizes(&self, solution: &Solution) -> Result<(), WrongSize> {
        let Sizes { inputs, slacks, rows, .. } = self.sizes;
        require("inputs", solution.inputs.len() == inputs)?;
        require("slacks", solution.slacks.len() == slacks)?;
        require("multipliers", solution.multipliers.len() == inputs + slacks + rows)
    }

    /// Copies only the lower triangle. The library does not read the other entries.
    fn hessian_by_rows<'a>(&'a mut self, hessian: &Matrix<'a>) -> &'a [f64] {
        if let Some(elements) = hessian.adjacent_rows() {
            return elements;
        }
        let inputs = self.sizes.inputs;
        for row in 0..inputs {
            for column in 0..=row {
                self.hessian[row * inputs + column] = hessian.at(row, column);
            }
        }
        &self.hessian
    }

    fn forms_by_rows<'a>(&'a mut self, forms: &Matrix<'a>) -> &'a [f64] {
        if let Some(elements) = forms.adjacent_rows() {
            return elements;
        }
        let inputs = self.sizes.inputs;
        for form in 0..self.sizes.forms {
            for input in 0..inputs {
                self.forms[form * inputs + input] = forms.at(form, input);
            }
        }
        &self.forms
    }
}

fn require(field: &'static str, has_correct_size: bool) -> Result<(), WrongSize> {
    if has_correct_size { Ok(()) } else { Err(WrongSize { field }) }
}
