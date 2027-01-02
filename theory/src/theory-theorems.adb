package body Theory.Theorems with SPARK_Mode is

   function Is_Feasible (A : Real_Matrix; Limits : Limit_Pairs; X : Real_Vector) return Boolean
   is (for all Limit in 1 .. A'Last (1) => Is_Within (Row_Dot (A, Limit, X, A'Last (2)), Limits (Limit)));

   function Have_Limits (Multipliers : Real_Vector; Limits : Limit_Pairs) return Boolean
   is (for all Limit in 1 .. Multipliers'Last =>
         (if Multipliers (Limit) > To_Real (0) then Limits (Limit).Has_Upper)
         and then (if Multipliers (Limit) < To_Real (0) then Limits (Limit).Has_Lower));

   procedure Lemma_Move (Value, Multiplier : Valid_Big_Real; Limits : Limit_Pair; Move : Valid_Big_Real) is null;

   --  Objective along a line

   --  The derivative of the objective at X in the direction D.
   function Slope (H : Real_Matrix; G, X, D : Real_Vector) return Valid_Big_Real
   is (Dot (D, Product (H, X)) + Dot (D, G))
   with
     Pre =>
       Is_Based (G) and then Has_Size (H, G'Last, G'Last) and then Has_Size (X, G'Last) and then Has_Size (D, G'Last);

   --  Square is (X + Step * D)' (P + Step * Q), and X_P is X' P. The lemma sees only real numbers.
   procedure Lemma_Square_Of_Sum (X_P, X_Q, D_P, D_Q, Step, Square : Valid_Big_Real)
   with
     Global => null,
     Pre    => X_Q = D_P and then Square = X_P + Step * X_Q + Step * (D_P + Step * D_Q),
     Post   => Square / To_Real (2) = X_P / To_Real (2) + Step * D_P + Step * Step * D_Q / To_Real (2);

   procedure Lemma_Square_Of_Sum (X_P, X_Q, D_P, D_Q, Step, Square : Valid_Big_Real) is
   begin
      pragma Assert (Square = X_P + To_Real (2) * (Step * D_P) + Step * Step * D_Q);
   end Lemma_Square_Of_Sum;

   --  (X + Step * D)' H (X + Step * D) / 2
   procedure Lemma_Curvature_Of_Sum (H : Real_Matrix; Z, X, D : Real_Vector; Step : Valid_Big_Real)
   with
     Global => null,
     Pre    =>
       Is_Based (X)
       and then Has_Size (H, X'Last, X'Last)
       and then Is_Symmetric (H)
       and then Has_Size (D, X'Last)
       and then Has_Size (Z, X'Last)
       and then Is_Combination (Z, X, D, Step),
     Post   =>
       Curvature_Along (H, Z) / To_Real (2)
       = Curvature_Along (H, X) / To_Real (2)
         + Step * Dot (D, Product (H, X))
         + Step * Step * Curvature_Along (H, D) / To_Real (2);

   procedure Lemma_Curvature_Of_Sum (H : Real_Matrix; Z, X, D : Real_Vector; Step : Valid_Big_Real) is
      H_X : constant Real_Vector := Product (H, X);
      H_D : constant Real_Vector := Product (H, D);
      H_Z : constant Real_Vector := Product (H, Z);
   begin
      Lemma_Product_Combination (H, Z, X, D, Step);
      Lemma_Dot_Order (Z, H_Z);
      Lemma_Dot_Combination (H_Z, Z, X, D, Step);
      Lemma_Dot_Order (H_Z, X);
      Lemma_Dot_Order (H_Z, D);
      Lemma_Dot_Combination (X, H_Z, H_X, H_D, Step);
      Lemma_Dot_Combination (D, H_Z, H_X, H_D, Step);
      Lemma_Symmetric_Product (H, X, D);
      Lemma_Square_Of_Sum (Dot (X, H_X), Dot (X, H_D), Dot (D, H_X), Dot (D, H_D), Step, Dot (Z, H_Z));
   end Lemma_Curvature_Of_Sum;

   --  The sum of the two parts of the objective. The lemma sees only real numbers.
   procedure Lemma_Add_Linear_Part (Square_Z, Square_X, Slope_X, Square_D, G_Z, G_X, G_D, Step : Valid_Big_Real)
   with
     Global => null,
     Pre    => Square_Z = Square_X + Step * Slope_X + Square_D and then G_Z = G_X + Step * G_D,
     Post   => Square_Z + G_Z = Square_X + G_X + Step * (Slope_X + G_D) + Square_D;

   procedure Lemma_Add_Linear_Part (Square_Z, Square_X, Slope_X, Square_D, G_Z, G_X, G_D, Step : Valid_Big_Real)
   is null;

   procedure Lemma_Objective_On_Line (H : Real_Matrix; G, Z, X, D : Real_Vector; Step : Valid_Big_Real)
   with
     Global => null,
     Pre    =>
       Is_Based (G)
       and then Has_Size (H, G'Last, G'Last)
       and then Is_Symmetric (H)
       and then Has_Size (X, G'Last)
       and then Has_Size (D, G'Last)
       and then Has_Size (Z, G'Last)
       and then Is_Combination (Z, X, D, Step),
     Post   =>
       Objective (H, G, Z)
       = Objective (H, G, X) + Step * Slope (H, G, X, D) + Step * Step * Curvature_Along (H, D) / To_Real (2);

   procedure Lemma_Objective_On_Line (H : Real_Matrix; G, Z, X, D : Real_Vector; Step : Valid_Big_Real) is
   begin
      Lemma_Curvature_Of_Sum (H, Z, X, D, Step);
      Lemma_Dot_Combination (G, Z, X, D, Step);
      Lemma_Dot_Order (G, D);
      Lemma_Add_Linear_Part
        (Square_Z => Curvature_Along (H, Z) / To_Real (2),
         Square_X => Curvature_Along (H, X) / To_Real (2),
         Slope_X  => Dot (D, Product (H, X)),
         Square_D => Step * Step * Curvature_Along (H, D) / To_Real (2),
         G_Z      => Dot (G, Z),
         G_X      => Dot (G, X),
         G_D      => Dot (D, G),
         Step     => Step);
   end Lemma_Objective_On_Line;

   --  The slopes in opposite directions are opposite numbers.
   procedure Lemma_Opposite_Slope (H : Real_Matrix; G, X, D, Opposite : Real_Vector)
   with
     Global => null,
     Pre    =>
       Is_Based (G)
       and then Has_Size (H, G'Last, G'Last)
       and then Has_Size (X, G'Last)
       and then Has_Size (D, G'Last)
       and then Has_Size (Opposite, G'Last)
       and then (for all I in 1 .. G'Last => Opposite (I) + D (I) = To_Real (0)),
     Post   => Slope (H, G, X, Opposite) + Slope (H, G, X, D) = To_Real (0);

   procedure Lemma_Opposite_Slope (H : Real_Matrix; G, X, D, Opposite : Real_Vector) is
      H_X       : constant Real_Vector := Product (H, X);
      Minus_Two : constant Valid_Big_Real := To_Real (-2);
   begin
      --  Opposite = D - 2 * D
      Lemma_Dot_Combination (H_X, Opposite, D, D, Minus_Two);
      Lemma_Dot_Combination (G, Opposite, D, D, Minus_Two);
      Lemma_Dot_Order (H_X, D);
      Lemma_Dot_Order (H_X, Opposite);
      Lemma_Dot_Order (G, D);
      Lemma_Dot_Order (G, Opposite);
   end Lemma_Opposite_Slope;

   --  The slope in the direction D = X - Y changes by D' H D from Y to X.
   procedure Lemma_Slope_Change (H : Real_Matrix; G, X, Y, D : Real_Vector)
   with
     Global => null,
     Pre    =>
       Is_Based (G)
       and then Has_Size (H, G'Last, G'Last)
       and then Has_Size (X, G'Last)
       and then Has_Size (Y, G'Last)
       and then Has_Size (D, G'Last)
       and then Is_Combination (D, X, Y, To_Real (-1)),
     Post   => Slope (H, G, X, D) = Slope (H, G, Y, D) + Curvature_Along (H, D);

   procedure Lemma_Slope_Change (H : Real_Matrix; G, X, Y, D : Real_Vector) is
   begin
      Lemma_Product_Combination (H, D, X, Y, To_Real (-1));
      Lemma_Dot_Combination (D, Product (H, D), Product (H, X), Product (H, Y), To_Real (-1));
   end Lemma_Slope_Change;

   --  Residual and multipliers

   --  D' Residual = D' H X + D' G + Multipliers' A D
   procedure Lemma_Dot_Residual
     (H : Real_Matrix; G : Real_Vector; A : Real_Matrix; X, Multipliers, D : Real_Vector)
   with
     Global => null,
     Pre    =>
       Is_Based (G)
       and then Has_Size (H, G'Last, G'Last)
       and then Is_Based (A)
       and then A'Last (2) = G'Last
       and then Has_Size (X, G'Last)
       and then Has_Size (Multipliers, A'Last (1))
       and then Has_Size (D, G'Last),
     Post   =>
       Dot (D, Residual (H, G, A, X, Multipliers)) = Slope (H, G, X, D) + Dot (Multipliers, Product (A, D));

   procedure Lemma_Dot_Residual
     (H : Real_Matrix; G : Real_Vector; A : Real_Matrix; X, Multipliers, D : Real_Vector)
   is
      One      : constant Valid_Big_Real := To_Real (1);
      H_X      : constant Real_Vector := Product (H, X);
      Gradient : constant Real_Vector := Combination (H_X, G, One);
      Forces   : constant Real_Vector := Transposed_Product (A, Multipliers);
   begin
      Lemma_Dot_Combination (D, Gradient, H_X, G, One);
      Lemma_Dot_Combination (D, Residual (H, G, A, X, Multipliers), Gradient, Forces, One);
      Lemma_Exchange (A, Multipliers, D);
      Lemma_Dot_Order (Forces, D);
   end Lemma_Dot_Residual;

   --  A limit with a multiplier is at Value after the move, and Other is on the other side of it.
   procedure Lemma_Sign (Value, Other, Multiplier : Valid_Big_Real; Limits : Limit_Pair)
   with
     Global => null,
     Pre    =>
       (if Multiplier > To_Real (0) then Limits.Has_Upper)
       and then (if Multiplier < To_Real (0) then Limits.Has_Lower)
       and then Is_Within (Other, Moved (Limits, Value, Multiplier)),
     Post   => Multiplier * (Value - Other) >= To_Real (0);

   procedure Lemma_Sign (Value, Other, Multiplier : Valid_Big_Real; Limits : Limit_Pair) is null;

   --  Multipliers' A (X - Z) >= 0 for each point Z within the moved limits. This is complementarity.
   procedure Lemma_Signs (A : Real_Matrix; Limits : Limit_Pairs; X, Multipliers, Z : Real_Vector)
   with
     Global => null,
     Pre    =>
       Is_Based (A)
       and then Has_Size (Limits, A'Last (1))
       and then Has_Size (X, A'Last (2))
       and then Has_Size (Multipliers, A'Last (1))
       and then Has_Size (Z, A'Last (2))
       and then Have_Limits (Multipliers, Limits)
       and then Is_Feasible (A, Moved_Limits (A, Limits, X, Multipliers), Z),
     Post   => Dot (Multipliers, Product (A, Difference (X, Z))) >= To_Real (0);

   procedure Lemma_Signs (A : Real_Matrix; Limits : Limit_Pairs; X, Multipliers, Z : Real_Vector) is
      A_D : constant Real_Vector := Product (A, Difference (X, Z));
   begin
      Lemma_Product_Combination (A, Difference (X, Z), X, Z, To_Real (-1));
      for Limit in 1 .. A'Last (1) loop
         Lemma_Sign
           (Row_Dot (A, Limit, X, A'Last (2)), Row_Dot (A, Limit, Z, A'Last (2)), Multipliers (Limit), Limits (Limit));
         pragma Assert (A_D (Limit) = Row_Dot (A, Limit, X, A'Last (2)) - Row_Dot (A, Limit, Z, A'Last (2)));
         pragma
           Loop_Invariant (for all Done in 1 .. Limit => Multipliers (Done) * A_D (Done) >= To_Real (0));
      end loop;
      Lemma_No_Negative_Term (Multipliers, A_D);
   end Lemma_Signs;

   --  Theorem 1

   procedure Theorem_1
     (H              : Real_Matrix;
      G              : Real_Vector;
      A              : Real_Matrix;
      Limits         : Limit_Pairs;
      X, Multipliers : Real_Vector;
      Z              : Real_Vector)
   is
      One     : constant Valid_Big_Real := To_Real (1);
      R       : constant Real_Vector := Residual (H, G, A, X, Multipliers);
      Changed : constant Real_Vector := Difference (G, R);
      D       : constant Real_Vector := Difference (Z, X);
      Back    : constant Real_Vector := Difference (X, Z);
   begin
      Lemma_Objective_On_Line (H, Changed, Z, X, D, One);
      Lemma_Dot_Residual (H, G, A, X, Multipliers, Back);
      Lemma_Signs (A, Limits, X, Multipliers, Z);

      --  The slope in the direction D is the opposite of the slope in the direction Back.
      Lemma_Opposite_Slope (H, Changed, X, D, Back);
      Lemma_Dot_Combination (Back, Changed, G, R, To_Real (-1));
      pragma Assert (Slope (H, Changed, X, Back) + Dot (Multipliers, Product (A, Back)) = To_Real (0));
   end Theorem_1;

   --  Theorem 2

   --  The values along the line from Y to X: Slope_Y is the slope at Y, and Square is |X - Y|². The lemma sees only
   --  real numbers.
   procedure Lemma_Negative_Slope
     (Slope_Y, Along_Residual, Along_H, Square, Residual_Square, Curvature, Distance : Valid_Big_Real)
   with
     Global => null,
     Pre    =>
       Curvature > To_Real (0)
       and then Slope_Y <= Along_Residual - Along_H
       and then Curvature * Square <= Along_H
       and then (if Curvature * Square <= Along_Residual
                 then Curvature * Curvature * Square <= Residual_Square)
       and then Residual_Square <= (Distance * Curvature) * (Distance * Curvature)
       and then Square > Distance * Distance,
     Post   => Slope_Y < To_Real (0);

   procedure Lemma_Negative_Slope
     (Slope_Y, Along_Residual, Along_H, Square, Residual_Square, Curvature, Distance : Valid_Big_Real) is
   begin
      pragma Assert (Curvature * Curvature > To_Real (0));
      pragma Assert ((Curvature * Curvature) * Square > (Curvature * Curvature) * (Distance * Distance));
      pragma
        Assert
          ((Distance * Curvature) * (Distance * Curvature) = (Curvature * Curvature) * (Distance * Distance));
   end Lemma_Negative_Slope;

   --  The step to the minimum of the objective on the line, but not past X.
   procedure Lemma_Better_Step (Slope_Y, Along_H : Valid_Big_Real; Step : out Valid_Big_Real)
   with
     Global => null,
     Pre    => Slope_Y < To_Real (0) and then Along_H > To_Real (0),
     Post   =>
       Step > To_Real (0)
       and then Step <= To_Real (1)
       and then Step * Slope_Y + Step * Step * Along_H / To_Real (2) < To_Real (0);

   procedure Lemma_Better_Step (Slope_Y, Along_H : Valid_Big_Real; Step : out Valid_Big_Real) is
   begin
      if -Slope_Y >= Along_H then
         Step := To_Real (1);
      else
         Step := -Slope_Y / Along_H;
         pragma Assert (Step * Along_H = -Slope_Y);
         pragma Assert (Step * Step * Along_H = Step * (Step * Along_H));
         pragma Assert (Step * Slope_Y < To_Real (0));
      end if;
   end Lemma_Better_Step;

   --  A value between two values that are within the limits is also within the limits.
   procedure Lemma_Between (From, To, Step : Valid_Big_Real; Limits : Limit_Pair)
   with
     Global => null,
     Pre    =>
       Is_Within (From, Limits)
       and then Is_Within (To, Limits)
       and then Step >= To_Real (0)
       and then Step <= To_Real (1),
     Post   => Is_Within (From + Step * (To - From), Limits);

   procedure Lemma_Between (From, To, Step : Valid_Big_Real; Limits : Limit_Pair) is
      Rest : constant Valid_Big_Real := To_Real (1) - Step;
   begin
      pragma Assert (From + Step * (To - From) = Rest * From + Step * To);
      if Limits.Has_Lower then
         pragma Assert (Rest * From >= Rest * Limits.Lower);
         pragma Assert (Step * To >= Step * Limits.Lower);
         pragma Assert (Rest * Limits.Lower + Step * Limits.Lower = Limits.Lower);
      end if;
      if Limits.Has_Upper then
         pragma Assert (Rest * From <= Rest * Limits.Upper);
         pragma Assert (Step * To <= Step * Limits.Upper);
         pragma Assert (Rest * Limits.Upper + Step * Limits.Upper = Limits.Upper);
      end if;
   end Lemma_Between;

   --  The points within the limits are a convex set.
   procedure Lemma_Feasible_Line
     (A : Real_Matrix; Limits : Limit_Pairs; Z, Y, X, D : Real_Vector; Step : Valid_Big_Real)
   with
     Global => null,
     Pre    =>
       Is_Based (A)
       and then Has_Size (Limits, A'Last (1))
       and then Has_Size (X, A'Last (2))
       and then Has_Size (Y, A'Last (2))
       and then Has_Size (Z, A'Last (2))
       and then Has_Size (D, A'Last (2))
       and then Is_Combination (D, X, Y, To_Real (-1))
       and then Is_Combination (Z, Y, D, Step)
       and then Step >= To_Real (0)
       and then Step <= To_Real (1)
       and then Is_Feasible (A, Limits, X)
       and then Is_Feasible (A, Limits, Y),
     Post   => Is_Feasible (A, Limits, Z);

   procedure Lemma_Feasible_Line
     (A : Real_Matrix; Limits : Limit_Pairs; Z, Y, X, D : Real_Vector; Step : Valid_Big_Real)
   is
      Count : constant Size := A'Last (2);
   begin
      Lemma_Product_Combination (A, D, X, Y, To_Real (-1));
      Lemma_Product_Combination (A, Z, Y, D, Step);
      for Limit in 1 .. A'Last (1) loop
         Lemma_Between (Row_Dot (A, Limit, Y, Count), Row_Dot (A, Limit, X, Count), Step, Limits (Limit));
         pragma Assert (Product (A, D) (Limit) = Row_Dot (A, Limit, X, Count) - Row_Dot (A, Limit, Y, Count));
         pragma
           Assert (Product (A, Z) (Limit) = Row_Dot (A, Limit, Y, Count) + Step * Product (A, D) (Limit));
         pragma
           Loop_Invariant
             (for all Done in 1 .. Limit => Is_Within (Row_Dot (A, Done, Z, Count), Limits (Done)));
      end loop;
   end Lemma_Feasible_Line;

   --  X is within its moved limits.
   procedure Lemma_Feasible_Solution (A : Real_Matrix; Limits : Limit_Pairs; X, Multipliers : Real_Vector)
   with
     Global => null,
     Pre    =>
       Is_Based (A)
       and then Has_Size (Limits, A'Last (1))
       and then Has_Size (X, A'Last (2))
       and then Has_Size (Multipliers, A'Last (1)),
     Post   => Is_Feasible (A, Moved_Limits (A, Limits, X, Multipliers), X);

   procedure Lemma_Feasible_Solution (A : Real_Matrix; Limits : Limit_Pairs; X, Multipliers : Real_Vector) is null;

   procedure Theorem_2
     (H                   : Real_Matrix;
      G                   : Real_Vector;
      A                   : Real_Matrix;
      Limits              : Limit_Pairs;
      X, Multipliers      : Real_Vector;
      Curvature, Distance : Valid_Big_Real;
      Y                   : Real_Vector;
      Better              : out Real_Vector)
   is
      R       : constant Real_Vector := Residual (H, G, A, X, Multipliers);
      D       : constant Real_Vector := Difference (X, Y);
      Along_H : constant Valid_Big_Real := Curvature_Along (H, D);
      Slope_Y : constant Valid_Big_Real := Slope (H, G, Y, D);
      Step    : Valid_Big_Real;
   begin
      --  Slope_Y = R' D - D' H D - Multipliers' A D
      Lemma_Dot_Residual (H, G, A, X, Multipliers, D);
      Lemma_Slope_Change (H, G, X, Y, D);
      Lemma_Signs (A, Limits, X, Multipliers, Y);
      Lemma_Dot_Order (D, R);

      if Curvature * Dot (D, D) <= Dot (R, D) then
         Lemma_Length (R, D, Curvature);
      end if;
      Lemma_Negative_Slope (Slope_Y, Dot (R, D), Along_H, Dot (D, D), Dot (R, R), Curvature, Distance);

      pragma Assert (Distance * Distance >= To_Real (0));
      pragma Assert (Curvature * Dot (D, D) > To_Real (0));
      Lemma_Better_Step (Slope_Y, Along_H, Step);
      Better := Combination (Y, D, Step);
      Lemma_Objective_On_Line (H, G, Better, Y, D, Step);

      Lemma_Feasible_Solution (A, Limits, X, Multipliers);
      Lemma_Feasible_Line (A, Moved_Limits (A, Limits, X, Multipliers), Better, Y, X, D, Step);
   end Theorem_2;

end Theory.Theorems;
