/* Tests of the C interface of the checker and the solver from C: the layout of the structures, the result codes and the
 * memory of the caller. */

#include <math.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "merit/merit.h"

static int failures = 0;

static void check(bool condition, const char *behavior)
{
  if (!condition) {
    fprintf(stderr, "FAILED: %s\n", behavior);
    ++failures;
  }
}

enum { INPUTS = 2, FORMS = 2, SLACKS = 1, ROWS = 2, MULTIPLIERS = INPUTS + SLACKS + ROWS, GUARD = 64 };

/* A problem with a known optimum at u = (1, 2), s = 0.5. The first input and both rows are at their upper limits.
 * No row uses the second form. */
typedef struct {
  double hessian[INPUTS * INPUTS];
  double gradient[INPUTS];
  double input_lower[INPUTS];
  double input_upper[INPUTS];
  double forms[FORMS * INPUTS];
  merit_row rows[ROWS];
  double inputs[INPUTS];
  double slacks[SLACKS];
  double multipliers[MULTIPLIERS];
  double claim;
  merit_tolerances tolerances;
  merit_problem problem;
  merit_solution solution;
  merit_finding finding;
} example;

static void set_up(example *it)
{
  *it = (example){
    .hessian = { 2.0, NAN, 1.0, 3.0 },
    .gradient = { -6.0, -11.0 },
    .input_lower = { -5.0, -5.0 },
    .input_upper = { 1.0, 5.0 },
    .forms = { 1.0, 2.0, 3.0, 4.0 },
    .rows = { { 0, 2, MERIT_NO_INDEX, 1.0, 0.5, 0.0, -MERIT_INFINITE_LIMIT, 3.5 },
              { 1, MERIT_NO_INDEX, 0, 1.0, 0.0, -1.0, -4.0, 1.5 } },
    .inputs = { 1.0, 2.0 },
    .slacks = { 0.5 },
    .multipliers = { 0.5, 0.0, 0.0, 1.0, 3.0 },
    .claim = 1.0,
    .tolerances = { .move = 1e-9, .distance = 1e-9 },
  };
  it->problem = (merit_problem){
    .input_count = INPUTS,
    .form_count = FORMS,
    .slack_count = SLACKS,
    .row_count = ROWS,
    .slack_weight = 2.0,
    .hessian = it->hessian,
    .gradient = it->gradient,
    .input_lower = it->input_lower,
    .input_upper = it->input_upper,
    .forms = it->forms,
    .rows = it->rows,
  };
  it->solution = (merit_solution){ .inputs = it->inputs, .slacks = it->slacks, .multipliers = it->multipliers };
}

static size_t example_size(void) { return merit_memory_size(INPUTS, FORMS, SLACKS, ROWS); }

static merit_status verify(example *it)
{
  const size_t size = example_size();
  void *memory = malloc(size);
  const merit_status status =
    merit_verify(&it->problem, &it->solution, it->claim, &it->tolerances, memory, size, &it->finding);
  free(memory);
  return status;
}

static void test_optimum(void)
{
  example it;
  set_up(&it);
  check(verify(&it) == MERIT_ACCEPTED, "the optimum is accepted");
  check(it.finding.residual_squared >= 0.0 && it.finding.residual_squared < 1e-20, "its residual is almost zero");
  check(it.finding.largest_move >= 0.0 && it.finding.largest_move < 1e-13, "it moves no limit");
  check(it.finding.curvature > 0.999 && it.finding.curvature <= 1.0, "its curvature is almost the claim");
}

/* Each number that decides about the optimum gets a wrong value once. */
static void test_changed_numbers(void)
{
  example it;
  set_up(&it);
  double *const numbers[] = {
    &it.hessian[0], &it.hessian[2], &it.hessian[3], &it.gradient[0], &it.gradient[1], &it.input_upper[0],
    &it.forms[0], &it.forms[1], &it.problem.slack_weight, &it.rows[0].first_coefficient,
    &it.rows[0].second_coefficient, &it.rows[0].upper, &it.rows[1].first_coefficient, &it.rows[1].slack_coefficient,
    &it.rows[1].upper, &it.inputs[0], &it.inputs[1], &it.slacks[0], &it.multipliers[0], &it.multipliers[1],
    &it.multipliers[3], &it.multipliers[4],
  };
  for (size_t i = 0; i < sizeof numbers / sizeof numbers[0]; ++i) {
    const double right = *numbers[i];
    char behavior[64];
    snprintf(behavior, sizeof behavior, "a change of number %zu is found", i);
    *numbers[i] = right + 0.125;
    check(verify(&it) == MERIT_OUT_OF_TOLERANCE, behavior);
    *numbers[i] = right;
  }
  it.input_lower[1] = 2.25;
  check(verify(&it) == MERIT_OUT_OF_TOLERANCE && fabs(it.finding.largest_move - 0.25) < 1e-12,
        "the largest move shows a violated lower limit of an input");
  it.input_lower[1] = -5.0;
  it.rows[1].lower = 1.75;
  check(verify(&it) == MERIT_OUT_OF_TOLERANCE && fabs(it.finding.largest_move - 0.25) < 1e-12,
        "the largest move shows a violated lower limit of a row");
}

static void test_changed_indexes(void)
{
  example it;
  set_up(&it);
  it.rows[0].first = 1;
  check(verify(&it) == MERIT_OUT_OF_TOLERANCE, "a wrong first expression is found");
  it.rows[0].first = 0;
  it.rows[0].second = 1;
  check(verify(&it) == MERIT_OUT_OF_TOLERANCE, "a wrong second expression is found");
  it.rows[0].second = 2;
  it.rows[1].slack = MERIT_NO_INDEX;
  check(verify(&it) == MERIT_OUT_OF_TOLERANCE, "a slack that is absent is found");
  it.rows[1].slack = 1;
  check(verify(&it) == MERIT_INVALID_DATA, "an index past the last slack is invalid data");
}

static void test_tolerances(void)
{
  example it;
  set_up(&it);
  it.rows[1].upper += 1e-4;
  check(verify(&it) == MERIT_OUT_OF_TOLERANCE, "a moved limit is not within tight tolerances");
  it.tolerances = (merit_tolerances){ .move = 1e-9, .distance = 1e-3 };
  check(verify(&it) == MERIT_OUT_OF_TOLERANCE, "the tolerance of the distance does not permit a moved limit");
  it.tolerances = (merit_tolerances){ .move = 1e-3, .distance = 1e-9 };
  check(verify(&it) == MERIT_ACCEPTED, "the tolerance of the moves permits a moved limit");

  set_up(&it);
  it.gradient[0] += 1e-4;
  check(verify(&it) == MERIT_OUT_OF_TOLERANCE, "a residual is not within tight tolerances");
  it.tolerances = (merit_tolerances){ .move = 1e-3, .distance = 1e-9 };
  check(verify(&it) == MERIT_OUT_OF_TOLERANCE, "the tolerance of the moves does not permit a residual");
  it.tolerances = (merit_tolerances){ .move = 1e-9, .distance = 1e-3 };
  check(verify(&it) == MERIT_ACCEPTED, "the tolerance of the distance permits a residual");
  it.tolerances.move = NAN;
  check(verify(&it) == MERIT_OUT_OF_TOLERANCE, "a tolerance that is not a number accepts nothing");
}

static void test_rejected_data(void)
{
  example it;
  set_up(&it);
  it.gradient[1] = NAN;
  check(verify(&it) == MERIT_INVALID_DATA, "a gradient that is not a number is invalid data");
  set_up(&it);
  it.multipliers[4] = INFINITY;
  check(verify(&it) == MERIT_INVALID_DATA, "an infinite multiplier is invalid data");
  set_up(&it);
  it.multipliers[3] = -1.0;
  check(verify(&it) == MERIT_MISSING_LIMIT, "a multiplier at an infinite limit is found");
  set_up(&it);
  it.forms[0] = 1e29;
  it.inputs[0] = 1e29;
  check(verify(&it) == MERIT_TOO_LARGE, "a value that is too large is found");
}

static void test_invalid_calls(void)
{
  example it;
  set_up(&it);
  const size_t size = example_size();
  double *memory = malloc(size + sizeof(double));
  const merit_finding untouched = { 7.0, 8.0, 9.0 };
  it.finding = untouched;

#define CALL(problem, solution, claim, tolerances, memory, size, finding) \
  check(merit_verify(problem, solution, claim, tolerances, memory, size, finding) == MERIT_INVALID_CALL, \
        "invalid call: " #problem ", " #solution ", " #claim ", " #tolerances ", " #memory ", " #size ", " #finding)

  CALL(NULL, &it.solution, 1.0, &it.tolerances, memory, size, &it.finding);
  CALL(&it.problem, NULL, 1.0, &it.tolerances, memory, size, &it.finding);
  CALL(&it.problem, &it.solution, 1.0, NULL, memory, size, &it.finding);
  CALL(&it.problem, &it.solution, 1.0, &it.tolerances, NULL, size, &it.finding);
  CALL(&it.problem, &it.solution, 1.0, &it.tolerances, memory, size, NULL);
  CALL(&it.problem, &it.solution, NAN, &it.tolerances, memory, size, &it.finding);
  CALL(&it.problem, &it.solution, INFINITY, &it.tolerances, memory, size, &it.finding);
  CALL(&it.problem, &it.solution, -1e31, &it.tolerances, memory, size, &it.finding);
  CALL(&it.problem, &it.solution, 1.0, &it.tolerances, memory, size - 1, &it.finding);
  CALL(&it.problem, &it.solution, 1.0, &it.tolerances, (char *)memory + 1, size, &it.finding);
#undef CALL

  const void **const pointers[] = {
    (const void **)&it.problem.hessian,     (const void **)&it.problem.gradient, (const void **)&it.problem.input_lower,
    (const void **)&it.problem.input_upper, (const void **)&it.problem.forms,    (const void **)&it.problem.rows,
    (const void **)&it.solution.inputs,     (const void **)&it.solution.slacks,
    (const void **)&it.solution.multipliers,
  };
  for (size_t i = 0; i < sizeof pointers / sizeof pointers[0]; ++i) {
    const void *const right = *pointers[i];
    *pointers[i] = NULL;
    check(verify(&it) == MERIT_INVALID_CALL, "a missing array is an invalid call");
    *pointers[i] = right;
  }

  int32_t *const counts[] = { &it.problem.input_count, &it.problem.form_count, &it.problem.slack_count,
                              &it.problem.row_count };
  const int32_t wrong_counts[] = { -1, INT32_MIN, MERIT_LARGEST_COUNT + 1, INT32_MAX };
  for (size_t i = 0; i < sizeof counts / sizeof counts[0]; ++i) {
    const int32_t right = *counts[i];
    for (size_t j = 0; j < sizeof wrong_counts / sizeof wrong_counts[0]; ++j) {
      *counts[i] = wrong_counts[j];
      check(verify(&it) == MERIT_INVALID_CALL, "a count outside the range is an invalid call");
      check(merit_memory_size(it.problem.input_count, it.problem.form_count, it.problem.slack_count,
                              it.problem.row_count) == 0,
            "a count outside the range has no memory size");
    }
    *counts[i] = right;
  }
  check(memcmp(&it.finding, &untouched, sizeof untouched) == 0, "an invalid call does not write the finding");
  free(memory);
}

static void test_memory(void)
{
  example it;
  set_up(&it);
  const size_t size = example_size();
  check(merit_memory_size(MERIT_LARGEST_COUNT, MERIT_LARGEST_COUNT, MERIT_LARGEST_COUNT, MERIT_LARGEST_COUNT)
          > (size_t)3 * 8 * MERIT_LARGEST_COUNT * MERIT_LARGEST_COUNT,
        "the memory size of the largest problem does not overflow");

  unsigned char *memory = malloc(size + 2 * GUARD);
  memset(memory, 0xA5, size + 2 * GUARD);
  check(merit_verify(&it.problem, &it.solution, it.claim, &it.tolerances, memory + GUARD, size, &it.finding)
          == MERIT_ACCEPTED,
        "the content of the memory before the call has no effect");
  bool intact = true;
  for (size_t i = 0; i < GUARD; ++i) { intact = intact && memory[i] == 0xA5 && memory[GUARD + size + i] == 0xA5; }
  check(intact, "the check writes only the memory that it asks for");
  free(memory);
}

static void test_problem_without_rows(void)
{
  const double hessian = 2.0, gradient = -2.0, lower = -5.0, upper = 5.0, input = 1.0, multiplier = 0.0;
  const merit_problem problem = { 1, 0, 0, 0, 1.0, &hessian, &gradient, &lower, &upper, NULL, NULL };
  const merit_solution solution = { &input, NULL, &multiplier };
  const merit_tolerances tolerances = { 1e-9, 1e-9 };
  merit_finding finding;
  const size_t size = merit_memory_size(1, 0, 0, 0);
  void *memory = malloc(size);
  check(merit_verify(&problem, &solution, 1.0, &tolerances, memory, size, &finding) == MERIT_ACCEPTED,
        "an array without elements can be NULL");
  free(memory);
}

static size_t example_solver_size(void) { return merit_solver_memory_size(INPUTS, FORMS, SLACKS, ROWS); }

typedef struct {
  double inputs[INPUTS];
  double slacks[SLACKS];
  double multipliers[MULTIPLIERS];
  merit_answer arrays;
  merit_solver_limits limits;
  int32_t iterations;
} solving;

/* A cold start. The inputs and the slacks are not numbers, because the solver must not read them. */
static void set_up_solving(solving *run)
{
  *run = (solving){
    .inputs = { NAN, NAN },
    .slacks = { NAN },
    .limits = { .max_iterations = 100, .violation = 1e-10 },
  };
  run->arrays = (merit_answer){ .inputs = run->inputs, .slacks = run->slacks, .multipliers = run->multipliers };
}

/* The memory contains only values that are not numbers, so the solver must write each value before it reads it. */
static merit_solver_status solve(const merit_problem *problem, solving *run)
{
  const size_t size = example_solver_size();
  void *memory = malloc(size);
  memset(memory, 0xFF, size);
  const merit_solver_status status =
    merit_solve(problem, &run->arrays, &run->limits, memory, size, &run->iterations);
  free(memory);
  return status;
}

static merit_status verify_answer(example *it, const solving *run)
{
  it->solution =
    (merit_solution){ .inputs = run->inputs, .slacks = run->slacks, .multipliers = run->multipliers };
  return verify(it);
}

static bool are_near(const double *left, const double *right, size_t count)
{
  bool near = true;
  for (size_t i = 0; i < count; ++i) { near = near && fabs(left[i] - right[i]) < 1e-12; }
  return near;
}

static bool are_zero(const solving *run)
{
  const double zeros[MULTIPLIERS] = { 0.0 };
  return are_near(run->inputs, zeros, INPUTS) && are_near(run->slacks, zeros, SLACKS)
         && are_near(run->multipliers, zeros, MULTIPLIERS);
}

static void test_solve_then_verify(void)
{
  example it;
  solving run;
  set_up(&it);
  set_up_solving(&run);
  check(solve(&it.problem, &run) == MERIT_SOLVER_SOLVED, "the example is solved");
  check(run.iterations > 1, "a cold start needs more than one iteration");
  check(are_near(run.inputs, it.inputs, INPUTS), "the inputs are the known ones");
  check(are_near(run.slacks, it.slacks, SLACKS), "the slacks are the known ones");
  check(are_near(run.multipliers, it.multipliers, MULTIPLIERS), "the multipliers are the known ones");
  check(verify_answer(&it, &run) == MERIT_ACCEPTED, "the checker accepts the answer of the solver");

  check(solve(&it.problem, &run) == MERIT_SOLVER_SOLVED && run.iterations == 1,
        "a start at the solution needs one iteration");
  run.inputs[0] = NAN;
  run.slacks[0] = INFINITY;
  check(solve(&it.problem, &run) == MERIT_SOLVER_SOLVED && run.iterations == 1,
        "the inputs and the slacks are not a part of the start");
  run.multipliers[4] = NAN;
  check(solve(&it.problem, &run) == MERIT_SOLVER_SOLVED && run.iterations > 1,
        "a start that is not a number is a cold start");
  check(verify_answer(&it, &run) == MERIT_ACCEPTED, "the checker accepts the answer after an invalid start");
}

/* The checker finds a number that the solver did not get. */
static void test_solve_changed_numbers(void)
{
  example it;
  set_up(&it);
  double *const numbers[] = {
    &it.hessian[0], &it.hessian[2], &it.hessian[3], &it.gradient[0], &it.gradient[1], &it.input_upper[0],
    &it.forms[0], &it.forms[1], &it.problem.slack_weight, &it.rows[0].first_coefficient,
    &it.rows[0].second_coefficient, &it.rows[0].upper, &it.rows[1].first_coefficient, &it.rows[1].slack_coefficient,
    &it.rows[1].upper,
  };
  for (size_t i = 0; i < sizeof numbers / sizeof numbers[0]; ++i) {
    const double original = *numbers[i];
    char behavior[64];
    snprintf(behavior, sizeof behavior, "the solver uses number %zu", i);
    solving run;
    set_up_solving(&run);
    *numbers[i] = original + 0.125;
    check(solve(&it.problem, &run) == MERIT_SOLVER_SOLVED && verify_answer(&it, &run) == MERIT_ACCEPTED, behavior);
    *numbers[i] = original;
  }
  solving run;
  set_up_solving(&run);
  it.input_lower[1] = 2.25;
  check(solve(&it.problem, &run) == MERIT_SOLVER_SOLVED && fabs(run.inputs[1] - 2.25) < 1e-12,
        "the solver uses the lower limit of an input");
  it.input_lower[1] = -5.0;
  it.rows[1].lower = 1.5;
  it.rows[1].upper = MERIT_INFINITE_LIMIT;
  it.gradient[1] = 11.0;
  check(solve(&it.problem, &run) == MERIT_SOLVER_SOLVED && fabs(run.inputs[1] - run.slacks[0] - 1.5) < 1e-12,
        "the solver uses the lower limit of a row");
}

static void test_solver_limits(void)
{
  example it;
  solving run;
  set_up(&it);
  set_up_solving(&run);
  run.limits.max_iterations = 1;
  check(solve(&it.problem, &run) == MERIT_SOLVER_ITERATION_LIMIT && run.iterations == 1,
        "the solver stops at the iteration limit");
  check(verify_answer(&it, &run) == MERIT_OUT_OF_TOLERANCE, "the checker rejects a point at the iteration limit");

  set_up_solving(&run);
  run.limits.violation = 1e3;
  check(solve(&it.problem, &run) == MERIT_SOLVER_SOLVED && run.iterations == 1,
        "the solver leaves a permitted violation");

  const merit_solver_limits wrong_limits[] = { { -1, 1e-10 }, { INT32_MIN, 1e-10 }, { 100, -1e-10 }, { 100, NAN },
                                               { 100, INFINITY } };
  for (size_t i = 0; i < sizeof wrong_limits / sizeof wrong_limits[0]; ++i) {
    set_up_solving(&run);
    run.limits = wrong_limits[i];
    check(solve(&it.problem, &run) == MERIT_SOLVER_INVALID_DATA && run.iterations == 0,
          "a wrong limit of the solver is invalid data");
    check(are_zero(&run), "the answer is zero after invalid data");
  }
}

static void test_unsolvable_problems(void)
{
  example it;
  solving run;
  set_up(&it);
  set_up_solving(&run);
  it.input_lower[0] = 1.5;
  check(solve(&it.problem, &run) == MERIT_SOLVER_INFEASIBLE, "contradicting limits are infeasible");
  check(verify_answer(&it, &run) == MERIT_OUT_OF_TOLERANCE, "the checker rejects the answer of an infeasible problem");
  set_up(&it);
  it.hessian[0] = -2.0;
  check(solve(&it.problem, &run) == MERIT_SOLVER_NOT_CONVEX, "a Hessian that is not positive definite is found");
  check(are_zero(&run), "the answer is zero without a convex problem");
  set_up(&it);
  it.problem.slack_weight = 0.0;
  check(solve(&it.problem, &run) == MERIT_SOLVER_NOT_CONVEX, "a slack weight of zero is not convex");
  set_up(&it);
  it.gradient[1] = NAN;
  check(solve(&it.problem, &run) == MERIT_SOLVER_INVALID_DATA, "a gradient that is not a number is invalid data");
  set_up(&it);
  it.rows[1].slack = 1;
  check(solve(&it.problem, &run) == MERIT_SOLVER_INVALID_DATA, "a wrong index is invalid data");
  set_up(&it);
  it.hessian[0] = 1e-6;
  it.hessian[2] = 0.0;
  it.gradient[0] = 1e30;
  check(solve(&it.problem, &run) == MERIT_SOLVER_TOO_LARGE, "a value that is too large is found");
}

static void test_invalid_solver_calls(void)
{
  example it;
  solving run;
  set_up(&it);
  set_up_solving(&run);
  for (size_t i = 0; i < MULTIPLIERS; ++i) { run.multipliers[i] = 7.0; }
  run.inputs[0] = run.inputs[1] = run.slacks[0] = 7.0;
  run.iterations = 7;
  const size_t size = example_solver_size();
  double *memory = malloc(size + sizeof(double));

#define CALL(problem, answer, limits, memory, size, iterations) \
  check(merit_solve(problem, answer, limits, memory, size, iterations) == MERIT_SOLVER_INVALID_CALL, \
        "invalid call: " #problem ", " #answer ", " #limits ", " #memory ", " #size ", " #iterations)

  CALL(NULL, &run.arrays, &run.limits, memory, size, &run.iterations);
  CALL(&it.problem, NULL, &run.limits, memory, size, &run.iterations);
  CALL(&it.problem, &run.arrays, NULL, memory, size, &run.iterations);
  CALL(&it.problem, &run.arrays, &run.limits, NULL, size, &run.iterations);
  CALL(&it.problem, &run.arrays, &run.limits, memory, size, NULL);
  CALL(&it.problem, &run.arrays, &run.limits, memory, size - 1, &run.iterations);
  CALL(&it.problem, &run.arrays, &run.limits, (char *)memory + 1, size, &run.iterations);
#undef CALL
  free(memory);

  const void **const problem_arrays[] = {
    (const void **)&it.problem.hessian,     (const void **)&it.problem.gradient, (const void **)&it.problem.input_lower,
    (const void **)&it.problem.input_upper, (const void **)&it.problem.forms,    (const void **)&it.problem.rows,
  };
  for (size_t i = 0; i < sizeof problem_arrays / sizeof problem_arrays[0]; ++i) {
    const void *const right = *problem_arrays[i];
    *problem_arrays[i] = NULL;
    check(solve(&it.problem, &run) == MERIT_SOLVER_INVALID_CALL, "the solver finds a missing array of the problem");
    *problem_arrays[i] = right;
  }
  double **const answer_arrays[] = { &run.arrays.inputs, &run.arrays.slacks, &run.arrays.multipliers };
  for (size_t i = 0; i < sizeof answer_arrays / sizeof answer_arrays[0]; ++i) {
    double *const right = *answer_arrays[i];
    *answer_arrays[i] = NULL;
    check(solve(&it.problem, &run) == MERIT_SOLVER_INVALID_CALL, "the solver finds a missing array of the answer");
    *answer_arrays[i] = right;
  }

  int32_t *const counts[] = { &it.problem.input_count, &it.problem.form_count, &it.problem.slack_count,
                              &it.problem.row_count };
  const int32_t wrong_counts[] = { -1, INT32_MIN, MERIT_LARGEST_COUNT + 1, INT32_MAX };
  for (size_t i = 0; i < sizeof counts / sizeof counts[0]; ++i) {
    const int32_t right = *counts[i];
    for (size_t j = 0; j < sizeof wrong_counts / sizeof wrong_counts[0]; ++j) {
      *counts[i] = wrong_counts[j];
      check(solve(&it.problem, &run) == MERIT_SOLVER_INVALID_CALL, "the solver finds a count outside the range");
      check(merit_solver_memory_size(it.problem.input_count, it.problem.form_count, it.problem.slack_count,
                                     it.problem.row_count) == 0,
            "a count outside the range has no memory size for the solver");
    }
    *counts[i] = right;
  }

  bool intact = run.iterations == 7 && run.inputs[0] == 7.0 && run.inputs[1] == 7.0 && run.slacks[0] == 7.0;
  for (size_t i = 0; i < MULTIPLIERS; ++i) { intact = intact && run.multipliers[i] == 7.0; }
  check(intact, "an invalid call does not write the answer");
}

static void test_solver_memory(void)
{
  example it;
  solving run;
  set_up(&it);
  set_up_solving(&run);
  check(merit_solver_memory_size(MERIT_LARGEST_COUNT, MERIT_LARGEST_COUNT, MERIT_LARGEST_COUNT, MERIT_LARGEST_COUNT)
          > (size_t)4 * 8 * MERIT_LARGEST_COUNT * MERIT_LARGEST_COUNT,
        "the memory size of the solver for the largest problem does not overflow");

  const size_t size = example_solver_size();
  unsigned char *memory = malloc(size + 2 * GUARD);
  memset(memory, 0xA5, size + 2 * GUARD);
  check(merit_solve(&it.problem, &run.arrays, &run.limits, memory + GUARD, size, &run.iterations)
          == MERIT_SOLVER_SOLVED,
        "the content of the memory before the call has no effect on the solver");
  bool intact = true;
  for (size_t i = 0; i < GUARD; ++i) { intact = intact && memory[i] == 0xA5 && memory[GUARD + size + i] == 0xA5; }
  check(intact, "the solver writes only the memory that it asks for");
  free(memory);
}

static void test_solve_without_rows(void)
{
  const double hessian = 2.0, gradient = -2.0, lower = -5.0, upper = 5.0;
  const merit_problem problem = { 1, 0, 0, 0, 1.0, &hessian, &gradient, &lower, &upper, NULL, NULL };
  double input = 0.0, multiplier = 0.0;
  const merit_answer answer = { &input, NULL, &multiplier };
  const merit_solver_limits limits = { 10, 1e-10 };
  int32_t iterations = 0;
  const size_t size = merit_solver_memory_size(1, 0, 0, 0);
  void *memory = malloc(size);
  check(merit_solve(&problem, &answer, &limits, memory, size, &iterations) == MERIT_SOLVER_SOLVED
          && fabs(input - 1.0) < 1e-12,
        "the solver needs no array without elements");
  free(memory);
}

int main(void)
{
  test_optimum();
  test_changed_numbers();
  test_changed_indexes();
  test_tolerances();
  test_rejected_data();
  test_invalid_calls();
  test_memory();
  test_problem_without_rows();
  test_solve_then_verify();
  test_solve_changed_numbers();
  test_solver_limits();
  test_unsolvable_problems();
  test_invalid_solver_calls();
  test_solver_memory();
  test_solve_without_rows();
  if (failures == 0) { puts("All checks passed"); }
  return failures == 0 ? EXIT_SUCCESS : EXIT_FAILURE;
}
