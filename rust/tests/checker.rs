//! Tests of the Rust interface: the order of the matrices, the sizes and the results.

use merit::{Checker, Finding, InvalidSizes, Matrix, Problem, Rejection, Row, Shape, Sizes, Solution, Tolerances};

const SIZES: Sizes = Sizes { inputs: 2, forms: 3, slacks: 1, rows: 2 };
const SQUARE: Shape = Shape { rows: 2, columns: 2 };
const FORMS: Shape = Shape { rows: 3, columns: 2 };
const LARGEST_COUNT: usize = 65_536;

/// A problem with a known optimum at u = (1, 2), s = 0.5. The first input and both rows are at their upper limits. The
/// rows use only the first form. The entry of the Hessian above the diagonal is not a number.
struct Example {
    hessian_by_rows: [f64; 4],
    hessian_by_columns: [f64; 4],
    gradient: [f64; 2],
    input_lower: [f64; 2],
    input_upper: [f64; 2],
    forms_by_rows: [f64; 6],
    forms_by_columns: [f64; 6],
    rows: [Row; 2],
    inputs: [f64; 2],
    slacks: [f64; 1],
    multipliers: [f64; 5],
    tolerances: Tolerances,
}

impl Example {
    fn new() -> Self {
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

    fn problem(&self) -> Problem<'_> {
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

    fn solution(&self) -> Solution<'_> {
        Solution { inputs: &self.inputs, slacks: &self.slacks, multipliers: &self.multipliers }
    }

    fn verify(&self) -> Result<Finding, Rejection> {
        self.verify_problem(&self.problem())
    }

    fn verify_problem(&self, problem: &Problem) -> Result<Finding, Rejection> {
        checker().verify(problem, &self.solution(), &self.tolerances)
    }

    fn verify_solution(&self, solution: &Solution) -> Result<Finding, Rejection> {
        checker().verify(&self.problem(), solution, &self.tolerances)
    }
}

fn checker() -> Checker {
    Checker::new(SIZES).expect("the sizes are valid")
}

fn out_of_tolerance(result: Result<Finding, Rejection>) -> Finding {
    match result {
        Err(Rejection::OutOfTolerance(finding)) => finding,
        other => panic!("expected a solution out of tolerance, got {other:?}"),
    }
}

#[test]
fn accepts_the_optimum() {
    let finding = Example::new().verify().expect("the optimum is accepted");

    assert!(finding.residual_squared < 1e-20);
    assert!(finding.largest_move < 1e-13);
    assert!(finding.curvature > 0.999 && finding.curvature <= 1.0);
}

#[test]
fn accepts_a_problem_without_forms_slacks_and_rows() {
    let problem = Problem {
        slack_weight: 1.0,
        hessian: Matrix::by_rows(&[2.0], Shape { rows: 1, columns: 1 }),
        gradient: &[-2.0],
        input_lower: &[-5.0],
        input_upper: &[5.0],
        forms: Matrix::EMPTY,
        rows: &[],
        curvature_claim: 1.0,
    };
    let solution = Solution { inputs: &[1.0], slacks: &[], multipliers: &[0.0] };
    let mut checker = Checker::new(Sizes { inputs: 1, ..Sizes::default() }).unwrap();

    assert!(checker.verify(&problem, &solution, &Tolerances { limit_move: 1e-9, distance: 1e-9 }).is_ok());
}

#[test]
fn reads_the_hessian_in_the_stated_order() {
    let example = Example::new();
    let with_hessian = |hessian| Problem { hessian, ..example.problem() };

    let by_columns = with_hessian(Matrix::by_columns(&example.hessian_by_columns, SQUARE));
    assert!(example.verify_problem(&by_columns).is_ok());

    let wrong_order = with_hessian(Matrix::by_rows(&example.hessian_by_columns, SQUARE));
    assert_eq!(example.verify_problem(&wrong_order), Err(Rejection::InvalidData));
}

#[test]
fn reads_the_forms_in_the_stated_order() {
    let example = Example::new();
    let with_forms = |forms| Problem { forms, ..example.problem() };

    let by_columns = with_forms(Matrix::by_columns(&example.forms_by_columns, FORMS));
    assert!(example.verify_problem(&by_columns).is_ok());

    let wrong_order = with_forms(Matrix::by_rows(&example.forms_by_columns, FORMS));
    out_of_tolerance(example.verify_problem(&wrong_order));
}

#[test]
fn accepts_transposed_forms() {
    let example = Example::new();
    // One form in each column of a matrix by columns: the same memory as one form in each row of a matrix by rows.
    let one_form_per_column = Matrix::by_columns(&example.forms_by_rows, Shape { rows: 2, columns: 3 });

    let exchanged = Problem { forms: one_form_per_column, ..example.problem() };
    assert_eq!(example.verify_problem(&exchanged), Err(Rejection::WrongSize { field: "forms" }));

    let transposed = Problem { forms: one_form_per_column.transposed(), ..example.problem() };
    assert!(example.verify_problem(&transposed).is_ok());
}

#[test]
fn names_the_part_of_the_problem_with_the_wrong_size() {
    let example = Example::new();
    let problem = example.problem();
    let short = &[0.0];
    let hessian = |elements, shape| Matrix::by_rows(elements, shape);

    for (field, wrong) in [
        ("gradient", Problem { gradient: short, ..problem }),
        ("input_lower", Problem { input_lower: short, ..problem }),
        ("input_upper", Problem { input_upper: short, ..problem }),
        ("rows", Problem { rows: &example.rows[..1], ..problem }),
        ("forms", Problem { forms: Matrix::EMPTY, ..problem }),
        ("hessian", Problem { hessian: hessian(&example.hessian_by_rows[..3], SQUARE), ..problem }),
        ("hessian", Problem { hessian: hessian(&example.hessian_by_rows, Shape { rows: 1, columns: 4 }), ..problem }),
    ] {
        assert_eq!(example.verify_problem(&wrong), Err(Rejection::WrongSize { field }));
    }
}

#[test]
fn names_the_part_of_the_solution_with_the_wrong_size() {
    let example = Example::new();
    let solution = example.solution();

    for (field, wrong) in [
        ("inputs", Solution { inputs: &example.inputs[..1], ..solution }),
        ("slacks", Solution { slacks: &[], ..solution }),
        ("multipliers", Solution { multipliers: &example.multipliers[..4], ..solution }),
    ] {
        assert_eq!(example.verify_solution(&wrong), Err(Rejection::WrongSize { field }));
    }
}

#[test]
fn refuses_sizes_outside_the_range() {
    for wrong in [LARGEST_COUNT + 1, usize::MAX, 1 << 32] {
        let sizes = Sizes { rows: wrong, ..Sizes::default() };
        assert_eq!(Checker::new(sizes).err(), Some(InvalidSizes));
    }
    assert!(Checker::new(Sizes { rows: LARGEST_COUNT, ..Sizes::default() }).is_ok());
}

#[test]
fn rejects_a_moved_limit_outside_the_tolerance() {
    let mut example = Example::new();
    example.rows[1] = example.rows[1].with_upper(1.5 + 1e-4);

    let finding = out_of_tolerance(example.verify());
    assert!(finding.largest_move > 0.99e-4 && finding.largest_move < 1.01e-4);

    example.tolerances = Tolerances { limit_move: 1e-3, distance: 1e-9 };
    assert!(example.verify().is_ok());
}

#[test]
fn rejects_a_distance_outside_the_tolerance() {
    let mut example = Example::new();
    example.gradient[0] += 1e-4;

    let finding = out_of_tolerance(example.verify());
    assert!(finding.distance() > 0.99e-4 && finding.distance() < 1.01e-4);

    example.tolerances = Tolerances { limit_move: 1e-9, distance: 1e-3 };
    assert!(example.verify().is_ok());
}

#[test]
fn rejects_invalid_data() {
    let mut example = Example::new();
    example.gradient[0] = f64::NAN;
    assert_eq!(example.verify(), Err(Rejection::InvalidData));
}

#[test]
fn rejects_an_index_that_does_not_exist() {
    // 2^32 - 1 and 2^32 become -1 and 0 if a conversion to 32 bits drops the upper bits.
    for index in [5, (1 << 32) - 1, 1 << 32, usize::MAX] {
        for row in
            [Row::new(index, 1.0), Row::new(0, 1.0).with_second(index, 0.0), Row::new(0, 1.0).with_slack(index, 0.0)]
        {
            let mut example = Example::new();
            example.rows[0] = row;
            assert_eq!(example.verify(), Err(Rejection::InvalidData), "{row:?}");
        }
    }
}

#[test]
fn rejects_a_multiplier_of_a_missing_limit() {
    let mut example = Example::new();
    example.multipliers[3] = -1.0;
    assert_eq!(example.verify(), Err(Rejection::MissingLimit));
}

#[test]
fn rejects_values_that_are_too_large() {
    let mut example = Example::new();
    example.forms_by_rows[0] = 1e29;
    example.inputs[0] = 1e29;
    assert_eq!(example.verify(), Err(Rejection::TooLarge));
}

#[test]
fn rejects_a_curvature_claim_that_is_not_a_number() {
    let example = Example::new();
    let problem = Problem { curvature_claim: f64::NAN, ..example.problem() };
    assert_eq!(example.verify_problem(&problem), Err(Rejection::InvalidCurvatureClaim));
}

#[test]
fn has_an_infinite_distance_without_a_positive_curvature() {
    let finding = Finding { residual_squared: 0.0, largest_move: 0.0, curvature: -1.0 };
    assert_eq!(finding.distance(), f64::INFINITY);
}

#[test]
fn moves_to_a_different_thread() {
    let mut checker = checker();
    let accepted = std::thread::spawn(move || {
        let example = Example::new();
        checker.verify(&example.problem(), &example.solution(), &example.tolerances).is_ok()
    });
    assert!(accepted.join().unwrap());
}

#[test]
fn explains_each_rejection() {
    let error: Box<dyn std::error::Error> = Box::new(Rejection::WrongSize { field: "gradient" });
    assert_eq!(error.to_string(), "the size of `gradient` does not agree with the sizes of the checker");
}
