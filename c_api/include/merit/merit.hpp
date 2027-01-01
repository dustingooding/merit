// The C++ interface of merit, on top of merit/merit.h. docs/cpp-interface.md describes it, and docs/problem.md defines
// the problem and the solution. It needs C++20.

#pragma once

#include <cmath>
#include <cstddef>
#include <cstdint>
#include <limits>
#include <optional>
#include <span>
#include <stdexcept>
#include <vector>

#include "merit/merit.h"

namespace merit {

inline constexpr double infinite_limit = MERIT_INFINITE_LIMIT;
inline constexpr std::int32_t no_index = MERIT_NO_INDEX;

struct Shape
{
  std::size_t rows{};
  std::size_t columns{};
};

// A view of a matrix that knows the order of its elements in memory. It does not own the elements.
class Matrix
{
public:
  // The elements of a row are adjacent, as in a C array.
  [[nodiscard]] static constexpr auto by_rows(std::span<const double> elements, Shape shape) -> Matrix
  {
    return { elements, shape, true };
  }
  // The elements of a column are adjacent, as in Eigen and Fortran by default.
  [[nodiscard]] static constexpr auto by_columns(std::span<const double> elements, Shape shape) -> Matrix
  {
    return { elements, shape, false };
  }
  [[nodiscard]] static constexpr auto empty() -> Matrix { return { {}, {}, true }; }

  // The same elements, with rows and columns exchanged.
  [[nodiscard]] constexpr auto transposed() const -> Matrix
  {
    return { elements_, { .rows = shape_.columns, .columns = shape_.rows }, not has_adjacent_rows_ };
  }

  // True if the matrix has this shape, and the number of its elements agrees with it.
  [[nodiscard]] constexpr auto has_shape(Shape shape) const -> bool
  {
    const bool is_empty = shape.rows == 0 or shape.columns == 0;
    return is_empty ? elements_.empty()
                    : shape_.rows == shape.rows and shape_.columns == shape.columns
                        and elements_.size() == shape.rows * shape.columns;
  }

  // The caller makes sure that the indexes are in the shape. They start at 0.
  [[nodiscard]] constexpr auto at(std::size_t row, std::size_t column) const -> double
  {
    return elements_[has_adjacent_rows_ ? row * shape_.columns + column : column * shape_.rows + row];
  }

  [[nodiscard]] constexpr auto has_adjacent_rows() const -> bool { return has_adjacent_rows_; }
  [[nodiscard]] constexpr auto elements() const -> std::span<const double> { return elements_; }

private:
  constexpr Matrix(std::span<const double> elements, Shape shape, bool has_adjacent_rows)
    : elements_{ elements }, shape_{ shape }, has_adjacent_rows_{ has_adjacent_rows }
  {}

  std::span<const double> elements_;
  Shape shape_;
  bool has_adjacent_rows_;
};

// lower <= first_coefficient * e[first] + second_coefficient * e[second] + slack_coefficient * s[slack] <= upper.
// The expressions e are the inputs, then the forms.
struct Row
{
  std::int32_t first{ no_index };// each row needs a first expression
  double first_coefficient{};
  std::int32_t second{ no_index };
  double second_coefficient{};
  std::int32_t slack{ no_index };
  double slack_coefficient{};
  double lower{ -infinite_limit };
  double upper{ infinite_limit };
};

// Views of the data of the caller. The members with an initializer are optional. GCC and Clang warn if a designated
// initializer omits another one (-Wextra).
struct Problem
{
  double slack_weight;
  Matrix hessian;// inputs x inputs. Only the lower triangle counts.
  std::span<const double> gradient;
  std::span<const double> input_lower;
  std::span<const double> input_upper;
  Matrix forms{ Matrix::empty() };// forms x inputs: each row of the matrix is a form
  std::span<const Row> rows{};
  // A number that the caller expects to be below the smallest eigenvalue of the Hessian, for example half of the
  // smallest weight on its diagonal. The checker does not trust it, and the solver does not use it.
  double curvature_claim;
};

// Views of the data of the caller. The multipliers are in the order inputs, slacks, rows.
struct Solution
{
  std::span<const double> inputs;
  std::span<const double> slacks{};
  std::span<const double> multipliers;
};

// Views of the arrays that the solver writes, in the same order. The multipliers are also the start of the solver:
// zeros give a cold start, and the multipliers of a similar problem give a warm start.
struct Answer
{
  std::span<double> inputs;
  std::span<double> slacks{};
  std::span<double> multipliers;

  // For Checker::verify().
  [[nodiscard]] constexpr operator Solution() const
  {
    return { .inputs = inputs, .slacks = slacks, .multipliers = multipliers };
  }
};

struct Tolerances
{
  double move{};// for Finding::largest_move
  double distance{};// for Finding::distance()
};

struct Finding
{
  double residual_squared{};// at least the square of the Euclidean norm of the residual
  double largest_move{};// at least the largest move of a limit
  double curvature{};// at most the smallest eigenvalue of the Hessian. It can be negative.

  // The value that the tolerance `distance` limits, for reports: this calculation has no margin for rounding.
  [[nodiscard]] auto distance() const -> double
  {
    return curvature > 0.0 ? std::sqrt(residual_squared) / curvature : std::numeric_limits<double>::infinity();
  }
};

// merit/merit.h describes the values.
enum class Status {
  invalid_call = MERIT_INVALID_CALL,
  accepted = MERIT_ACCEPTED,
  out_of_tolerance = MERIT_OUT_OF_TOLERANCE,
  invalid_data = MERIT_INVALID_DATA,
  missing_limit = MERIT_MISSING_LIMIT,
  too_large = MERIT_TOO_LARGE
};

struct [[nodiscard]] Result
{
  Status status{ Status::invalid_call };
  std::optional<Finding> finding;// only for `accepted` and `out_of_tolerance`

  [[nodiscard]] auto accepted() const -> bool { return status == Status::accepted; }
};

struct SolverLimits
{
  std::int32_t max_iterations;
  double violation;// the largest violation of a limit that the solver leaves
};

// merit/merit.h describes the values.
enum class SolverStatus {
  invalid_call = MERIT_SOLVER_INVALID_CALL,
  solved = MERIT_SOLVER_SOLVED,
  iteration_limit = MERIT_SOLVER_ITERATION_LIMIT,
  infeasible = MERIT_SOLVER_INFEASIBLE,
  not_convex = MERIT_SOLVER_NOT_CONVEX,
  invalid_data = MERIT_SOLVER_INVALID_DATA,
  too_large = MERIT_SOLVER_TOO_LARGE
};

// The opinion of the solver, not a proof. Only Checker::verify() accepts a solution.
struct [[nodiscard]] SolverResult
{
  SolverStatus status{ SolverStatus::invalid_call };
  std::int32_t iterations{};

  [[nodiscard]] auto solved() const -> bool { return status == SolverStatus::solved; }
};

struct Sizes
{
  std::int32_t inputs{};
  std::int32_t forms{};
  std::int32_t slacks{};
  std::int32_t rows{};
};

namespace detail {

  constexpr auto count(std::int32_t size) -> std::size_t { return static_cast<std::size_t>(size); }

  // The memory for a function of the C interface. The C interface returns 0 bytes for an invalid size.
  inline auto allocate(std::size_t bytes) -> std::vector<double>
  {
    if (bytes == 0) { throw std::invalid_argument{ "merit: a size is outside the range" }; }
    return std::vector<double>((bytes + sizeof(double) - 1) / sizeof(double));
  }

  // Gives problems of one size to the C interface.
  class ProblemLayout
  {
  public:
    // The sizes must be valid.
    explicit ProblemLayout(Sizes sizes)
      : sizes_{ sizes }, hessian_(count(sizes.inputs) * count(sizes.inputs)),
        forms_(count(sizes.forms) * count(sizes.inputs)), rows_(count(sizes.rows))
    {}

    [[nodiscard]] auto fits(const Problem& problem) const -> bool
    {
      const std::size_t inputs = count(sizes_.inputs);
      return problem.hessian.has_shape({ .rows = inputs, .columns = inputs }) and problem.gradient.size() == inputs
             and problem.input_lower.size() == inputs and problem.input_upper.size() == inputs
             and problem.forms.has_shape({ .rows = count(sizes_.forms), .columns = inputs })
             and problem.rows.size() == count(sizes_.rows);
    }

    [[nodiscard]] auto fits(const Solution& solution) const -> bool
    {
      return solution.inputs.size() == count(sizes_.inputs) and solution.slacks.size() == count(sizes_.slacks)
             and solution.multipliers.size() == count(sizes_.inputs) + count(sizes_.slacks) + count(sizes_.rows);
    }

    // The problem must fit. The result points to the data of the caller and of this object.
    [[nodiscard]] auto convert(const Problem& problem) -> merit_problem
    {
      if (not problem.hessian.has_adjacent_rows()) { copy_hessian(problem.hessian); }
      if (not problem.forms.has_adjacent_rows()) { copy_forms(problem.forms); }
      copy_rows(problem.rows);
      return {
        .input_count = sizes_.inputs,
        .form_count = sizes_.forms,
        .slack_count = sizes_.slacks,
        .row_count = sizes_.rows,
        .slack_weight = problem.slack_weight,
        .hessian = (problem.hessian.has_adjacent_rows() ? problem.hessian.elements() : hessian_).data(),
        .gradient = problem.gradient.data(),
        .input_lower = problem.input_lower.data(),
        .input_upper = problem.input_upper.data(),
        .forms = (problem.forms.has_adjacent_rows() ? problem.forms.elements() : forms_).data(),
        .rows = rows_.data(),
      };
    }

  private:
    void copy_hessian(const Matrix& hessian)
    {
      const std::size_t inputs = count(sizes_.inputs);
      for (std::size_t row = 0; row < inputs; ++row) {
        for (std::size_t column = 0; column <= row; ++column) {
          hessian_[row * inputs + column] = hessian.at(row, column);
        }
      }
    }

    void copy_forms(const Matrix& forms)
    {
      const std::size_t inputs = count(sizes_.inputs);
      for (std::size_t form = 0; form < count(sizes_.forms); ++form) {
        for (std::size_t input = 0; input < inputs; ++input) { forms_[form * inputs + input] = forms.at(form, input); }
      }
    }

    void copy_rows(std::span<const Row> rows)
    {
      for (std::size_t index = 0; index < rows.size(); ++index) {
        const Row& row = rows[index];
        rows_[index] = { .first = row.first,
          .second = row.second,
          .slack = row.slack,
          .first_coefficient = row.first_coefficient,
          .second_coefficient = row.second_coefficient,
          .slack_coefficient = row.slack_coefficient,
          .lower = row.lower,
          .upper = row.upper };
      }
    }

    Sizes sizes_;
    // The data in the layout of the C interface. A matrix with adjacent rows has this layout already and needs no copy.
    std::vector<double> hessian_;
    std::vector<double> forms_;
    std::vector<merit_row> rows_;
  };

}// namespace detail

// Checks solutions of problems of one size.
// - The constructor allocates all memory. verify() allocates nothing and does not throw.
// - Each thread needs its own checker.
class Checker
{
public:
  // Throws std::invalid_argument if a size is negative or above MERIT_LARGEST_COUNT.
  explicit Checker(Sizes sizes)
    : memory_{ detail::allocate(merit_memory_size(sizes.inputs, sizes.forms, sizes.slacks, sizes.rows)) },
      layout_{ sizes }
  {}

  // The status is `invalid_call` if a size of the data is not the size of the checker.
  [[nodiscard]] auto verify(const Problem& problem, const Solution& solution, const Tolerances& tolerances) noexcept
    -> Result
  {
    if (not has_memory() or not layout_.fits(problem) or not layout_.fits(solution)) { return {}; }

    const merit_problem c_problem = layout_.convert(problem);
    const merit_solution c_solution{ .inputs = solution.inputs.data(),
      .slacks = solution.slacks.data(),
      .multipliers = solution.multipliers.data() };
    const merit_tolerances c_tolerances{ .move = tolerances.move, .distance = tolerances.distance };
    merit_finding finding{};
    const auto status = static_cast<Status>(merit_verify(&c_problem,
      &c_solution,
      problem.curvature_claim,
      &c_tolerances,
      memory_.data(),
      memory_.size() * sizeof(double),
      &finding));

    if (status != Status::accepted and status != Status::out_of_tolerance) {
      return { .status = status, .finding = {} };
    }
    return { .status = status,
      .finding = Finding{ .residual_squared = finding.residual_squared,
        .largest_move = finding.largest_move,
        .curvature = finding.curvature } };
  }

private:
  // False after a move from this checker.
  [[nodiscard]] auto has_memory() const -> bool { return not memory_.empty(); }

  std::vector<double> memory_;
  detail::ProblemLayout layout_;
};

// Solves problems of one size. docs/solver.md describes the method.
// - The constructor allocates all memory. solve() allocates nothing and does not throw.
// - The solver keeps no state between two calls: the start is in the answer.
// - Each thread needs its own solver.
class Solver
{
public:
  // Throws std::invalid_argument if a size is negative or above MERIT_LARGEST_COUNT.
  explicit Solver(Sizes sizes)
    : memory_{ detail::allocate(merit_solver_memory_size(sizes.inputs, sizes.forms, sizes.slacks, sizes.rows)) },
      layout_{ sizes }
  {}

  // Reads the start from `answer.multipliers`, and writes all arrays of `answer`. The status is `invalid_call` if a
  // size of the data is not the size of the solver. Then the function does not write the answer.
  [[nodiscard]] auto solve(const Problem& problem, const Answer& answer, const SolverLimits& limits) noexcept
    -> SolverResult
  {
    if (not has_memory() or not layout_.fits(problem) or not layout_.fits(answer)) { return {}; }

    const merit_problem c_problem = layout_.convert(problem);
    const merit_answer c_answer{ .inputs = answer.inputs.data(),
      .slacks = answer.slacks.data(),
      .multipliers = answer.multipliers.data() };
    const merit_solver_limits c_limits{ .max_iterations = limits.max_iterations, .violation = limits.violation };
    std::int32_t iterations = 0;
    const auto status = static_cast<SolverStatus>(
      merit_solve(&c_problem, &c_answer, &c_limits, memory_.data(), memory_.size() * sizeof(double), &iterations));
    return { .status = status, .iterations = iterations };
  }

private:
  // False after a move from this solver.
  [[nodiscard]] auto has_memory() const -> bool { return not memory_.empty(); }

  std::vector<double> memory_;
  detail::ProblemLayout layout_;
};

}// namespace merit
