//! Shows that a solve and a check allocate no memory. This test has a file of its own, because it replaces the allocator.

use std::alloc::{GlobalAlloc, Layout, System};
use std::cell::Cell;

use merit::{Answer, Checker, Matrix, Problem, Row, Shape, Sizes, Solver, SolverLimits, Tolerances};

thread_local! {
    static ALLOCATIONS: Cell<usize> = const { Cell::new(0) };
}

struct CountingAllocator;

// SAFETY: each function gives its arguments to the system allocator without a change.
unsafe impl GlobalAlloc for CountingAllocator {
    unsafe fn alloc(&self, layout: Layout) -> *mut u8 {
        ALLOCATIONS.set(ALLOCATIONS.get() + 1);
        unsafe { System.alloc(layout) }
    }

    unsafe fn dealloc(&self, memory: *mut u8, layout: Layout) {
        unsafe { System.dealloc(memory, layout) }
    }
}

#[global_allocator]
static ALLOCATOR: CountingAllocator = CountingAllocator;

#[test]
fn a_solve_and_a_check_allocate_no_memory() {
    let shape = Shape { rows: 1, columns: 1 };
    // The order by columns makes the crate copy both matrices.
    let problem = Problem {
        slack_weight: 1.0,
        hessian: Matrix::by_columns(&[2.0], shape),
        gradient: &[-2.0],
        input_lower: &[-5.0],
        input_upper: &[5.0],
        forms: Matrix::by_columns(&[1.0], shape),
        rows: &[Row::new(1, 1.0).with_upper(3.0)],
        curvature_claim: 1.0,
    };
    let sizes = Sizes { inputs: 1, forms: 1, slacks: 0, rows: 1 };
    let limits = SolverLimits { max_iterations: 100, violation: 1e-10 };
    let tolerances = Tolerances { limit_move: 1e-9, distance: 1e-9 };
    let mut answer = Answer { inputs: &mut [0.0], slacks: &mut [], multipliers: &mut [0.0; 2] };

    let before_new = ALLOCATIONS.get();
    let mut solver = Solver::new(sizes).unwrap();
    let mut checker = Checker::new(sizes).unwrap();
    let before_calls = ALLOCATIONS.get();
    assert!(before_calls > before_new, "the test counts allocations");

    let all_accepted = (0..3).all(|_| {
        solver.solve(&problem, &mut answer, &limits).is_ok()
            && checker.verify(&problem, &answer.as_solution(), &tolerances).is_ok()
    });

    assert_eq!(ALLOCATIONS.get(), before_calls);
    assert!(all_accepted);
}
