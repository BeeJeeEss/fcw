// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "fcw_core/object_validator.h"

#include <limits>

#include "gtest/gtest.h"

namespace fcw {
namespace core {
namespace {

constexpr double kNaN = std::numeric_limits<double>::quiet_NaN();
constexpr double kInfinity = std::numeric_limits<double>::infinity();

// REQ-10
TEST(ObjectValidatorTest, RejectsNonFiniteAndNegativeDistances) {
  constexpr double kDistancesM[] = {kNaN, kInfinity, -kInfinity, -0.01};
  for (double distance_m : kDistancesM) {
    SCOPED_TRACE(distance_m);
    const auto result = ValidateObject({1, distance_m, -10.0, 100});
    ASSERT_FALSE(result.HasValue());
    EXPECT_EQ(result.Error(), FcwError::kInvalidDistance);
  }
}

// REQ-10
TEST(ObjectValidatorTest, ClassifiesDistancesAtAndAroundRangeLimit) {
  constexpr double kInRangeDistancesM[] = {0.0, 199.99, 200.0};
  for (double distance_m : kInRangeDistancesM) {
    SCOPED_TRACE(distance_m);
    const auto result = ValidateObject({1, distance_m, -10.0, 100});
    ASSERT_TRUE(result.HasValue());
    EXPECT_EQ(result.Value(), ObjectRange::kInRange);
  }

  const auto result = ValidateObject({1, 200.01, -10.0, 100});
  ASSERT_TRUE(result.HasValue());
  EXPECT_EQ(result.Value(), ObjectRange::kOutOfRange);
}

// REQ-10
TEST(ObjectValidatorTest, AcceptsBothSignsAtRelativeSpeedLimit) {
  constexpr double kSpeedsMps[] = {-50.0, -49.99, 49.99, 50.0};
  for (double rel_speed_mps : kSpeedsMps) {
    SCOPED_TRACE(rel_speed_mps);
    const auto result = ValidateObject({1, 100.0, rel_speed_mps, 100});
    ASSERT_TRUE(result.HasValue());
    EXPECT_EQ(result.Value(), ObjectRange::kInRange);
  }
}

// REQ-10
TEST(ObjectValidatorTest, RejectsNonFiniteAndExcessiveRelativeSpeeds) {
  constexpr double kSpeedsMps[] = {kNaN, kInfinity, -kInfinity, -50.01, 50.01};
  for (double rel_speed_mps : kSpeedsMps) {
    SCOPED_TRACE(rel_speed_mps);
    const auto result = ValidateObject({1, 100.0, rel_speed_mps, 100});
    ASSERT_FALSE(result.HasValue());
    EXPECT_EQ(result.Error(), FcwError::kInvalidRelSpeed);
  }
}

// REQ-11
TEST(ObjectValidatorTest, ClassifiesQualityAtAndAroundLimits) {
  const auto low = ValidateObject({1, 100.0, -10.0, 49});
  ASSERT_FALSE(low.HasValue());
  EXPECT_EQ(low.Error(), FcwError::kLowQuality);

  constexpr std::uint8_t kAllowedQualitiesPct[] = {50, 51, 99, 100};
  for (auto quality_pct : kAllowedQualitiesPct) {
    SCOPED_TRACE(static_cast<int>(quality_pct));
    const auto result = ValidateObject({1, 100.0, -10.0, quality_pct});
    ASSERT_TRUE(result.HasValue());
    EXPECT_EQ(result.Value(), ObjectRange::kInRange);
  }

  const auto invalid = ValidateObject({1, 100.0, -10.0, 101});
  ASSERT_FALSE(invalid.HasValue());
  EXPECT_EQ(invalid.Error(), FcwError::kInvalidQuality);
}

// REQ-10, REQ-11
TEST(ObjectValidatorTest, ReportsFirstErrorBeforeClassifyingRange) {
  constexpr struct {
    RadarObject object;
    FcwError expected;
  } kCases[] = {
      {{1, -0.01, kNaN, 101}, FcwError::kInvalidDistance},
      {{2, 200.01, kNaN, 101}, FcwError::kInvalidRelSpeed},
      {{3, 200.01, 50.01, 100}, FcwError::kInvalidRelSpeed},
      {{4, 200.01, -10.0, 101}, FcwError::kInvalidQuality},
      {{5, 200.01, -10.0, 49}, FcwError::kLowQuality},
  };
  for (const auto& test : kCases) {
    SCOPED_TRACE(test.object.id);
    const auto result = ValidateObject(test.object);
    ASSERT_FALSE(result.HasValue());
    EXPECT_EQ(result.Error(), test.expected);
  }
}

}  // namespace
}  // namespace core
}  // namespace fcw
