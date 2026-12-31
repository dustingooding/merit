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
   type Matrix is array (Positive range <>, Positive range <>) of Factor;

   type Enclosure is record
      Low  : Bound;
      High : Bound;
   end record
   with Predicate => Enclosure.Low <= Enclosure.High;

   type Enclosure_Vector is array (Positive range <>) of Enclosure;

   Zero : constant Enclosure := (Low => 0.0, High => 0.0);

   --  A small enclosure can be a factor of a product.
   function Is_Small (Item : Enclosure) return Boolean
   is (Item.Low >= -Largest_Factor and then Item.High <= Largest_Factor);

   subtype Small_Enclosure is Enclosure with Predicate => Is_Small (Small_Enclosure);

   type Small_Enclosure_Vector is array (Positive range <>) of Small_Enclosure;

   function Exactly (Value : Factor) return Small_Enclosure
   is (Low => Value, High => Value)
   with Inline;

   --  At least the absolute value of each number in the enclosure.
   function Magnitude (Item : Enclosure) return Bound
   is (if -Item.Low >= Item.High then -Item.Low else Item.High)
   with
     Post =>
       Magnitude'Result >= 0.0
       and then Real (Magnitude'Result) >= Real (Item.High)
       and then Real (Magnitude'Result) >= -Real (Item.Low)
       and then (if Is_Small (Item) then Magnitude'Result <= Largest_Factor);

   function Contains (Item : Enclosure; Exact : Big_Real) return Boolean
   is (Real (Item.Low) <= Exact and then Exact <= Real (Item.High))
   with Ghost;

   --  Set each element to zero. An array aggregate would call memset, which is an external symbol.

   procedure Clear (Items : out Vector)
   with
     Global                 => null,
     Relaxed_Initialization => Items,
     Post                   => Items'Initialized and then (for all Item of Items => Item = 0.0);

   procedure Clear (Items : out Matrix)
   with
     Global                 => null,
     Relaxed_Initialization => Items,
     Post                   =>
       Items'Initialized
       and then (for all Row in Items'Range (1) =>
                   (for all Column in Items'Range (2) => Items (Row, Column) = 0.0));

   procedure Clear (Items : out Enclosure_Vector)
   with
     Global                 => null,
     Relaxed_Initialization => Items,
     Post                   => Items'Initialized and then (for all Item of Items => Item = Zero);

   procedure Clear (Items : out Small_Enclosure_Vector)
   with
     Global                 => null,
     Relaxed_Initialization => Items,
     Post                   => Items'Initialized and then (for all Item of Items => Item = Zero);

   --  Operations
   --
   --  Each addition of a term moves the bounds of a total by at most Largest_Step. Thus a total that starts at zero is
   --  within Count * Largest_Step after Count additions.

   Largest_Term  : constant := 2.0 ** 261;
   Largest_Step  : constant := 2.0 ** 262;
   Largest_Total : constant := 2.0 ** 299;

   function Is_Within (Item : Enclosure; Limit : Big_Real) return Boolean
   is (-Limit <= Real (Item.Low) and then Real (Item.High) <= Limit)
   with Ghost;

   function Product (Left, Right : Factor) return Enclosure
   with
     Inline,
     Global => null,
     Post   =>
       Contains (Product'Result, Real (Left) * Real (Right))
       and then Is_Within (Product'Result, Real (Largest_Term));

   function Product (Left : Factor; Right : Small_Enclosure) return Enclosure
   with
     Inline,
     Global => null,
     Post   =>
       Contains (Product'Result, Real (Left) * Real (Right.Low))
       and then Contains (Product'Result, Real (Left) * Real (Right.High))
       and then Is_Within (Product'Result, Real (Largest_Term));

   --  The product of Left and an enclosure contains the product of Left and each number in the enclosure.
   procedure Lemma_Product_Contains (Left : Factor; Right : Small_Enclosure; Exact : Big_Real)
   with
     Ghost,
     Global => null,
     Pre    => Contains (Right, Exact),
     Post   => Contains (Product (Left, Right), Real (Left) * Exact);

   function "+" (Total, Term : Enclosure) return Enclosure
   with
     Inline,
     Global => null,
     Pre    => Is_Within (Total, Real (Largest_Total)) and then Is_Within (Term, Real (Largest_Term)),
     Post   =>
       Real ("+"'Result.Low) <= Real (Total.Low) + Real (Term.Low)
       and then Real ("+"'Result.High) >= Real (Total.High) + Real (Term.High)
       and then Real ("+"'Result.Low) >= Real (Total.Low) - Real (Largest_Step)
       and then Real ("+"'Result.High) <= Real (Total.High) + Real (Largest_Step);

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
