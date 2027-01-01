// Tests of the C++ interface of the checker and the solver: the order of the matrices, the sizes, the results and the
// memory.

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdlib>
#include <iostream>
#include <limits>
#include <new>
#include <span>
#include <stdexcept>
#include <string_view>
#include <type_traits>
#include <utility>
#include <vector>

#include "merit/merit.hpp"

// A program can have a merit.hpp or a merit.h of its own.
#if __has_include("merit.hpp") or __has_include("merit.h")
#error "The headers of merit must be in the directory merit/ only"
#endif

namespace {
int failures = 0;
int allocations = 0;

void check(bool condition, std::string_view behavior)
{
  if (not condition) {
    std::cerr << "FAILED: " << behavior << '\n';
    ++failures;
  }
}
}// namespace

auto operator new(std::size_t size) -> void*
{
  ++allocations;
  if (void* memory = std::malloc(size == 0 ? 1 : size)) { return memory; }
  throw std::bad_alloc{};
}
void operator delete(void* memory) noexcept { std::free(memory); }
void operator delete(void* memory, std::size_t) noexcept { std::free(memory); }

namespace {

constexpr double not_a_number = std::numeric_limits<double>::quiet_NaN();
constexpr merit::Sizes sizes{ .inputs = 2, .forms = 3, .slacks = 1, .rows = 2 };
constexpr merit::Shape square{ .rows = 2, .columns = 2 };

// The caller must state the order of a matrix, and cannot forget the Hessian.
static_assert(not std::is_default_constructible_v<merit::Matrix>);
static_assert(not std::is_constructible_v<merit::Matrix, std::span<const double>>);
static_assert(not std::is_constructible_v<merit::Matrix, std::span<const double>, merit::Shape>);
static_assert(not std::is_convertible_v<std::vector<double>, merit::Matrix>);
static_assert(not std::is_convertible_v<merit::Status, bool>);
static_assert(merit::Row{}.second == merit::no_index and merit::Row{}.slack == merit::no_index);
static_assert(noexcept(
  std::declval<merit::Checker&>().verify(std::declval<merit::Problem>(), std::declval<merit::Solution>(), {})));

static_assert(not std::is_convertible_v<merit::SolverStatus, bool>);
static_assert(
  noexcept(std::declval<merit::Solver&>().solve(std::declval<merit::Problem>(), std::declval<merit::Answer>(), {})));
// The data of a solution can be constant, but the solver writes its answer.
static_assert(std::is_convertible_v<merit::Answer, merit::Solution>);
static_assert(not std::is_convertible_v<merit::Solution, merit::Answer>);

// A problem with a known optimum at u = (1, 2), s = 0.5. The first input and both rows are at their upper limits. The
// rows use only the first form. The entry of the Hessian above the diagonal is not a number.
struct Example
{
  std::array<double, 4> hessian_by_rows{ 2.0, not_a_number, 1.0, 3.0 };
  std::array<double, 4> hessian_by_columns{ 2.0, 1.0, not_a_number, 3.0 };
  std::array<double, 2> gradient{ -6.0, -11.0 };
  std::array<double, 2> input_lower{ -5.0, -5.0 };
  std::array<double, 2> input_upper{ 1.0, 5.0 };
  std::array<double, 6> forms_by_rows{ 1.0, 2.0, 3.0, 4.0, 5.0, 6.0 };
  std::array<double, 6> forms_by_columns{ 1.0, 3.0, 5.0, 2.0, 4.0, 6.0 };
  std::array<merit::Row, 2> rows{
    merit::Row{ .first = 0, .first_coefficient = 1.0, .second = 2, .second_coefficient = 0.5, .upper = 3.5 },
    merit::Row{
      .first = 1, .first_coefficient = 1.0, .slack = 0, .slack_coefficient = -1.0, .lower = -4.0, .upper = 1.5 },
  };
  std::array<double, 2> inputs{ 1.0, 2.0 };
  std::array<double, 1> slacks{ 0.5 };
  std::array<double, 5> multipliers{ 0.5, 0.0, 0.0, 1.0, 3.0 };
  merit::Tolerances tolerances{ .move = 1e-9, .distance = 1e-9 };

  [[nodiscard]] auto problem() const -> merit::Problem
  {
    return { .slack_weight = 2.0,
      .hessian = merit::Matrix::by_rows(hessian_by_rows, square),
      .gradient = gradient,
      .input_lower = input_lower,
      .input_upper = input_upper,
      .forms = merit::Matrix::by_rows(forms_by_rows, { .rows = 3, .columns = 2 }),
      .rows = rows,
      .curvature_claim = 1.0 };
  }
  [[nodiscard]] auto solution() const -> merit::Solution
  {
    return { .inputs = inputs, .slacks = slacks, .multipliers = multipliers };
  }
  [[nodiscard]] auto verify() const -> merit::Result
  {
    return merit::Checker{ sizes }.verify(problem(), solution(), tolerances);
  }
  [[nodiscard]] auto status(const merit::Problem& changed) const -> merit::Status
  {
    return merit::Checker{ sizes }.verify(changed, solution(), tolerances).status;
  }
  [[nodiscard]] auto status(const merit::Solution& changed) const -> merit::Status
  {
    return merit::Checker{ sizes }.verify(problem(), changed, tolerances).status;
  }
};

void test_optimum()
{
  const auto result = Example{}.verify();
  check(result.accepted() and result.status == merit::Status::accepted, "the optimum is accepted");
  check(result.finding.has_value(), "an accepted solution has a finding");
  if (not result.finding) { return; }
  check(result.finding->residual_squared < 1e-20, "the residual of the optimum is almost zero");
  check(result.finding->largest_move < 1e-13, "the optimum moves no limit");
  check(result.finding->curvature > 0.999 and result.finding->curvature <= 1.0, "the curvature is almost the claim");
  check(not merit::Result{}.accepted(), "a result without a check is not accepted");
}

void test_matrix_orders()
{
  const Example example;
  auto problem = example.problem();
  problem.hessian = merit::Matrix::by_columns(example.hessian_by_columns, square);
  check(example.status(problem) == merit::Status::accepted, "a Hessian by columns is accepted");
  problem.hessian = merit::Matrix::by_rows(example.hessian_by_columns, square);
  check(example.status(problem) == merit::Status::invalid_data, "the stated order of the Hessian counts");

  problem = example.problem();
  problem.forms = merit::Matrix::by_columns(example.forms_by_columns, { .rows = 3, .columns = 2 });
  check(example.status(problem) == merit::Status::accepted, "forms by columns are accepted");
  problem.forms = merit::Matrix::by_rows(example.forms_by_columns, { .rows = 3, .columns = 2 });
  check(example.status(problem) == merit::Status::out_of_tolerance, "the stated order of the forms counts");

  // One form in each column of a matrix by columns: the same memory as one form in each row of a matrix by rows.
  problem.forms = merit::Matrix::by_columns(example.forms_by_rows, { .rows = 2, .columns = 3 });
  check(example.status(problem) == merit::Status::invalid_call, "forms with exchanged dimensions are an invalid call");
  problem.forms = problem.forms.transposed();
  check(example.status(problem) == merit::Status::accepted, "transposed forms are accepted");
}

void test_sizes()
{
  const Example example;
  const auto finds = [&](auto change, std::string_view behavior) {
    auto problem = example.problem();
    change(problem);
    check(example.status(problem) == merit::Status::invalid_call, behavior);
  };
  finds([](auto& it) { it.gradient = it.gradient.first(1); }, "a short gradient is an invalid call");
  finds([](auto& it) { it.input_lower = it.input_lower.first(1); }, "short lower limits are an invalid call");
  finds([](auto& it) { it.input_upper = it.input_upper.first(1); }, "short upper limits are an invalid call");
  finds([](auto& it) { it.rows = it.rows.first(1); }, "a missing row is an invalid call");
  finds([](auto& it) { it.forms = merit::Matrix::empty(); }, "missing forms are an invalid call");
  finds([&](auto& it) { it.hessian = merit::Matrix::by_rows(std::span{ example.hessian_by_rows }.first(3), square); },
    "a Hessian with too few elements is an invalid call");
  finds([&](auto& it) { it.hessian = merit::Matrix::by_rows(example.hessian_by_rows, { .rows = 1, .columns = 4 }); },
    "a Hessian with the wrong shape is an invalid call");

  auto solution = example.solution();
  solution.inputs = solution.inputs.first(1);
  check(example.status(solution) == merit::Status::invalid_call, "a missing input is an invalid call");
  solution = example.solution();
  solution.slacks = solution.slacks.first(0);
  check(example.status(solution) == merit::Status::invalid_call, "a missing slack is an invalid call");
  solution = example.solution();
  solution.multipliers = solution.multipliers.first(4);
  check(example.status(solution) == merit::Status::invalid_call, "a missing multiplier is an invalid call");

  for (const merit::Sizes wrong : { merit::Sizes{ .inputs = -1 }, merit::Sizes{ .rows = MERIT_LARGEST_COUNT + 1 } }) {
    bool has_thrown = false;
    try {
      const merit::Checker checker{ wrong };
    } catch (const std::invalid_argument&) {
      has_thrown = true;
    }
    check(has_thrown, "a checker of an invalid size cannot exist");
  }
}

void test_rejections()
{
  Example example;
  example.rows[1].upper += 1e-4;
  auto result = example.verify();
  check(result.status == merit::Status::out_of_tolerance and not result.accepted(), "a moved limit is rejected");
  check(result.finding and result.finding->largest_move > 0.99e-4, "the finding shows the moved limit");
  example.tolerances = { .move = 1e-3, .distance = 1e-9 };
  check(example.verify().accepted(), "the tolerance of the moves permits a moved limit");

  example = {};
  example.gradient[0] += 1e-4;
  result = example.verify();
  check(result.finding and result.finding->distance() > 0.99e-4 and result.finding->distance() < 1.01e-4,
    "the finding shows the distance");
  example.tolerances = { .move = 1e-9, .distance = 1e-3 };
  check(example.verify().accepted(), "the tolerance of the distance permits a residual");

  example = {};
  example.gradient[0] = not_a_number;
  result = example.verify();
  check(result.status == merit::Status::invalid_data and not result.finding, "invalid data has no finding");

  example = {};
  example.multipliers[3] = -1.0;
  result = example.verify();
  check(result.status == merit::Status::missing_limit and not result.finding, "a missing limit has no finding");

  example = {};
  example.forms_by_rows[0] = 1e29;
  example.inputs[0] = 1e29;
  check(example.verify().status == merit::Status::too_large, "a value that is too large is found");

  example = {};
  example.rows[0].first = merit::Row{}.first;
  check(example.verify().status == merit::Status::invalid_data, "a row without a first expression is invalid data");

  check(merit::Finding{ .curvature = -1.0 }.distance() == std::numeric_limits<double>::infinity(),
    "without a positive curvature, the distance is infinite");
}

void test_memory()
{
  const Example example;
  merit::Checker checker{ sizes };
  const int before = allocations;
  bool all_accepted = true;
  for (int round = 0; round < 3; ++round) {
    all_accepted =
      all_accepted and checker.verify(example.problem(), example.solution(), example.tolerances).accepted();
  }
  check(allocations == before, "a check allocates no memory");
  check(all_accepted, "one checker can check many times");

  merit::Checker target{ std::move(checker) };
  check(target.verify(example.problem(), example.solution(), example.tolerances).accepted(), "a checker can move");
  // NOLINTNEXTLINE(bugprone-use-after-move): the check must be safe
  check(checker.verify(example.problem(), example.solution(), example.tolerances).status == merit::Status::invalid_call,
    "a checker without memory accepts nothing");
}

void test_problem_without_rows()
{
  const std::array hessian{ 2.0 };
  const std::array gradient{ -2.0 };
  const std::array lower{ -5.0 };
  const std::array upper{ 5.0 };
  const std::array input{ 1.0 };
  const std::array multiplier{ 0.0 };
  const merit::Problem problem{ .slack_weight = 1.0,
    .hessian = merit::Matrix::by_rows(hessian, { .rows = 1, .columns = 1 }),
    .gradient = gradient,
    .input_lower = lower,
    .input_upper = upper,
    .curvature_claim = 1.0 };
  const merit::Solution solution{ .inputs = input, .multipliers = multiplier };
  merit::Checker checker{ merit::Sizes{ .inputs = 1 } };
  check(checker.verify(problem, solution, { .move = 1e-9, .distance = 1e-9 }).accepted(),
    "a problem needs no forms, slacks and rows");
}

// The arrays for the solver. They start with zeros, so the start is cold.
struct Run
{
  std::array<double, 2> inputs{};
  std::array<double, 1> slacks{};
  std::array<double, 5> multipliers{};

  [[nodiscard]] auto answer() -> merit::Answer
  {
    return { .inputs = inputs, .slacks = slacks, .multipliers = multipliers };
  }
};

constexpr merit::SolverLimits solver_limits{ .max_iterations = 100, .violation = 1e-10 };

template<std::size_t count>
auto are_near(const std::array<double, count>& left, const std::array<double, count>& right) -> bool
{
  return std::ranges::equal(left, right, [](double one, double other) { return std::abs(one - other) < 1e-12; });
}

void test_solve_then_verify()
{
  const Example example;
  Run run;
  merit::Solver solver{ sizes };
  auto result = solver.solve(example.problem(), run.answer(), solver_limits);
  check(result.solved() and result.status == merit::SolverStatus::solved, "the example is solved");
  check(result.iterations > 1, "a cold start needs more than one iteration");
  check(are_near(run.inputs, example.inputs) and are_near(run.slacks, example.slacks)
          and are_near(run.multipliers, example.multipliers),
    "the solver finds the known optimum");
  check(merit::Checker{ sizes }.verify(example.problem(), run.answer(), example.tolerances).accepted(),
    "the checker accepts the answer of the solver");

  result = solver.solve(example.problem(), run.answer(), solver_limits);
  check(result.solved() and result.iterations == 1, "a start at the solution needs one iteration");
  check(not merit::SolverResult{}.solved(), "a result without a solve is not solved");
}

void test_solver_matrix_orders()
{
  const Example example;
  merit::Solver solver{ sizes };
  const auto solves = [&](const merit::Problem& problem) {
    Run run;
    return solver.solve(problem, run.answer(), solver_limits).solved() and are_near(run.inputs, example.inputs);
  };
  auto problem = example.problem();
  problem.hessian = merit::Matrix::by_columns(example.hessian_by_columns, square);
  check(solves(problem), "the solver uses a Hessian by columns");
  problem = example.problem();
  problem.forms = merit::Matrix::by_columns(example.forms_by_columns, { .rows = 3, .columns = 2 });
  check(solves(problem), "the solver uses forms by columns");
  problem.forms = merit::Matrix::by_columns(example.forms_by_rows, { .rows = 2, .columns = 3 }).transposed();
  check(solves(problem), "the solver uses transposed forms");
}

void test_solver_sizes()
{
  const Example example;
  merit::Solver solver{ sizes };
  Run run;
  run.inputs = { 7.0, 7.0 };
  const auto finds = [&](const merit::Problem& problem, const merit::Answer& answer, std::string_view behavior) {
    const auto result = solver.solve(problem, answer, solver_limits);
    check(result.status == merit::SolverStatus::invalid_call and result.iterations == 0, behavior);
  };
  auto problem = example.problem();
  problem.gradient = problem.gradient.first(1);
  finds(problem, run.answer(), "the solver finds a short gradient");
  problem = example.problem();
  problem.rows = problem.rows.first(1);
  finds(problem, run.answer(), "the solver finds a missing row");

  auto answer = run.answer();
  answer.inputs = answer.inputs.first(1);
  finds(example.problem(), answer, "the solver finds a missing input");
  answer = run.answer();
  answer.slacks = {};
  finds(example.problem(), answer, "the solver finds a missing slack");
  answer = run.answer();
  answer.multipliers = answer.multipliers.first(4);
  finds(example.problem(), answer, "the solver finds a missing multiplier");
  check(run.inputs[0] == 7.0 and run.inputs[1] == 7.0, "an invalid call does not write the answer");

  for (const merit::Sizes wrong : { merit::Sizes{ .inputs = -1 }, merit::Sizes{ .rows = MERIT_LARGEST_COUNT + 1 } }) {
    bool has_thrown = false;
    try {
      const merit::Solver impossible{ wrong };
    } catch (const std::invalid_argument&) {
      has_thrown = true;
    }
    check(has_thrown, "a solver of an invalid size cannot exist");
  }
}

void test_solver_statuses()
{
  const auto expect = [](const Example& example, merit::SolverLimits limits, merit::SolverStatus expected,
                        std::string_view behavior) {
    Run run;
    const auto result = merit::Solver{ sizes }.solve(example.problem(), run.answer(), limits);
    check(result.status == expected and not result.solved(), behavior);
  };
  expect({}, { .max_iterations = 1, .violation = 1e-10 }, merit::SolverStatus::iteration_limit,
    "the solver stops at the iteration limit");
  expect({}, { .max_iterations = -1, .violation = 1e-10 }, merit::SolverStatus::invalid_data,
    "a negative iteration limit is invalid data");
  expect({}, { .max_iterations = 100, .violation = -1.0 }, merit::SolverStatus::invalid_data,
    "a negative violation is invalid data");

  Example example;
  example.input_lower[0] = 1.5;
  expect(example, solver_limits, merit::SolverStatus::infeasible, "contradicting limits are infeasible");
  example = {};
  example.hessian_by_rows[0] = -2.0;
  expect(example, solver_limits, merit::SolverStatus::not_convex, "a Hessian that is not positive definite is found");
  example = {};
  example.gradient[0] = not_a_number;
  expect(example, solver_limits, merit::SolverStatus::invalid_data, "the solver finds invalid data");
  example = {};
  example.hessian_by_rows = { 1e-6, 0.0, 0.0, 3.0 };
  example.gradient[0] = 1e30;
  expect(example, solver_limits, merit::SolverStatus::too_large, "the solver finds a value that is too large");
}

void test_solver_memory()
{
  const Example example;
  Run run;
  merit::Solver solver{ sizes };
  auto problem = example.problem();
  problem.hessian = merit::Matrix::by_columns(example.hessian_by_columns, square);
  const int before = allocations;
  bool all_solved = true;
  for (int round = 0; round < 3; ++round) {
    all_solved = all_solved and solver.solve(problem, run.answer(), solver_limits).solved();
  }
  check(allocations == before, "a solve allocates no memory");
  check(all_solved, "one solver can solve many times");

  merit::Solver target{ std::move(solver) };
  check(target.solve(problem, run.answer(), solver_limits).solved(), "a solver can move");
  // NOLINTNEXTLINE(bugprone-use-after-move): the solver must be safe
  check(solver.solve(problem, run.answer(), solver_limits).status == merit::SolverStatus::invalid_call,
    "a solver without memory solves nothing");
}

}// namespace

auto main() -> int
{
  test_optimum();
  test_matrix_orders();
  test_sizes();
  test_rejections();
  test_memory();
  test_problem_without_rows();
  test_solve_then_verify();
  test_solver_matrix_orders();
  test_solver_sizes();
  test_solver_statuses();
  test_solver_memory();
  if (failures == 0) { std::cout << "All checks passed\n"; }
  return failures == 0 ? EXIT_SUCCESS : EXIT_FAILURE;
}
