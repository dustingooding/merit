/// The dimensions of a [`Matrix`].
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Shape {
    /// The number of rows.
    pub rows: usize,
    /// The number of columns.
    pub columns: usize,
}

/// A view of a matrix that knows the order of its elements in memory.
///
/// There is no conversion from a slice, because the caller must state the order.
#[derive(Clone, Copy, Debug)]
pub struct Matrix<'a> {
    elements: &'a [f64],
    shape: Shape,
    has_adjacent_rows: bool,
}

impl<'a> Matrix<'a> {
    /// A matrix without elements, for a problem without forms.
    pub const EMPTY: Matrix<'static> = Matrix::by_rows(&[], Shape { rows: 0, columns: 0 });

    /// The elements of a row are adjacent, as in a C array and in `ndarray` by default.
    ///
    /// [`Checker::verify`](crate::Checker::verify) examines the number of elements.
    pub const fn by_rows(elements: &'a [f64], shape: Shape) -> Self {
        Self { elements, shape, has_adjacent_rows: true }
    }

    /// The elements of a column are adjacent, as in `nalgebra` and Fortran.
    ///
    /// [`Checker::verify`](crate::Checker::verify) examines the number of elements.
    pub const fn by_columns(elements: &'a [f64], shape: Shape) -> Self {
        Self { elements, shape, has_adjacent_rows: false }
    }

    /// The same elements, with rows and columns exchanged. This makes no copy.
    pub const fn transposed(self) -> Self {
        Self {
            elements: self.elements,
            shape: Shape { rows: self.shape.columns, columns: self.shape.rows },
            has_adjacent_rows: !self.has_adjacent_rows,
        }
    }

    /// True if the matrix has this shape, and the number of its elements agrees with it.
    pub(crate) fn has_shape(&self, shape: Shape) -> bool {
        if shape.rows == 0 || shape.columns == 0 {
            self.elements.is_empty()
        } else {
            self.shape == shape && self.elements.len() == shape.rows * shape.columns
        }
    }

    /// The elements in row-major order, if they have this order in memory.
    pub(crate) fn adjacent_rows(&self) -> Option<&'a [f64]> {
        self.has_adjacent_rows.then_some(self.elements)
    }

    pub(crate) fn at(&self, row: usize, column: usize) -> f64 {
        let index =
            if self.has_adjacent_rows { row * self.shape.columns + column } else { column * self.shape.rows + row };
        self.elements[index]
    }
}
