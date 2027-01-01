# Rounding

The checker calculates in floating point, but its claims are about exact values. Therefore, each calculation gives an
enclosure: two floating-point numbers, `Low` and `High`, with the exact value between them. `Merit.Enclosures`
contains the arithmetic and its contracts.

## Method

Each operation has two steps:

1. Calculate the result with rounding to nearest.
2. Subtract a margin to get `Low`, and add the margin to get `High`.

The margin is `|result| * 2^-52 + 2^-1000`. The first term is at least one step of the floating-point grid for normal
numbers. The second term covers results near zero.

## Proof

Let `e` be the exact result of an operation, and let `fl(e)` be the rounded result. The proof uses two properties of
rounding:

- It keeps the order: if `a <= b`, then `fl(a) <= fl(b)`.
- It does not change a floating-point number: `fl(Low) = Low`.

GNATprove proves `Low < fl(e)`. Assume that `e < Low`. Then `fl(e) <= fl(Low) = Low`, which is a contradiction.
Therefore `Low <= e`. The proof for `High` is symmetrical.

The margin must only be large enough to change the rounded result. Its exact size is not part of the argument.

A sum of products follows by induction. The loop invariant states that the enclosure contains the exact sum of the
terms so far. The exact values are of the type `SPARK.Big_Reals.Big_Real`, which exists only in the contracts.

The proof uses no `pragma Assume` and no justified checks. `merit.adc` prohibits both.

The product of a number and an enclosure uses the products with both ends of the enclosure.

## Scalar products with one margin

The eigenvalue bound needs approximately 36,000 products for 60 inputs. For these sums, `Merit.Curvature` adds one
margin at the end, and not one for each operation. This needs fewer instructions.

Let `S` be at least the sum of the squares of each of the two vectors, and at least 1. Then no product and no partial
sum is above `S`, because `|a b| <= (a² + b²) / 2`. The rounding errors of one term are at most `S * 2^-49`. The margin
of `k` terms is at least `k S * 2^-49`. GNATprove proves each of these steps.

## Overflow

The numbers of the caller are in the range `-2^100 .. 2^100`, and the calculated bounds are in the range
`-2^300 .. 2^300`. With these ranges, GNATprove proves that a sum of any length does not overflow. The types `Factor`
and `Bound` state these ranges.

`Merit.Checker` accepts any bits in the problem, the solution and the tolerances. It examines each number before it uses
it. If an enclosure is too large to be a factor of the next product, the checker rejects the solution.

`Merit.Checker` does not examine the number `c` for the eigenvalue bound. An Ada caller must give a number in the range
`-2^100 .. 2^100`. The C interface examines `c`.

## Cost

With GCC 16.1 at `-O2` on x86-64, each term of an enclosed sum takes approximately 22 instructions.

Callgrind counted the instructions of a complete check. The recorded problems have 60 inputs, 60 or 90 slacks, and 689
or 1,049 rows. A check takes 1.25 million instructions on average and 1.44 million at most.
