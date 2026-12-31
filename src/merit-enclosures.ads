with SPARK.Big_Reals; use SPARK.Big_Reals;
with SPARK.Conversions.Long_Float_Conversions;

--  Interval arithmetic with proven rounding. An enclosure is a pair of floating-point numbers, and the exact value of a
--  calculation is between them. docs/rounding.md describes the method.

package Merit.Enclosures with SPARK_Mode is

   function Real (Value : Long_Float) return Big_Real
   renames SPARK.Conversions.Long_Float_Conversions.To_Big_Real;

   --  These limits prevent overflow for vectors of any length.
   Largest_Factor : constant := 2.0 ** 100;
   Largest_Bound  : constant := 2.0 ** 300;

   subtype Factor is Long_Float range -Largest_Factor .. Largest_Factor;
   subtype Bound is Long_Float range -Largest_Bound .. Largest_Bound;

   type Vector is array (Positive range <>) of Factor;

   type Enclosure is record
      Low  : Bound;
      High : Bound;
   end record
   with Predicate => Enclosure.Low <= Enclosure.High;

   Zero : constant Enclosure := (Low => 0.0, High => 0.0);

   function Contains (Item : Enclosure; Exact : Big_Real) return Boolean
   is (Real (Item.Low) <= Exact and then Exact <= Real (Item.High))
   with Ghost;

   --  The exact sum of the first Count products. The vectors pair by position, not by index.
   function Exact_Sum_Of_Products (Left, Right : Vector; Count : Natural) return Big_Real
   is (if Count = 0
       then To_Real (0)
       else
         Exact_Sum_Of_Products (Left, Right, Count - 1)
         + Real (Left (Left'First + (Count - 1))) * Real (Right (Right'First + (Count - 1))))
   with
     Ghost,
     Pre                => Left'Length = Right'Length and then Count <= Left'Length,
     Subprogram_Variant => (Decreases => Count);

   --  An enclosure of the scalar product. The vectors pair by position, not by index.
   function Sum_Of_Products (Left, Right : Vector) return Enclosure
   with
     Global => null,
     Pre    => Left'Length = Right'Length,
     Post   => Contains (Sum_Of_Products'Result, Exact_Sum_Of_Products (Left, Right, Left'Length));

end Merit.Enclosures;
