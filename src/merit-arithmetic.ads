with Merit.Enclosures; use Merit.Enclosures;

--  Floating-point arithmetic of the solver. No result overflows. The accuracy of the results is not proven.

package Merit.Arithmetic with SPARK_Mode is

   --  Each sum of products in the solver is in this range.
   Largest_Total : constant := 2.0 ** 230;
   subtype Total is Long_Float range -Largest_Total .. Largest_Total;

   --  True if the value can be stored.
   function Is_Factor (Value : Long_Float) return Boolean
   is (Value >= -Largest_Factor and then Value <= Largest_Factor);

   function Clamped (Value : Long_Float) return Factor
   is (if Value > Largest_Factor then Largest_Factor elsif Value < -Largest_Factor then -Largest_Factor else Value);

   --  The range of the argument of a square root
   subtype Radicand is Long_Float range -2.0 ** 295 .. 2.0 ** 295;

   --  Approximately the square root of a value in the range 2.0 ** (-200) .. 2.0 ** 200, and zero for other values. The
   --  range and the accuracy are not proven.
   function Square_Root (Value : Radicand) return Factor
   with Global => null, Pre => Value > 0.0, Post => Square_Root'Result >= 0.0;

   --  The number of terms in a sum
   subtype Term_Count is Integer range 0 .. 2 ** 17 + 1;
   Largest_Terms : constant := 2 ** 18;

   --  The scalar product of the first Count elements of a row and of a vector.
   function Row_Product (Left : Matrix; Row : Positive; Right : Vector; Count : Term_Count) return Total
   with
     Global => null,
     Pre    =>
       Row in Left'Range (1)
       and then Left'First (2) = 1
       and then Right'First = 1
       and then Count <= Left'Last (2)
       and then Count <= Right'Last;

   --  The sum of the squares of the first Count elements
   function Squared_Length (Item : Vector; Count : Term_Count) return Total
   with Global => null, Pre => Item'First = 1 and then Count <= Item'Last;

   --  Vectors of sums

   --  The largest value of a term. It is the product of two factors.
   Largest_Product : constant := 2.0 ** 200;

   --  True if the value can be a sum of this number of terms with rounding errors.
   function Is_Sum (Value : Long_Float; Terms : Natural) return Boolean
   with Ghost, Global => null;

   type Total_Vector is array (Positive range <>) of Total;

   --  The sums 1 .. Last are in use. Each one has at most Terms terms.
   type Accumulator (Capacity : Term_Count) is record
      Last   : Term_Count;
      Terms  : Natural;
      Values : Total_Vector (1 .. Capacity);
   end record;

   function Is_Consistent (Item : Accumulator) return Boolean
   is (Item.Last <= Item.Capacity
       and then Item.Terms > 0
       and then (for all Index in 1 .. Item.Last => Is_Sum (Item.Values (Index), Item.Terms)))
   with Ghost;

   procedure Clear (Item : out Accumulator)
   with Global => null, Post => Item.Last = 0 and then Item.Terms = 1 and then Is_Consistent (Item);

   --  Sets the sums 1 .. Last to zero.
   procedure Start (Item : in out Accumulator; Last : Term_Count)
   with
     Global => null,
     Pre    => Last <= Item.Capacity,
     Post   => Item.Last = Last and then Item.Terms = 1 and then Is_Consistent (Item);

   --  Replaces a sum by one term.
   procedure Set (Item : in out Accumulator; Index : Positive; Value : Long_Float)
   with
     Inline,
     Global => null,
     Pre    =>
       Is_Consistent (Item)
       and then Index <= Item.Last
       and then Value >= -Largest_Product
       and then Value <= Largest_Product,
     Post   => Is_Consistent (Item) and then Item.Last = Item.Last'Old and then Item.Terms = Item.Terms'Old;

   --  Adds the product of two factors to one sum.
   procedure Add_Product (Item : in out Accumulator; Index : Positive; Left, Right : Factor)
   with
     Inline,
     Global => null,
     Pre    => Is_Consistent (Item) and then Index <= Item.Last and then Item.Terms < Largest_Terms,
     Post   => Is_Consistent (Item) and then Item.Last = Item.Last'Old and then Item.Terms = Item.Terms'Old + 1;

   --  Adds a multiple of the first Count elements of a row.
   procedure Add_Row (Item : in out Accumulator; Multiple : Factor; Source : Matrix; Row : Positive; Count : Term_Count)
   with
     Global => null,
     Pre    =>
       Is_Consistent (Item)
       and then Item.Terms < Largest_Terms
       and then Row in Source'Range (1)
       and then Source'First (2) = 1
       and then Count <= Source'Last (2)
       and then Count <= Item.Last,
     Post   => Is_Consistent (Item) and then Item.Last = Item.Last'Old and then Item.Terms = Item.Terms'Old + 1;

end Merit.Arithmetic;
