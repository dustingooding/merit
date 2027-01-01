package body Merit.Arithmetic with SPARK_Mode is

   function Square_Root (Value : Radicand) return Factor is
      subtype Reduced is Long_Float range 0.0 .. Largest_Bound;
      Mantissa : Reduced := Value;
      Power    : Long_Float range 0.0 .. 2.0 ** 200 := 1.0;
      Root     : Long_Float range 0.5 .. 8.0 := 1.5;
   begin
      --  Reduce the value to the range 1 .. 4. The limit of the loops is sufficient for each value of practical size.
      for Step in 1 .. 100 loop
         pragma Loop_Invariant (Power in 1.0 .. 2.0 ** 100);
         exit when Mantissa < 4.0 or else Power >= 2.0 ** 99;
         Mantissa := Mantissa * 0.25;
         Power := Power * 2.0;
      end loop;
      for Step in 1 .. 100 loop
         pragma Loop_Invariant (Power in 0.0 .. 2.0 ** 100);
         exit when Mantissa >= 1.0;
         Mantissa := Mantissa * 4.0;
         Power := Power * 0.5;
      end loop;
      if Mantissa not in 1.0 .. 4.0 then
         return 0.0;
      end if;
      --  Newton's method
      for Step in 1 .. 6 loop
         pragma Loop_Invariant (Root in 0.5 .. 8.0);
         Root := 0.5 * (Root + Mantissa / Root);
      end loop;
      return Long_Float'Max (0.0, Clamped (Root * Power));
   end Square_Root;

   --  The compiler does not change the order of a sum. The four partial sums permit it to use vector instructions.
   function Row_Product (Left : Matrix; Row : Positive; Right : Vector; Count : Term_Count) return Total is
      Sum_1, Sum_2, Sum_3, Sum_4 : Total := 0.0;
      Column                     : Term_Count;
   begin
      for Block in 1 .. Count / 4 loop
         Column := 4 * Block;
         Sum_1 := Sum_1 + Left (Row, Column - 3) * Right (Column - 3);
         Sum_2 := Sum_2 + Left (Row, Column - 2) * Right (Column - 2);
         Sum_3 := Sum_3 + Left (Row, Column - 1) * Right (Column - 1);
         Sum_4 := Sum_4 + Left (Row, Column) * Right (Column);
      end loop;
      for Column in Count - Count mod 4 + 1 .. Count loop
         Sum_1 := Sum_1 + Left (Row, Column) * Right (Column);
      end loop;
      return (Sum_1 + Sum_3) + (Sum_2 + Sum_4);
   end Row_Product;

   procedure Add_Row
     (Sums : in out Total_Vector; Multiple : Factor; Source : Matrix; Row : Positive; Count : Term_Count) is
   begin
      for Column in 1 .. Count loop
         Sums (Column) := Sums (Column) + Multiple * Source (Row, Column);
      end loop;
   end Add_Row;

end Merit.Arithmetic;
