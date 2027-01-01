/* The C interface of merit. docs/c-interface.md describes it. docs/problem.md defines the problem and the solution. */

#ifndef MERIT_H
#define MERIT_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* An upper limit of this value or more, and a lower limit of the negative value or less, is no limit. */
#define MERIT_INFINITE_LIMIT 1e30

/* The value of an index that a row does not use. */
#define MERIT_NO_INDEX (-1)

/* The largest value of each count in merit_problem. */
#define MERIT_LARGEST_COUNT 65536

/* lower <= first_coefficient * e[first] + second_coefficient * e[second] + slack_coefficient * s[slack] <= upper.
 * The expressions e are the inputs, then the forms. Only second and slack can be MERIT_NO_INDEX. */
typedef struct merit_row {
  int32_t first;
  int32_t second;
  int32_t slack;
  double first_coefficient;
  double second_coefficient;
  double slack_coefficient;
  double lower;
  double upper;
} merit_row;

/* The matrices are in row-major order. A pointer to an array without elements can be NULL. */
typedef struct merit_problem {
  int32_t input_count;
  int32_t form_count;
  int32_t slack_count;
  int32_t row_count;
  double slack_weight;
  const double *hessian;     /* input_count * input_count. The entries above the diagonal are not read. */
  const double *gradient;    /* input_count */
  const double *input_lower; /* input_count */
  const double *input_upper; /* input_count */
  const double *forms;       /* form_count * input_count: one form after the other */
  const merit_row *rows;     /* row_count */
} merit_problem;

typedef struct merit_solution {
  const double *inputs;      /* input_count */
  const double *slacks;      /* slack_count */
  const double *multipliers; /* input_count + slack_count + row_count, in this order */
} merit_solution;

typedef struct merit_tolerances {
  double move;     /* For the largest move of a limit */
  double distance; /* For sqrt(residual_squared) / curvature */
} merit_tolerances;

typedef struct merit_finding {
  double residual_squared; /* At least the square of the Euclidean norm of the residual */
  double largest_move;     /* At least the largest move of a limit */
  double curvature;        /* At most the smallest eigenvalue of the Hessian. It can be negative. */
} merit_finding;

typedef enum merit_status {
  MERIT_INVALID_CALL = 0,     /* A pointer, a count, the curvature claim or the memory is not valid. */
  MERIT_ACCEPTED = 1,         /* The exact values meet the tolerances. */
  MERIT_OUT_OF_TOLERANCE = 2, /* The finding shows which value is too large, or a tolerance is not valid. */
  MERIT_INVALID_DATA = 3,     /* A number or an index of the problem or the solution is not valid. */
  MERIT_MISSING_LIMIT = 4,    /* A multiplier belongs to a limit that does not exist. */
  MERIT_TOO_LARGE = 5         /* An intermediate value is too large for the arithmetic. */
} merit_status;

/* The number of bytes that merit_verify needs for a problem of this size. 0 if a count is not valid. */
size_t merit_memory_size(int32_t input_count, int32_t form_count, int32_t slack_count, int32_t row_count);

/* Measures the solution and compares it with the tolerances.
 *
 * curvature_claim: a number that the caller expects to be below the smallest eigenvalue of the Hessian, for example
 * half of the smallest weight on its diagonal. The function does not trust it.
 * memory: at least merit_memory_size bytes, aligned for a double. It must not overlap the other arguments. The content
 * has no meaning before and after the call.
 * finding: the values have a meaning only if the result is MERIT_ACCEPTED or MERIT_OUT_OF_TOLERANCE. The function does
 * not write them if the result is MERIT_INVALID_CALL.
 *
 * The function keeps no state. Threads can call it at the same time, each with its own memory. */
merit_status merit_verify(const merit_problem *problem, const merit_solution *solution, double curvature_claim,
                          const merit_tolerances *tolerances, void *memory, size_t memory_size,
                          merit_finding *finding);

#ifdef __cplusplus
}
#endif

#endif
