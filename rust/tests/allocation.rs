//! Shows that a check allocates no memory. This test has a file of its own, because it replaces the allocator.

use std::alloc::{GlobalAlloc, Layout, System};
use std::cell::Cell;

use merit::{Checker, Matrix, Problem, Row, Shape, Sizes, Solution, Tolerances};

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
fn a_check_allocates_no_memory() {
    let shape = Shape { rows: 1, columns: 1 };
    // The order by columns makes the checker copy both matrices.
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
    let solution = Solution { inputs: &[1.0], slacks: &[], multipliers: &[0.0, 0.0] };
    let tolerances = Tolerances { limit_move: 1e-9, distance: 1e-9 };

    let before_new = ALLOCATIONS.get();
    let mut checker = Checker::new(Sizes { inputs: 1, forms: 1, slacks: 0, rows: 1 }).unwrap();
    let before_verify = ALLOCATIONS.get();
    assert!(before_verify > before_new, "the test counts allocations");

    let all_accepted = (0..3).all(|_| checker.verify(&problem, &solution, &tolerances).is_ok());

    assert_eq!(ALLOCATIONS.get(), before_verify);
    assert!(all_accepted);
}
