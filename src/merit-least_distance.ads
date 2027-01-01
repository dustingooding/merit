with Merit.Arithmetic; use Merit.Arithmetic;
with Merit.Enclosures; use Merit.Enclosures;
with Merit.Problems;   use Merit.Problems;

--  The change of the variables that makes the objective of the problem a distance. docs/solver.md describes it.

package Merit.Least_Distance with SPARK_Mode is

   subtype Expression_Size is Integer range 0 .. 2 * Largest_Size;

   type Size_Vector is array (Positive range <>) of Size;

   procedure Clear (Items : out Size_Vector)
   with
     Global                 => null,
     Relaxed_Initialization => Items,
     Post                   => Items'Initialized and then (for all Item of Items => Item = 0);

   type Transformation (Input_Count : Size; Expression_Count : Expression_Size) is record
      Directions     : Matrix (1 .. Expression_Count, 1 .. Input_Count);  --  One row for each expression
      Widths         : Size_Vector (1 .. Expression_Count);  --  The elements after the width of a direction are zero.
      Shift          : Vector (1 .. Input_Count);            --  v
      Slack_Shift    : Factor;                               --  The square root of the slack weight
      Slack_Distance : Factor;                               --  Its reciprocal
   end record;

   procedure Clear (Item : out Transformation)
   with Global => null, Post => (for all Width of Item.Widths => Width = 0);

   type Outcome is (Transformed, Not_Convex, Too_Large);

   --  Result must be clear. Sums is memory for the calculation.
   procedure Transform
     (Given : Problem; Result : in out Transformation; Sums : in out Accumulator; Status : out Outcome)
   with
     Global => null,
     Pre    =>
       Result.Input_Count = Given.Input_Count
       and then Result.Expression_Count = Given.Input_Count + Given.Form_Count
       and then (for all Width of Result.Widths => Width <= Given.Input_Count)
       and then Sums.Capacity >= Given.Input_Count,
     Post   => (for all Width of Result.Widths => Width <= Given.Input_Count);

end Merit.Least_Distance;
