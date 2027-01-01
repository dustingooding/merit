with Merit.Enclosures;     use Merit.Enclosures;
with Merit.Least_Distance; use Merit.Least_Distance;
with Merit.Problems;       use Merit.Problems;

--  The directions of the rows after the change of the variables, and the values of the rows at a point.
--  docs/solver.md describes them.

package Merit.Directions with SPARK_Mode is

   --  True if each width is in the range of the directions.
   function Has_Valid_Widths (Base : Transformation) return Boolean
   is (for all Width of Base.Widths => Width <= Base.Input_Count)
   with Ghost;

   --  Combines the directions of the expressions of a row.
   procedure Combine
     (Item      : Row;
      Base      : Transformation;
      Direction : in out Vector;
      Width     : out Size;
      Fits      : in out Boolean)
   with
     Global => null,
     Pre    =>
       Item.First in 0 .. Base.Expression_Count - 1
       and then Item.Second in No_Index .. Base.Expression_Count - 1
       and then Direction'First = 1
       and then Direction'Last = Base.Input_Count
       and then Has_Valid_Widths (Base),
     Post   => Width <= Base.Input_Count;

   --  Calculates the squared lengths of the directions of the expressions.
   procedure Measure_Expressions
     (Base : Transformation; Lengths : in out Vector; Direction : in out Vector; Fits : in out Boolean)
   with
     Global => null,
     Pre    =>
       Lengths'First = 1
       and then Lengths'Last = Base.Expression_Count
       and then Direction'First = 1
       and then Direction'Last = Base.Input_Count
       and then Has_Valid_Widths (Base);

   --  Calculates the squared lengths of the directions of the rows. The length is zero if a row does not have a
   --  direction. Expressions is the result of Measure_Expressions.
   procedure Measure_Rows
     (Given       : Problem;
      Base        : Transformation;
      Expressions : Vector;
      Lengths     : in out Vector;
      Direction   : in out Vector;
      Fits        : in out Boolean)
   with
     Global => null,
     Pre    =>
       Has_Valid_Indexes (Given)
       and then Base.Input_Count = Given.Input_Count
       and then Base.Expression_Count = Given.Input_Count + Given.Form_Count
       and then Expressions'First = 1
       and then Expressions'Last = Base.Expression_Count
       and then Lengths'First = 1
       and then Lengths'Last = Given.Row_Count
       and then Direction'First = 1
       and then Direction'Last = Given.Input_Count
       and then Has_Valid_Widths (Base);

   --  Calculates the values of the expressions at a point.
   procedure Evaluate_Expressions (Base : Transformation; Point : Vector; Values : in out Vector; Fits : in out Boolean)
   with
     Global => null,
     Pre    =>
       Point'First = 1
       and then Point'Last = Base.Input_Count
       and then Values'First = 1
       and then Values'Last = Base.Expression_Count
       and then Has_Valid_Widths (Base);

   --  The value of a row or a variable
   subtype Row_Value is Long_Float range -2.0 ** 210 .. 2.0 ** 210;

   --  The value of a row. Slack_Value is the value of its slack, if it uses one.
   function Complete_Value (Item : Row; Values : Vector; Slack_Value : Factor) return Row_Value
   with
     Inline,
     Global => null,
     Pre    =>
       Values'First = 1
       and then Values'Last in Expression_Size
       and then Item.First in 0 .. Values'Last - 1
       and then Item.Second in No_Index .. Values'Last - 1;

end Merit.Directions;
