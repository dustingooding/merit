with SPARK.Big_Reals; use SPARK.Big_Reals;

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

   --  The rounding error of each addition is much smaller than the second half of a step.
   Largest_Step : constant := 2.0 ** 201;

   function Is_Sum (Value : Long_Float; Terms : Natural) return Boolean
   is (abs Real (Value) <= To_Real (Terms) * Real (Largest_Step));

   procedure Lemma_Range (Value : Long_Float; Terms : Natural)
   with
     Ghost,
     Global => null,
     Pre    => Is_Sum (Value, Terms) and then Terms <= Largest_Terms,
     Post   => Value in -2.0 ** 220 .. 2.0 ** 220;

   procedure Lemma_Range (Value : Long_Float; Terms : Natural) is null;

   procedure Lemma_Rounded_Sum (Sum, Term : Long_Float)
   with
     Ghost,
     Global => null,
     Pre    => Sum in -2.0 ** 220 .. 2.0 ** 220 and then Term in -Largest_Product .. Largest_Product,
     Post   => abs Real (Sum + Term) <= abs Real (Sum) + Real (Largest_Step);

   procedure Lemma_Rounded_Sum (Sum, Term : Long_Float) is null;

   procedure Lemma_Add (Sum, Term : Long_Float; Terms : Natural)
   with
     Ghost,
     Global => null,
     Pre    => Is_Sum (Sum, Terms) and then Terms < Largest_Terms and then Term in -Largest_Product .. Largest_Product,
     Post   => Is_Sum (Sum + Term, Terms + 1) and then Sum + Term in -2.0 ** 220 .. 2.0 ** 220;

   procedure Lemma_Add (Sum, Term : Long_Float; Terms : Natural) is
   begin
      Lemma_Range (Sum, Terms);
      Lemma_Rounded_Sum (Sum, Term);
      pragma Assert (To_Real (Terms + 1) = To_Real (Terms) + To_Real (1));
      Lemma_Range (Sum + Term, Terms + 1);
   end Lemma_Add;

   procedure Lemma_Product (Left, Right : Factor)
   with Ghost, Global => null, Post => Left * Right in -Largest_Product .. Largest_Product;

   procedure Lemma_Product (Left, Right : Factor) is null;

   procedure Lemma_More_Terms (Value : Long_Float; Terms : Natural)
   with
     Ghost,
     Global => null,
     Pre    => Is_Sum (Value, Terms) and then Terms < Largest_Terms,
     Post   => Is_Sum (Value, Terms + 1);

   procedure Lemma_More_Terms (Value : Long_Float; Terms : Natural) is null;

   --  One term is a sum of any number of terms.
   procedure Lemma_One_Term (Value : Long_Float; Terms : Positive)
   with
     Ghost,
     Global => null,
     Pre    => Value in -Largest_Product .. Largest_Product,
     Post   => Is_Sum (Value, Terms);

   procedure Lemma_One_Term (Value : Long_Float; Terms : Positive) is null;

   --  The compiler does not change the order of a sum. The four partial sums permit it to use vector instructions.
   function Row_Product (Left : Matrix; Row : Positive; Right : Vector; Count : Term_Count) return Total is
      Sum_1, Sum_2, Sum_3, Sum_4 : Total := 0.0;
      Column                     : Term_Count;
   begin
      for Block in 1 .. Count / 4 loop
         Column := 4 * Block;
         Lemma_Product (Left (Row, Column - 3), Right (Column - 3));
         Lemma_Product (Left (Row, Column - 2), Right (Column - 2));
         Lemma_Product (Left (Row, Column - 1), Right (Column - 1));
         Lemma_Product (Left (Row, Column), Right (Column));
         Lemma_Add (Sum_1, Left (Row, Column - 3) * Right (Column - 3), Block - 1);
         Lemma_Add (Sum_2, Left (Row, Column - 2) * Right (Column - 2), Block - 1);
         Lemma_Add (Sum_3, Left (Row, Column - 1) * Right (Column - 1), Block - 1);
         Lemma_Add (Sum_4, Left (Row, Column) * Right (Column), Block - 1);
         Sum_1 := Sum_1 + Left (Row, Column - 3) * Right (Column - 3);
         Sum_2 := Sum_2 + Left (Row, Column - 2) * Right (Column - 2);
         Sum_3 := Sum_3 + Left (Row, Column - 1) * Right (Column - 1);
         Sum_4 := Sum_4 + Left (Row, Column) * Right (Column);
         pragma Loop_Invariant (Is_Sum (Sum_1, Block));
         pragma Loop_Invariant (Is_Sum (Sum_2, Block));
         pragma Loop_Invariant (Is_Sum (Sum_3, Block));
         pragma Loop_Invariant (Is_Sum (Sum_4, Block));
      end loop;
      Lemma_Range (Sum_1, Count / 4);
      Lemma_Range (Sum_2, Count / 4);
      Lemma_Range (Sum_3, Count / 4);
      Lemma_Range (Sum_4, Count / 4);
      for Column in Count - Count mod 4 + 1 .. Count loop
         pragma Loop_Invariant (Is_Sum (Sum_1, Column - 1));
         Lemma_Product (Left (Row, Column), Right (Column));
         Lemma_Add (Sum_1, Left (Row, Column) * Right (Column), Column - 1);
         Sum_1 := Sum_1 + Left (Row, Column) * Right (Column);
      end loop;
      Lemma_Range (Sum_1, Count);
      return (Sum_1 + Sum_3) + (Sum_2 + Sum_4);
   end Row_Product;

   function Squared_Length (Item : Vector; Count : Term_Count) return Total is
      Sum : Total := 0.0;
   begin
      for Index in 1 .. Count loop
         Lemma_Product (Item (Index), Item (Index));
         Lemma_Add (Sum, Item (Index) * Item (Index), Index - 1);
         Sum := Sum + Item (Index) * Item (Index);
         pragma Loop_Invariant (Is_Sum (Sum, Index));
      end loop;
      return Sum;
   end Squared_Length;

   procedure Clear (Values : out Total_Vector)
   with
     Global                 => null,
     Relaxed_Initialization => Values,
     Post                   => Values'Initialized and then (for all Value of Values => Value = 0.0);

   procedure Clear (Values : out Total_Vector) is
   begin
      for Index in Values'Range loop
         Values (Index) := 0.0;
         pragma Loop_Invariant
           (for all Earlier in Values'First .. Index => Values (Earlier)'Initialized and then Values (Earlier) = 0.0);
      end loop;
   end Clear;

   procedure Clear (Item : out Accumulator) is
   begin
      Item.Last := 0;
      Item.Terms := 1;
      Clear (Item.Values);
   end Clear;

   procedure Start (Item : in out Accumulator; Last : Term_Count) is
   begin
      Item.Last := Last;
      Item.Terms := 1;
      for Index in 1 .. Last loop
         Item.Values (Index) := 0.0;
         Lemma_One_Term (0.0, 1);
         pragma Loop_Invariant (for all Earlier in 1 .. Index => Is_Sum (Item.Values (Earlier), 1));
      end loop;
   end Start;

   procedure Set (Item : in out Accumulator; Index : Positive; Value : Long_Float) is
   begin
      Lemma_One_Term (Value, Item.Terms);
      Item.Values (Index) := Value;
   end Set;

   --  The same for the elements First .. Last
   procedure Lemma_More_Terms (Values : Total_Vector; First : Positive; Last, Terms : Natural)
   with
     Ghost,
     Global => null,
     Pre    =>
       Values'First = 1
       and then Last <= Values'Last
       and then Terms < Largest_Terms
       and then (for all Index in First .. Last => Is_Sum (Values (Index), Terms)),
     Post   => (for all Index in First .. Last => Is_Sum (Values (Index), Terms + 1));

   procedure Lemma_More_Terms (Values : Total_Vector; First : Positive; Last, Terms : Natural) is
   begin
      for Index in First .. Last loop
         Lemma_More_Terms (Values (Index), Terms);
         pragma Loop_Invariant (for all Earlier in First .. Index => Is_Sum (Values (Earlier), Terms + 1));
      end loop;
   end Lemma_More_Terms;

   procedure Add_Product (Item : in out Accumulator; Index : Positive; Left, Right : Factor) is
   begin
      Lemma_More_Terms (Item.Values, 1, Item.Last, Item.Terms);
      Lemma_Product (Left, Right);
      Lemma_Add (Item.Values (Index), Left * Right, Item.Terms);
      Item.Values (Index) := Item.Values (Index) + Left * Right;
      Item.Terms := Item.Terms + 1;
   end Add_Product;

   --  The same as Add_Row, for the array only. Thus the compiler knows that Terms and Last do not change.
   procedure Add_Row
     (Values   : in out Total_Vector;
      Last     : Term_Count;
      Terms    : Positive;
      Multiple : Factor;
      Source   : Matrix;
      Row      : Positive;
      Count    : Term_Count)
   with
     Global => null,
     Pre    =>
       Values'First = 1
       and then Last <= Values'Last
       and then Terms < Largest_Terms
       and then (for all Index in 1 .. Last => Is_Sum (Values (Index), Terms))
       and then Row in Source'Range (1)
       and then Source'First (2) = 1
       and then Count <= Source'Last (2)
       and then Count <= Last,
     Post   => (for all Index in 1 .. Last => Is_Sum (Values (Index), Terms + 1));

   procedure Add_Row
     (Values   : in out Total_Vector;
      Last     : Term_Count;
      Terms    : Positive;
      Multiple : Factor;
      Source   : Matrix;
      Row      : Positive;
      Count    : Term_Count) is
   begin
      for Column in 1 .. Count loop
         pragma Loop_Invariant (for all Index in 1 .. Column - 1 => Is_Sum (Values (Index), Terms + 1));
         pragma Loop_Invariant (for all Index in Column .. Last => Is_Sum (Values (Index), Terms));
         Lemma_Product (Multiple, Source (Row, Column));
         Lemma_Add (Values (Column), Multiple * Source (Row, Column), Terms);
         Values (Column) := Values (Column) + Multiple * Source (Row, Column);
      end loop;
      Lemma_More_Terms (Values, Count + 1, Last, Terms);
   end Add_Row;

   procedure Add_Row
     (Item : in out Accumulator; Multiple : Factor; Source : Matrix; Row : Positive; Count : Term_Count) is
   begin
      Add_Row (Item.Values, Item.Last, Item.Terms, Multiple, Source, Row, Count);
      Item.Terms := Item.Terms + 1;
   end Add_Row;

end Merit.Arithmetic;
