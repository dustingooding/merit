with Merit.Enclosures; use Merit.Enclosures;

--  Floating-point arithmetic of the solver. No result overflows. The accuracy of the results is not proven.

package Merit.Arithmetic with SPARK_Mode is

   --  A sum of 2 ** 17 products of two factors, and of terms that are not larger, is in this range.
   Largest_Total : constant := 2.0 ** 230;
   subtype Total is Long_Float range -Largest_Total .. Largest_Total;

   type Total_Vector is array (Positive range <>) of Total;

   --  True if the value can be stored.
   function Is_Factor (Value : Long_Float) return Boolean
   is (Value >= -Largest_Factor and then Value <= Largest_Factor);

   function Clamped (Value : Long_Float) return Factor
   is (if Value > Largest_Factor then Largest_Factor elsif Value < -Largest_Factor then -Largest_Factor else Value);

   --  The range of the argument of a square root
   subtype Radicand is Long_Float range -2.0 ** 295 .. 2.0 ** 295;

   --  Approximately the square root. The accuracy is not proven.
   function Square_Root (Value : Radicand) return Factor
   with Global => null, Pre => Value > 0.0, Post => Square_Root'Result >= 0.0;

   --  The number of terms in a sum
   subtype Term_Count is Integer range 0 .. 2 ** 17 + 1;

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

   --  Adds a multiple of the first Count elements of a row to a vector of sums.
   procedure Add_Row
     (Sums : in out Total_Vector; Multiple : Factor; Source : Matrix; Row : Positive; Count : Term_Count)
   with
     Global => null,
     Pre    =>
       Row in Source'Range (1)
       and then Source'First (2) = 1
       and then Sums'First = 1
       and then Count <= Source'Last (2)
       and then Count <= Sums'Last;

end Merit.Arithmetic;
