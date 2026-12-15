#include <array>
#include <cassert>
#include <cmath>
#include <optional>
#include <ranges>

namespace la {

template <std::size_t N> struct Vector {
  std::array<double, N> data{};

  [[nodiscard]] constexpr Vector operator+(const Vector &other) const noexcept {
    Vector res{};

    for (auto &&[a, b, sum] : std::views::zip(data, other.data, res.data))
      sum = a + b;

    return res;
  }

  [[nodiscard]] constexpr Vector operator-(const Vector &other) const noexcept {
    Vector res{};

    for (auto &&[a, b, diff] : std::views::zip(data, other.data, res.data))
      diff = a - b;

    return res;
  }

  [[nodiscard]] constexpr Vector operator*(double scalar) const noexcept {
    Vector res{};

    for (auto &&[a, prod] : std::views::zip(data, res.data)) prod = a * scalar;

    return res;
  }

  [[nodiscard]] friend constexpr Vector operator*(double scalar,
                                                  const Vector &v) noexcept {
    return v * scalar;
  }

  [[nodiscard]] constexpr Vector operator-() const noexcept {
    return *this * -1.0;
  }

  [[nodiscard]] constexpr double Dot(const Vector &other) const noexcept {
    double sum = 0;

    for (auto &&[a, b] : std::views::zip(data, other.data)) sum += a * b;

    return sum;
  }

  [[nodiscard]] constexpr double SqNorm() const noexcept { return Dot(*this); }

  [[nodiscard]] constexpr double Norm() const noexcept {
    return std::sqrt(SqNorm());
  }

  [[nodiscard]] std::optional<Vector> Normalize() const noexcept {
    const auto norm = Norm();

    if (norm == 0) return std::nullopt;

    return *this * (1.0 / norm);
  }

  [[nodiscard]] bool IsOrthogonal(const Vector &other,
                                  double eps = 1e-12) const noexcept {
    return std::abs(Dot(other)) <= eps * Norm() * other.Norm();
  }

  [[nodiscard]] constexpr std::optional<Vector>
  Project(const Vector &other) const noexcept {
    const auto denom = other.SqNorm();

    if (denom == 0) return std::nullopt;

    return other * (Dot(other) / denom);
  }

  [[nodiscard]] constexpr std::optional<Vector>
  Reject(const Vector &other) const noexcept {
    const auto proj = Project(other);

    if (!proj) return std::nullopt;

    return *this - *proj;
  }

  constexpr bool operator==(const Vector &) const = default;
};

template <std::size_t Rows, std::size_t Cols> struct Matrix {
  std::array<double, Rows * Cols> data{};

  constexpr double &operator[](std::size_t row, std::size_t col) noexcept {
    assert(row < Rows && col < Cols);
    return data[row * Cols + col];
  }

  constexpr double operator[](std::size_t row, std::size_t col) const noexcept {
    assert(row < Rows && col < Cols);
    return data[row * Cols + col];
  }

  [[nodiscard]] static constexpr Matrix Identity() noexcept
    requires(Rows == Cols)
  {
    Matrix res{};

    for (std::size_t i = 0; i < Rows; ++i) res[i, i] = 1;

    return res;
  }

  [[nodiscard]] constexpr double Trace() const noexcept
    requires(Rows == Cols)
  {
    double sum = 0;

    for (std::size_t i = 0; i < Rows; ++i) sum += (*this)[i, i];

    return sum;
  }

  [[nodiscard]] constexpr double Det() const noexcept
    requires(Rows == Cols)
  {
    if constexpr (Rows == 2) {
      const auto &[a, b, c, d] = data;

      return a * d - b * c;
    }

    auto m = *this;
    double det = 1;

    for (std::size_t k = 0; k < Rows; ++k) {
      const auto pivot = m.PivotRow(k);

      if (m[pivot, k] == 0) return 0;

      if (pivot != k) {
        for (auto j = k; j < Cols; ++j) std::swap(m[k, j], m[pivot, j]);

        det = -det;
      }

      det *= m[k, k];

      for (auto i = k + 1; i < Rows; ++i) {
        const auto factor = m[i, k] / m[k, k];

        for (auto j = k + 1; j < Cols; ++j) m[i, j] -= factor * m[k, j];
      }
    }

    return det;
  }

  [[nodiscard]] constexpr std::optional<Matrix> Inverse() const noexcept
    requires(Rows == Cols)
  {
    auto m = *this;
    auto inv = Identity();

    for (std::size_t k = 0; k < Rows; ++k) {
      const auto pivot = m.PivotRow(k);

      if (m[pivot, k] == 0) return std::nullopt;

      if (pivot != k)
        for (std::size_t j = 0; j < Cols; ++j) {
          std::swap(m[k, j], m[pivot, j]);
          std::swap(inv[k, j], inv[pivot, j]);
        }

      const auto scale = m[k, k];

      for (std::size_t j = 0; j < Cols; ++j) {
        m[k, j] /= scale;
        inv[k, j] /= scale;
      }

      for (std::size_t i = 0; i < Rows; ++i) {
        if (i == k) continue;

        const auto factor = m[i, k];

        for (std::size_t j = 0; j < Cols; ++j) {
          m[i, j] -= factor * m[k, j];
          inv[i, j] -= factor * inv[k, j];
        }
      }
    }

    return inv;
  }

  [[nodiscard]] constexpr std::optional<Vector<Cols>>
  Solve(Vector<Rows> b) const noexcept
    requires(Rows == Cols)
  {
    auto m = *this;

    for (std::size_t k = 0; k < Rows; ++k) {
      const auto pivot = m.PivotRow(k);

      if (m[pivot, k] == 0) return std::nullopt;

      if (pivot != k) {
        for (auto j = k; j < Cols; ++j) std::swap(m[k, j], m[pivot, j]);

        std::swap(b.data[k], b.data[pivot]);
      }

      for (auto i = k + 1; i < Rows; ++i) {
        const auto factor = m[i, k] / m[k, k];

        for (auto j = k + 1; j < Cols; ++j) m[i, j] -= factor * m[k, j];

        b.data[i] -= factor * b.data[k];
      }
    }

    for (auto i = Rows; i > 0;) {
      --i;

      for (auto j = i + 1; j < Cols; ++j) b.data[i] -= m[i, j] * b.data[j];

      b.data[i] /= m[i, i];
    }

    return b;
  }

  [[nodiscard]] constexpr Matrix<Cols, Rows> Transpose() const noexcept {
    Matrix<Cols, Rows> res{};

    for (std::size_t i = 0; i < Rows; ++i)
      for (std::size_t j = 0; j < Cols; ++j) res[j, i] = (*this)[i, j];

    return res;
  }

  [[nodiscard]] constexpr Matrix<Cols, Rows> T() const noexcept {
    return Transpose();
  }

  [[nodiscard]] constexpr Matrix operator+(const Matrix &other) const noexcept {
    Matrix res{};

    for (auto &&[a, b, sum] : std::views::zip(data, other.data, res.data))
      sum = a + b;

    return res;
  }

  [[nodiscard]] constexpr Matrix operator*(double scalar) const noexcept {
    Matrix res{};

    for (auto &&[a, prod] : std::views::zip(data, res.data)) prod = a * scalar;

    return res;
  }

  [[nodiscard]] friend constexpr Matrix operator*(double scalar,
                                                  const Matrix &m) noexcept {
    return m * scalar;
  }

  [[nodiscard]] constexpr Vector<Rows>
  operator*(const Vector<Cols> &v) const noexcept {
    Vector<Rows> res{};

    for (std::size_t i = 0; i < Rows; ++i)
      for (std::size_t j = 0; j < Cols; ++j)
        res.data[i] += (*this)[i, j] * v.data[j];

    return res;
  }

  template <std::size_t K>
  [[nodiscard]] constexpr Matrix<Rows, K>
  operator*(const Matrix<Cols, K> &other) const noexcept {
    Matrix<Rows, K> res{};

    for (std::size_t i = 0; i < Rows; ++i)
      for (std::size_t k = 0; k < Cols; ++k) {
        const auto a = (*this)[i, k];

        for (std::size_t j = 0; j < K; ++j) res[i, j] += a * other[k, j];
      }

    return res;
  }

  constexpr bool operator==(const Matrix &) const = default;

private:
  [[nodiscard]] constexpr std::size_t PivotRow(std::size_t k) const noexcept {
    auto pivot = k;

    for (auto i = k + 1; i < Rows; ++i)
      if (std::abs((*this)[i, k]) > std::abs((*this)[pivot, k])) pivot = i;

    return pivot;
  }
};

template <std::size_t N> inline constexpr auto I = Matrix<N, N>::Identity();

} // namespace la

#ifdef LA_TESTS

#include <gtest/gtest.h>

TEST(Vector, Add) {
  const la::Vector<3> a{1, 2, 3};
  const la::Vector<3> b{4, 5, 6};

  EXPECT_EQ(a + b, (la::Vector<3>{5, 7, 9}));
  EXPECT_EQ(a + la::Vector<3>{}, a);
}

TEST(Vector, Sub) {
  const la::Vector<3> a{1, 2, 3};
  const la::Vector<3> b{4, 5, 6};

  EXPECT_EQ(b - a, (la::Vector<3>{3, 3, 3}));
  EXPECT_EQ(a - a, la::Vector<3>{});
}

TEST(Vector, ScalarMul) {
  const la::Vector<3> a{1, 2, 3};

  EXPECT_EQ(a * 2, (la::Vector<3>{2, 4, 6}));
  EXPECT_EQ(2 * a, a * 2);
  EXPECT_EQ(a * 0, la::Vector<3>{});
  EXPECT_EQ(a * 1, a);
}

TEST(Vector, AdditiveInverse) {
  const la::Vector<3> a{1, 2, 3};

  EXPECT_EQ(-a, (la::Vector<3>{-1, -2, -3}));
  EXPECT_EQ(a + (-a), la::Vector<3>{});
}

TEST(Vector, Projection) {
  const la::Vector<2> a{3, 1};
  const la::Vector<2> b{2, 2};

  const auto p = a.Project(b);
  const auto r = a.Reject(b);

  ASSERT_TRUE(p.has_value());
  ASSERT_TRUE(r.has_value());
  EXPECT_EQ(*p, (la::Vector<2>{2, 2}));
  EXPECT_EQ(*r, (la::Vector<2>{1, -1}));
  EXPECT_EQ(*p + *r, a);
  EXPECT_DOUBLE_EQ(p->Dot(*r), 0.0);
}

TEST(Matrix, Transpose) {
  const la::Matrix<2, 3> a{1, 2, 3, 4, 5, 6};
  const la::Matrix<3, 2> expected{1, 4, 2, 5, 3, 6};

  EXPECT_DOUBLE_EQ((a[1, 2]), 6.0);
  EXPECT_EQ(a.Transpose(), expected);
  EXPECT_EQ(a.Transpose().Transpose(), a);
}

TEST(Vector, Norm) {
  const la::Vector<2> v{3, 4};

  EXPECT_DOUBLE_EQ(v.Norm(), 5.0);
}

TEST(Vector, Normalize) {
  const la::Vector<2> v{3, 4};
  const auto unit = v.Normalize();

  ASSERT_TRUE(unit.has_value());

  EXPECT_DOUBLE_EQ(unit->data[0], 0.6);
  EXPECT_DOUBLE_EQ(unit->data[1], 0.8);
}

TEST(Vector, ZeroHasNoDirection) {
  EXPECT_FALSE(la::Vector<2>{}.Normalize().has_value());
}

TEST(Vector, Orthogonal) {
  constexpr la::Vector<2> a{1, 0};
  constexpr la::Vector<2> b{0, 1};

  EXPECT_TRUE(a.IsOrthogonal(b));
  EXPECT_FALSE(a.IsOrthogonal(a));
}

TEST(Vector, ProjectOntoZero) {
  constexpr la::Vector<2> a{3, 4};

  EXPECT_FALSE(a.Project({}).has_value());
  EXPECT_FALSE(a.Reject({}).has_value());
}

TEST(Matrix, Add) {
  const la::Matrix<2, 2> a{1, 2, 3, 4};
  const la::Matrix<2, 2> b{5, 6, 7, 8};

  EXPECT_EQ(a + b, (la::Matrix<2, 2>{6, 8, 10, 12}));
  EXPECT_EQ(a + b, b + a);
  EXPECT_EQ(a + decltype(a){}, a);
}

TEST(Matrix, ScalarMul) {
  const la::Matrix<2, 2> a{1, 2, 3, 4};

  EXPECT_EQ(a * 2, (la::Matrix<2, 2>{2, 4, 6, 8}));
  EXPECT_EQ(2 * a, a * 2);
  EXPECT_EQ(a * 0, (la::Matrix<2, 2>{}));
  EXPECT_EQ(a * 1, a);
}

TEST(Matrix, VectorMul) {
  const la::Matrix<2, 3> a{1, 2, 3, 4, 5, 6};
  const la::Vector<3> v{1, 2, 3};

  EXPECT_EQ(a * v, (la::Vector<2>{14, 32}));
  EXPECT_EQ(a * la::Vector<3>{}, la::Vector<2>{});
}

TEST(Matrix, MatrixMul) {
  const la::Matrix<2, 3> a{1, 2, 3, 4, 5, 6};
  const la::Matrix<3, 2> b{7, 8, 9, 10, 11, 12};

  EXPECT_EQ(a * b, (la::Matrix<2, 2>{58, 64, 139, 154}));
  EXPECT_EQ((a * b).Transpose(), b.Transpose() * a.Transpose());
}

TEST(Matrix, Identity) {
  const la::Matrix<3, 3> expected{1, 0, 0, 0, 1, 0, 0, 0, 1};

  EXPECT_EQ(la::I<3>, expected);
  EXPECT_EQ(la::I<3>.T(), la::I<3>);
  EXPECT_EQ(la::I<3> * la::I<3>, la::I<3>);
}

TEST(Matrix, IdentityMul) {
  const la::Matrix<2, 3> a{1, 2, 3, 4, 5, 6};

  EXPECT_EQ(la::I<2> * a, a);
  EXPECT_EQ(a * la::I<3>, a);
}

TEST(Matrix, Trace) {
  const la::Matrix<3, 3> a{2, 2, 3, 4, 5, 6, 7, 8, 9};

  EXPECT_DOUBLE_EQ(a.Trace(), 16);
  EXPECT_DOUBLE_EQ(a.T().Trace(), a.Trace());
  EXPECT_DOUBLE_EQ(la::I<3>.Trace(), 3);
}

TEST(Matrix, Determinant) {
  const la::Matrix<2, 2> a{1, 2, 3, 4};

  EXPECT_DOUBLE_EQ(a.Det(), -2);
  EXPECT_DOUBLE_EQ(a.T().Det(), a.Det());
  EXPECT_DOUBLE_EQ(la::I<2>.Det(), 1);
}

TEST(Matrix, DetOne) {
  const la::Matrix<1, 1> a{-7};

  EXPECT_DOUBLE_EQ(a.Det(), -7);
}

TEST(Matrix, DetPivot) {
  const la::Matrix<3, 3> a{0, 2, 1, 4, 1, 0, 2, 0, 3};

  EXPECT_DOUBLE_EQ(a.Det(), -26);
}

TEST(Matrix, DetSingular) {
  const la::Matrix<3, 3> a{1, 2, 3, 2, 4, 6, 0, 1, 1};

  EXPECT_DOUBLE_EQ(a.Det(), 0);
}

TEST(Matrix, Singular) {
  const la::Matrix<2, 2> a{1, 2, 2, 4};

  EXPECT_DOUBLE_EQ(a.Det(), 0);
}

TEST(Matrix, DeterminantProduct) {
  const la::Matrix<2, 2> a{1, 2, 3, 4};
  const la::Matrix<2, 2> b{5, 6, 7, 8};

  EXPECT_DOUBLE_EQ((a * b).Det(), a.Det() * b.Det());
}

TEST(Matrix, InversePivot) {
  const la::Matrix<3, 3> a{0, 2, 1, 4, 1, 0, 2, 0, 3};

  const auto inv = a.Inverse();

  ASSERT_TRUE(inv.has_value());

  const auto product = a * *inv;

  for (std::size_t i = 0; i < 3; ++i)
    for (std::size_t j = 0; j < 3; ++j)
      EXPECT_NEAR((product[i, j]), (la::I<3>[i, j]), 1e-12);
}

TEST(Matrix, InverseSingular) {
  const la::Matrix<2, 2> a{1, 2, 2, 4};

  EXPECT_FALSE(a.Inverse().has_value());
}

TEST(Matrix, SolvePivot) {
  const la::Matrix<3, 3> a{0, 2, 1, 4, 1, 0, 2, 0, 3};
  const la::Vector<3> b{7, 6, 11};

  const auto x = a.Solve(b);

  ASSERT_TRUE(x.has_value());

  EXPECT_NEAR(x->data[0], 1, 1e-12);
  EXPECT_NEAR(x->data[1], 2, 1e-12);
  EXPECT_NEAR(x->data[2], 3, 1e-12);

  EXPECT_LT((a * *x - b).Norm(), 1e-12);
}

TEST(Matrix, SolveSingular) {
  const la::Matrix<2, 2> a{1, 2, 2, 4};

  EXPECT_FALSE(a.Solve({3, 6}).has_value());
  EXPECT_FALSE(a.Solve({3, 7}).has_value());
}

#endif
