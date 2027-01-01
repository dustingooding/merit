//! Tests of the solver from Rust: the answer, the start, the sizes and the failures.

mod common;

use common::{Example, FORMS, LARGEST_COUNT, SIZES, SQUARE};
use merit::{
    Answer, Checker, InvalidSizes, Matrix, Problem, Rejection, Shape, Sizes, Solved, Solver, SolverFailure,
    SolverLimits,
};

const LIMITS: SolverLimits = SolverLimits { max_iterations: 100, violation: 1e-10 };

/// The arrays for the solver. The multipliers are zero, so the start is cold. The solver must not read the others.
struct Arrays {
    inputs: [f64; 2],
    slacks: [f64; 1],
    multipliers: [f64; 5],
}

impl Arrays {
    fn new() -> Self {
        Self { inputs: [f64::NAN; 2], slacks: [f64::NAN], multipliers: [0.0; 5] }
    }

    fn answer(&mut self) -> Answer<'_> {
        Answer { inputs: &mut self.inputs, slacks: &mut self.slacks, multipliers: &mut self.multipliers }
    }

    fn assert_optimum(&self, example: &Example) {
        assert_near(&self.inputs, &example.inputs);
        assert_near(&self.slacks, &example.slacks);
        assert_near(&self.multipliers, &example.multipliers);
    }
}

fn assert_near(actual: &[f64], expected: &[f64]) {
    let is_near = actual.len() == expected.len() && actual.iter().zip(expected).all(|(a, b)| (a - b).abs() < 1e-12);
    assert!(is_near, "{actual:?} is not near {expected:?}");
}

fn solver() -> Solver {
    Solver::new(SIZES).expect("the sizes are valid")
}

fn failure(problem: &Problem, limits: &SolverLimits) -> SolverFailure {
    solver().solve(problem, &mut Arrays::new().answer(), limits).expect_err("the problem has no solution")
}

#[test]
fn finds_the_optimum_and_the_checker_accepts_it() {
    let example = Example::new();
    let mut arrays = Arrays::new();
    let mut answer = arrays.answer();

    let solved = solver().solve(&example.problem(), &mut answer, &LIMITS).expect("the example is solved");
    assert!(solved.iterations > 1, "a cold start needs more than one iteration");

    let mut checker = Checker::new(SIZES).unwrap();
    assert!(checker.verify(&example.problem(), &answer.as_solution(), &example.tolerances).is_ok());
    arrays.assert_optimum(&example);
}

#[test]
fn starts_from_the_multipliers_of_the_answer() {
    let example = Example::new();
    let mut arrays = Arrays::new();
    arrays.multipliers = example.multipliers;

    let solved = solver().solve(&example.problem(), &mut arrays.answer(), &LIMITS);

    assert_eq!(solved, Ok(Solved { iterations: 1 }));
    arrays.assert_optimum(&example);
}

#[test]
fn reads_the_matrices_in_the_stated_order() {
    let example = Example::new();
    let problem = example.problem();
    let transposed = Matrix::by_columns(&example.forms_by_rows, Shape { rows: 2, columns: 3 }).transposed();
    for problem in [
        Problem { hessian: Matrix::by_columns(&example.hessian_by_columns, SQUARE), ..problem },
        Problem { forms: Matrix::by_columns(&example.forms_by_columns, FORMS), ..problem },
        Problem { forms: transposed, ..problem },
    ] {
        let mut arrays = Arrays::new();
        assert!(solver().solve(&problem, &mut arrays.answer(), &LIMITS).is_ok());
        arrays.assert_optimum(&example);
    }
}

#[test]
fn names_the_part_with_the_wrong_size_and_does_not_write_the_answer() {
    let example = Example::new();
    let problem = example.problem();
    let mut solver = solver();

    let (mut inputs, mut slacks, mut multipliers) = ([7.0; 3], [7.0; 2], [7.0; 6]);
    let mut field_of = |problem: &Problem, [input_count, slack_count, multiplier_count]: [usize; 3]| {
        let mut answer = Answer {
            inputs: &mut inputs[..input_count],
            slacks: &mut slacks[..slack_count],
            multipliers: &mut multipliers[..multiplier_count],
        };
        match solver.solve(problem, &mut answer, &LIMITS) {
            Err(SolverFailure::WrongSize { field }) => field,
            other => panic!("expected a wrong size, got {other:?}"),
        }
    };

    assert_eq!(field_of(&Problem { gradient: &example.gradient[..1], ..problem }, [2, 1, 5]), "gradient");
    assert_eq!(field_of(&Problem { rows: &example.rows[..1], ..problem }, [2, 1, 5]), "rows");
    for wrong_count in [1, 3] {
        assert_eq!(field_of(&problem, [wrong_count, 1, 5]), "inputs");
    }
    for wrong_count in [0, 2] {
        assert_eq!(field_of(&problem, [2, wrong_count, 5]), "slacks");
    }
    for wrong_count in [4, 6] {
        assert_eq!(field_of(&problem, [2, 1, wrong_count]), "multipliers");
    }
    assert_eq!((inputs, slacks, multipliers), ([7.0; 3], [7.0; 2], [7.0; 6]));
}

#[test]
fn refuses_sizes_outside_the_range() {
    for wrong in [LARGEST_COUNT + 1, usize::MAX, 1 << 32] {
        assert_eq!(Solver::new(Sizes { rows: wrong, ..Sizes::default() }).err(), Some(InvalidSizes));
    }
}

#[test]
fn stops_at_the_iteration_limit_with_a_point_for_the_checker() {
    let example = Example::new();
    let mut arrays = Arrays::new();
    let mut answer = arrays.answer();

    let limits = SolverLimits { max_iterations: 1, ..LIMITS };
    let result = solver().solve(&example.problem(), &mut answer, &limits);
    assert_eq!(result, Err(SolverFailure::IterationLimit { iterations: 1 }));

    let mut checker = Checker::new(SIZES).unwrap();
    let result = checker.verify(&example.problem(), &answer.as_solution(), &example.tolerances);
    assert!(matches!(result, Err(Rejection::OutOfTolerance(_))), "{result:?}");
}

#[test]
fn accepts_the_largest_iteration_limit() {
    let limits = SolverLimits { max_iterations: u32::MAX, ..LIMITS };
    assert!(solver().solve(&Example::new().problem(), &mut Arrays::new().answer(), &limits).is_ok());
}

#[test]
fn finds_limits_that_contradict_each_other() {
    let mut example = Example::new();
    example.input_lower[0] = 1.5;
    assert_eq!(failure(&example.problem(), &LIMITS), SolverFailure::Infeasible { iterations: 0 });
}

#[test]
fn finds_a_row_that_the_input_limits_make_impossible() {
    let mut example = Example::new();
    // With both inputs at -5, the value of the row is -12.5.
    example.rows[0] = example.rows[0].with_upper(-13.0);
    let failure = failure(&example.problem(), &LIMITS);
    assert!(matches!(failure, SolverFailure::Infeasible { iterations: 1.. }), "{failure:?}");
}

#[test]
fn finds_a_hessian_that_is_not_positive_definite() {
    let mut example = Example::new();
    example.hessian_by_rows[0] = -2.0;
    assert_eq!(failure(&example.problem(), &LIMITS), SolverFailure::NotConvex);
}

#[test]
fn finds_invalid_data() {
    let mut example = Example::new();
    let negative_violation = SolverLimits { violation: -1.0, ..LIMITS };
    assert_eq!(failure(&example.problem(), &negative_violation), SolverFailure::InvalidData);

    example.gradient[0] = f64::NAN;
    assert_eq!(failure(&example.problem(), &LIMITS), SolverFailure::InvalidData);
}

#[test]
fn finds_values_that_are_too_large() {
    let mut example = Example::new();
    example.hessian_by_rows = [1e-6, 0.0, 0.0, 3.0];
    example.gradient[0] = 1e30;
    assert!(matches!(failure(&example.problem(), &LIMITS), SolverFailure::TooLarge { .. }));
}

#[test]
fn explains_each_failure() {
    let error: Box<dyn std::error::Error> = Box::new(SolverFailure::WrongSize { field: "gradient" });
    assert_eq!(error.to_string(), "the size of `gradient` does not agree with the sizes of the solver");
}
