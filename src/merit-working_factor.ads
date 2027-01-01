with Merit.Arithmetic; use Merit.Arithmetic;
with Merit.Enclosures; use Merit.Enclosures;

--  The factorization M M' = L D L' for the directions M of the working set. docs/solver.md describes it.

package Merit.Working_Factor with SPARK_Mode is

   --  A direction with a smaller pivot depends on the directions before it.
   Smallest_Pivot : constant := 1.0E-10;

   --  The range permits a division by each pivot.
   subtype Pivot_Value is Long_Float range Smallest_Pivot .. Largest_Factor;
   type Pivot_Vector is array (Positive range <>) of Pivot_Value;

   subtype Capacity_Range is Integer range 1 .. 2 ** 17 + 1;

   --  The diagonal of Lower is not stored. It is one.
   type Factorization (Capacity : Capacity_Range) is record
      Count        : Term_Count;
      Leading      : Term_Count;  --  The first Leading rows of L are rows of the identity matrix.
      Is_Dependent : Boolean;     --  The last direction depends on the others. Its pivot has no meaning.
      Lower        : Matrix (1 .. Capacity, 1 .. Capacity);
      Pivots       : Pivot_Vector (1 .. Capacity);
      Left_Update  : Vector (1 .. Capacity);  --  Memory for Remove
      Right_Update : Vector (1 .. Capacity);  --  Memory for Remove
   end record;

   function Is_Consistent (Item : Factorization) return Boolean
   is (Item.Count <= Item.Capacity
       and then Item.Leading <= Item.Count
       and then (if Item.Is_Dependent then Item.Count > 0 else Item.Count < Item.Capacity));

   procedure Clear (Item : out Factorization)
   with
     Global => null,
     Post   => Is_Consistent (Item) and then Item.Count = 0 and then not Item.Is_Dependent;

   --  There are fewer variables than the capacity. Thus a direction that fills it is always dependent.

   --  Appends a direction of length one that is orthogonal to all others, if the others are also orthogonal.
   procedure Append_Orthogonal (Item : in out Factorization)
   with
     Global => null,
     Pre    =>
       Is_Consistent (Item)
       and then not Item.Is_Dependent
       and then Item.Leading = Item.Count
       and then Item.Count + 1 < Item.Capacity,
     Post   => Is_Consistent (Item) and then Item.Count = Item.Count'Old + 1 and then not Item.Is_Dependent;

   --  Appends a direction. Products contains its scalar products with the directions of the working set. It is also
   --  memory for the calculation. If Fits is False, the direction is not appended.
   procedure Append
     (Item : in out Factorization; Products : in out Vector; Squared_Length : Factor; Fits : out Boolean)
   with
     Global => null,
     Pre    =>
       Is_Consistent (Item)
       and then not Item.Is_Dependent
       and then Products'First = 1
       and then Products'Last = Item.Capacity,
     Post   =>
       Is_Consistent (Item)
       and then Item.Count = (if Fits then Item.Count'Old + 1 else Item.Count'Old)
       and then (if not Fits then not Item.Is_Dependent);

   --  Removes a direction. If the last one is dependent, it is the only one that can leave.
   procedure Remove (Item : in out Factorization; Position : Positive; Fits : out Boolean)
   with
     Global => null,
     Pre    =>
       Is_Consistent (Item)
       and then Position <= Item.Count
       and then (if Item.Is_Dependent then Position = Item.Count),
     Post   => Is_Consistent (Item) and then Item.Count = Item.Count'Old - 1 and then not Item.Is_Dependent;

   --  Calculates the elements First .. Count of the solution of L Solution = -Right. The earlier elements of Solution
   --  are input.
   procedure Solve_Lower
     (Item : Factorization; First : Positive; Right : Vector; Solution : in out Vector; Fits : out Boolean)
   with
     Global => null,
     Pre    =>
       Is_Consistent (Item)
       and then Right'First = 1
       and then Right'Last = Item.Capacity
       and then Solution'First = 1
       and then Solution'Last = Item.Capacity;

   --  Solves D L' Solution = Right.
   procedure Solve_Upper
     (Item     : Factorization;
      Right    : Vector;
      Solution : in out Vector;
      Sums     : in out Accumulator;
      Fits     : out Boolean)
   with
     Global => null,
     Pre    =>
       Is_Consistent (Item)
       and then not Item.Is_Dependent
       and then Right'First = 1
       and then Right'Last = Item.Capacity
       and then Solution'First = 1
       and then Solution'Last = Item.Capacity
       and then Sums.Capacity = Item.Capacity;

   --  Calculates the coefficients of the last direction in terms of the others.
   procedure Find_Dependence
     (Item : Factorization; Coefficients : in out Vector; Sums : in out Accumulator; Fits : out Boolean)
   with
     Global => null,
     Pre    =>
       Is_Consistent (Item)
       and then Item.Is_Dependent
       and then Coefficients'First = 1
       and then Coefficients'Last = Item.Capacity
       and then Sums.Capacity = Item.Capacity;

end Merit.Working_Factor;
