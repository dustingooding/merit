//! The declarations of `merit.h`, which describes them.

use std::ffi::c_void;

use crate::problem::Row;

#[repr(C)]
pub struct Problem {
    pub input_count: i32,
    pub form_count: i32,
    pub slack_count: i32,
    pub row_count: i32,
    pub slack_weight: f64,
    pub hessian: *const f64,
    pub gradient: *const f64,
    pub input_lower: *const f64,
    pub input_upper: *const f64,
    pub forms: *const f64,
    pub rows: *const Row,
}

#[repr(C)]
pub struct Solution {
    pub inputs: *const f64,
    pub slacks: *const f64,
    pub multipliers: *const f64,
}

#[repr(C)]
pub struct Tolerances {
    pub limit_move: f64,
    pub distance: f64,
}

#[repr(C)]
#[derive(Default)]
pub struct Finding {
    pub residual_squared: f64,
    pub largest_move: f64,
    pub curvature: f64,
}

#[repr(C)]
pub struct Answer {
    pub inputs: *mut f64,
    pub slacks: *mut f64,
    pub multipliers: *mut f64,
}

#[repr(C)]
pub struct SolverLimits {
    pub max_iterations: i32,
    pub violation: f64,
}

// The status is an integer here, because a Rust enum with an unknown value is undefined behavior.
pub const INVALID_CALL: i32 = 0;
pub const ACCEPTED: i32 = 1;
pub const OUT_OF_TOLERANCE: i32 = 2;
pub const INVALID_DATA: i32 = 3;
pub const MISSING_LIMIT: i32 = 4;
pub const TOO_LARGE: i32 = 5;

pub const SOLVER_SOLVED: i32 = 1;
pub const SOLVER_ITERATION_LIMIT: i32 = 2;
pub const SOLVER_INFEASIBLE: i32 = 3;
pub const SOLVER_NOT_CONVEX: i32 = 4;
pub const SOLVER_INVALID_DATA: i32 = 5;
pub const SOLVER_TOO_LARGE: i32 = 6;

unsafe extern "C" {
    /// Examines its arguments, thus each call is safe.
    pub safe fn merit_memory_size(input_count: i32, form_count: i32, slack_count: i32, row_count: i32) -> usize;

    pub fn merit_verify(
        problem: *const Problem,
        solution: *const Solution,
        curvature_claim: f64,
        tolerances: *const Tolerances,
        memory: *mut c_void,
        memory_size: usize,
        finding: *mut Finding,
    ) -> i32;

    /// Examines its arguments, thus each call is safe.
    pub safe fn merit_solver_memory_size(input_count: i32, form_count: i32, slack_count: i32, row_count: i32) -> usize;

    pub fn merit_solve(
        problem: *const Problem,
        answer: *const Answer,
        limits: *const SolverLimits,
        memory: *mut c_void,
        memory_size: usize,
        iterations: *mut i32,
    ) -> i32;
}
