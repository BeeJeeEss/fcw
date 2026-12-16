// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "fcw_core/ttc.h"

#include "gtest/gtest.h"

namespace fcw {
namespace core {
namespace {

// REQ-01
TEST(TtcTest, ComputesDistanceDividedByClosingSpeed) {
  constexpr struct {
    double distance_m;
    double rel_speed_mps;
    double expected_ttc_s;
  } kCases[] = {
      {40.0, -10.0, 4.0}, {30.0, -20.0, 1.5}, {10.0, -3.0, 10.0 / 3.0}};

  for (const auto& test : kCases) {
    SCOPED_TRACE(test.distance_m);
    const Ttc ttc = ComputeTtc(test.distance_m, test.rel_speed_mps);
    ASSERT_TRUE(ttc.has_ttc);
    EXPECT_NEAR(ttc.ttc_s, test.expected_ttc_s, test.expected_ttc_s * 1e-9);
  }
}

// REQ-02
TEST(TtcTest, OmitsTtcAtAndAboveMinimumClosingSpeedBoundary) {
  constexpr double kSpeedsMps[] = {5.0, 0.0, -0.05, -0.0999, -0.1};
  for (double rel_speed_mps : kSpeedsMps) {
    SCOPED_TRACE(rel_speed_mps);
    EXPECT_FALSE(ComputeTtc(40.0, rel_speed_mps).has_ttc);
  }
}

// REQ-01, REQ-02
TEST(TtcTest, ComputesTtcJustBeyondMinimumClosingSpeed) {
  constexpr double kExpectedTtcS = 40.0 / 0.1001;
  const Ttc ttc = ComputeTtc(40.0, -0.1001);
  ASSERT_TRUE(ttc.has_ttc);
  EXPECT_NEAR(ttc.ttc_s, kExpectedTtcS, kExpectedTtcS * 1e-9);
}

// REQ-03
TEST(TtcTest, ZeroDistanceWhenClosingOrStationaryGivesZeroTtc) {
  constexpr double kSpeedsMps[] = {-5.0, -0.05, 0.0};
  for (double rel_speed_mps : kSpeedsMps) {
    SCOPED_TRACE(rel_speed_mps);
    const Ttc ttc = ComputeTtc(0.0, rel_speed_mps);
    ASSERT_TRUE(ttc.has_ttc);
    EXPECT_DOUBLE_EQ(ttc.ttc_s, 0.0);
  }
}

// REQ-03
TEST(TtcTest, ZeroDistanceWhenSeparatingHasNoTtc) {
  EXPECT_FALSE(ComputeTtc(0.0, 5.0).has_ttc);
}

}  // namespace
}  // namespace core
}  // namespace fcw
