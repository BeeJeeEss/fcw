// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "fcw_core/warning_logic.h"

#include <cstdint>
#include <limits>
#include <vector>

#include "gtest/gtest.h"

namespace fcw {
namespace core {
namespace {

using Level = WarningLevel;

constexpr double kNaN = std::numeric_limits<double>::quiet_NaN();
constexpr std::uint64_t kStartNs = 1'000'000'000;
constexpr std::uint64_t kCycleNs = 50'000'000;
constexpr std::uint64_t kTimeoutNs = 150'000'000;

ObjectList ListWithTtc(std::uint64_t timestamp_ns, double ttc_s) {
  // Przy zbliżaniu o 1 m/s odległość w m jest równa TTC w s.
  return {timestamp_ns, {{1, ttc_s, -1.0, 100}}};
}

void ExpectThreat(const Expected<WarningDecision, FcwError>& result,
                  std::uint32_t expected_id, double expected_ttc_s) {
  ASSERT_TRUE(result.HasValue());
  const auto& decision = result.Value();
  ASSERT_TRUE(decision.ttc.has_ttc);
  EXPECT_EQ(decision.id, expected_id);
  EXPECT_DOUBLE_EQ(decision.ttc.ttc_s, expected_ttc_s);
}

// REQ-04 (wartości w kontrakcie DriverWarning, model/fcw_types.arxml)
TEST(WarningLogicTest, WarningLevelValuesMatchContract) {
  EXPECT_EQ(static_cast<int>(Level::kNone), 0);
  EXPECT_EQ(static_cast<int>(Level::kPreliminary), 1);
  EXPECT_EQ(static_cast<int>(Level::kCollision), 2);
  EXPECT_EQ(static_cast<int>(Level::kUnavailable), 3);
}

// REQ-05
TEST(WarningLogicTest, EscalatesImmediatelyAtInclusiveThresholds) {
  constexpr struct {
    double ttc_s;
    Level expected;
  } kCases[] = {{4.01, Level::kNone},        {4.0, Level::kPreliminary},
                {3.99, Level::kPreliminary}, {3.01, Level::kPreliminary},
                {3.0, Level::kCollision},    {2.99, Level::kCollision},
                {2.0, Level::kCollision}};

  for (const auto& test : kCases) {
    SCOPED_TRACE(test.ttc_s);
    WarningLogic logic;
    const auto initial = logic.ProcessList(ListWithTtc(1, 5.0), kStartNs);
    ASSERT_TRUE(initial.HasValue());
    ASSERT_EQ(initial.Value().level, Level::kNone);

    const auto result =
        logic.ProcessList(ListWithTtc(2, test.ttc_s), kStartNs + kCycleNs);
    ASSERT_TRUE(result.HasValue());
    EXPECT_EQ(result.Value().level, test.expected);
    EXPECT_EQ(result.Value().previous_level, Level::kNone);
  }
}

// REQ-05, REQ-06
TEST(WarningLogicTest, EscalatesFromPreliminaryAtCollisionThreshold) {
  WarningLogic logic;
  const auto initial = logic.ProcessList(ListWithTtc(1, 3.4), kStartNs);
  ASSERT_TRUE(initial.HasValue());
  ASSERT_EQ(initial.Value().level, Level::kPreliminary);

  const auto result =
      logic.ProcessList(ListWithTtc(2, 3.0), kStartNs + kCycleNs);
  ASSERT_TRUE(result.HasValue());
  EXPECT_EQ(result.Value().level, Level::kCollision);
  EXPECT_EQ(result.Value().previous_level, Level::kPreliminary);
}

// REQ-06
TEST(WarningLogicTest, DeescalatesAtShiftedThresholdsWithoutRaisingLevel) {
  constexpr struct {
    double initial_ttc_s;
    Level initial_level;
    double ttc_s;
    Level expected;
  } kCases[] = {
      {3.0, Level::kCollision, 3.4, Level::kCollision},
      {3.0, Level::kCollision, 3.5, Level::kCollision},
      {3.0, Level::kCollision, 3.51, Level::kPreliminary},
      {3.0, Level::kCollision, 3.6, Level::kPreliminary},
      {3.0, Level::kCollision, 4.51, Level::kNone},
      {4.0, Level::kPreliminary, 4.49, Level::kPreliminary},
      {4.0, Level::kPreliminary, 4.5, Level::kPreliminary},
      {4.0, Level::kPreliminary, 4.51, Level::kNone},
  };

  for (const auto& test : kCases) {
    SCOPED_TRACE(::testing::Message()
                 << test.initial_ttc_s << " -> " << test.ttc_s);
    WarningLogic logic;
    const auto initial =
        logic.ProcessList(ListWithTtc(1, test.initial_ttc_s), kStartNs);
    ASSERT_TRUE(initial.HasValue());
    ASSERT_EQ(initial.Value().level, test.initial_level);

    const auto result =
        logic.ProcessList(ListWithTtc(2, test.ttc_s), kStartNs + kCycleNs);
    ASSERT_TRUE(result.HasValue());
    EXPECT_EQ(result.Value().level, test.expected);
    EXPECT_EQ(result.Value().previous_level, test.initial_level);
  }
}

// REQ-06, REQ-08, REQ-09
TEST(WarningLogicTest, ClearsCollisionImmediatelyWithoutThreat) {
  const ObjectList kLists[] = {
      {2, {}},
      {2, {{1, 10.0, 5.0, 100}, {2, 1.0, 1.0, 80}}},
      {2, {{1, 200.01, -50.0, 100}}},
  };

  for (const auto& list : kLists) {
    SCOPED_TRACE(::testing::PrintToString(list.objects));
    WarningLogic logic;
    const auto initial = logic.ProcessList(ListWithTtc(1, 2.0), kStartNs);
    ASSERT_TRUE(initial.HasValue());
    ASSERT_EQ(initial.Value().level, Level::kCollision);

    const auto result = logic.ProcessList(list, kStartNs + kCycleNs);
    ASSERT_TRUE(result.HasValue());
    EXPECT_EQ(result.Value().level, Level::kNone);
    EXPECT_EQ(result.Value().previous_level, Level::kCollision);
    EXPECT_FALSE(result.Value().ttc.has_ttc);
    EXPECT_FALSE(result.Value().exited_degradation);
    EXPECT_FALSE(logic.CheckTimeout(kStartNs + kCycleNs).degraded);
  }
}

// REQ-07, REQ-12, REQ-15
TEST(WarningLogicTest, FirstTimestampMayBeZeroAndUsesNoneAsPreviousLevel) {
  WarningLogic logic;
  const auto result = logic.ProcessList(ListWithTtc(0, 3.4), kStartNs);
  ASSERT_TRUE(result.HasValue());
  EXPECT_EQ(result.Value().timestamp_ns, 0u);
  EXPECT_EQ(result.Value().previous_level, Level::kNone);
  EXPECT_EQ(result.Value().level, Level::kPreliminary);
  EXPECT_TRUE(result.Value().exited_degradation);
}

// REQ-08
TEST(WarningLogicTest, SelectsMinimumTtcRatherThanMinimumDistance) {
  WarningLogic logic;
  const ObjectList list{
      1, {{1, 50.0, -10.0, 100}, {2, 20.0, -2.0, 100}, {3, 30.0, -10.0, 100}}};
  ExpectThreat(logic.ProcessList(list, kStartNs), 3, 3.0);
}

// REQ-08
TEST(WarningLogicTest, BreaksEqualTtcTieByDistanceBeforeId) {
  WarningLogic logic;
  const RadarObject farther{1, 30.0, -10.0, 100};
  const RadarObject nearer{2, 15.0, -5.0, 100};
  ExpectThreat(logic.ProcessList({1, {farther, nearer}}, kStartNs), 2, 3.0);
  ExpectThreat(logic.ProcessList({2, {nearer, farther}}, kStartNs + kCycleNs),
               2, 3.0);
}

// REQ-08
TEST(WarningLogicTest, BreaksEqualTtcAndDistanceTieByIdIncludingZero) {
  WarningLogic logic;
  const RadarObject higher_id{9, 30.0, -10.0, 100};
  const RadarObject zero_id{0, 30.0, -10.0, 100};
  ExpectThreat(logic.ProcessList({1, {higher_id, zero_id}}, kStartNs), 0, 3.0);
  ExpectThreat(
      logic.ProcessList({2, {zero_id, higher_id}}, kStartNs + kCycleNs), 0,
      3.0);
}

// REQ-08, REQ-10
TEST(WarningLogicTest, IgnoresOutOfRangeObjectWithSmallerTtc) {
  WarningLogic logic;
  const ObjectList list{1, {{1, 200.01, -50.0, 100}, {2, 100.0, -10.0, 100}}};
  ExpectThreat(logic.ProcessList(list, kStartNs), 2, 10.0);
}

// REQ-08, REQ-10, REQ-11
TEST(WarningLogicTest, ExcludesInvalidObjectsAndCountsEachOnlyOnce) {
  WarningLogic logic;
  const ObjectList list{17,
                        {{1, -0.01, kNaN, 101},
                         {2, kNaN, -10.0, 49},
                         {3, 0.1, -50.01, 49},
                         {4, 0.1, -10.0, 101},
                         {5, 0.1, -10.0, 49},
                         {6, 200.01, -50.0, 100},
                         {7, 200.01, -10.0, 100},
                         {8, 200.0, -50.0, 50}}};
  const auto result = logic.ProcessList(list, kStartNs);
  ASSERT_TRUE(result.HasValue());

  const auto& decision = result.Value();
  ASSERT_TRUE(decision.ttc.has_ttc);
  EXPECT_EQ(decision.id, 8u);
  EXPECT_DOUBLE_EQ(decision.ttc.ttc_s, 4.0);
  EXPECT_EQ(decision.timestamp_ns, 17u);
  EXPECT_EQ(decision.invalid_distance_count, 2u);
  EXPECT_EQ(decision.invalid_rel_speed_count, 1u);
  EXPECT_EQ(decision.invalid_quality_count, 1u);
  EXPECT_EQ(decision.low_quality_count, 1u);
  EXPECT_EQ(decision.out_of_range_count, 2u);
}

// REQ-12
TEST(WarningLogicTest, AcceptsExactlyThirtyTwoObjectsIncludingOutOfRange) {
  WarningLogic logic;
  ObjectList list{1, std::vector<RadarObject>(31, {1, 200.01, -50.0, 100})};
  list.objects.push_back({2, 200.0, -50.0, 100});
  const auto result = logic.ProcessList(list, kStartNs);
  ASSERT_TRUE(result.HasValue());
  ASSERT_TRUE(result.Value().ttc.has_ttc);
  EXPECT_EQ(result.Value().id, 2u);
  EXPECT_EQ(result.Value().out_of_range_count, 31u);
}

// REQ-12, REQ-14
TEST(WarningLogicTest, RejectionsPreserveLevelTimestampAndTimeoutDeadline) {
  constexpr RadarObject kValid{1, 30.0, -10.0, 100};
  constexpr RadarObject kOutOfRange{1, 200.01, -50.0, 100};
  constexpr RadarObject kInvalid{1, kNaN, -10.0, 100};
  constexpr RadarObject kLowQuality{2, 10.0, -10.0, 49};

  const struct {
    const char* name;
    ObjectList list;
    FcwError expected;
  } kCases[] = {
      {"33 valid",
       {20, std::vector<RadarObject>(33, kValid)},
       FcwError::kTooManyObjects},
      {"33 out of range",
       {20, std::vector<RadarObject>(33, kOutOfRange)},
       FcwError::kTooManyObjects},
      {"repeated timestamp", {10, {}}, FcwError::kStaleTimestamp},
      {"decreasing timestamp", {9, {}}, FcwError::kStaleTimestamp},
      {"two NaN distances",
       {20, {kInvalid, kInvalid}},
       FcwError::kAllObjectsInvalid},
      {"two low quality objects",
       {20, {kLowQuality, kLowQuality}},
       FcwError::kAllObjectsInvalid},
      {"NaN distance and low quality",
       {20, {kInvalid, kLowQuality}},
       FcwError::kAllObjectsInvalid},
  };

  for (const auto& test : kCases) {
    SCOPED_TRACE(test.name);
    WarningLogic check_next_list;
    WarningLogic check_timeout;
    for (WarningLogic* logic : {&check_next_list, &check_timeout}) {
      const auto initial = logic->ProcessList(ListWithTtc(10, 2.0), kStartNs);
      ASSERT_TRUE(initial.HasValue());
      ASSERT_EQ(initial.Value().level, Level::kCollision);

      const auto rejected = logic->ProcessList(test.list, kStartNs + kCycleNs);
      ASSERT_FALSE(rejected.HasValue());
      EXPECT_EQ(rejected.Error(), test.expected);
    }

    // Ponowienie ostatniego przyjętego znacznika jest nadal przeterminowane.
    const auto repeated =
        check_next_list.ProcessList({10, {}}, kStartNs + kCycleNs);
    ASSERT_FALSE(repeated.HasValue());
    EXPECT_EQ(repeated.Error(), FcwError::kStaleTimestamp);

    // Znacznik 11 jest świeży względem 10, również po odrzuceniu 20.
    const auto next = check_next_list.ProcessList(ListWithTtc(11, 3.4),
                                                  kStartNs + 2 * kCycleNs);
    ASSERT_TRUE(next.HasValue());
    EXPECT_EQ(next.Value().previous_level, Level::kCollision);
    EXPECT_EQ(next.Value().level, Level::kCollision);
    EXPECT_EQ(next.Value().timestamp_ns, 11u);
    EXPECT_FALSE(next.Value().exited_degradation);

    EXPECT_FALSE(
        check_timeout.CheckTimeout(kStartNs + kTimeoutNs - 1).degraded);
    const auto at_deadline = check_timeout.CheckTimeout(kStartNs + kTimeoutNs);
    EXPECT_TRUE(at_deadline.degraded);
    EXPECT_TRUE(at_deadline.entered_degradation);
  }
}

// REQ-12
TEST(WarningLogicTest, ReportsFirstListErrorInDocumentedOrder) {
  WarningLogic logic;
  const auto initial = logic.ProcessList(ListWithTtc(10, 2.0), kStartNs);
  ASSERT_TRUE(initial.HasValue());

  constexpr RadarObject kInvalid{1, kNaN, -10.0, 100};
  const auto too_many = logic.ProcessList(
      {9, std::vector<RadarObject>(33, kInvalid)}, kStartNs + kCycleNs);
  ASSERT_FALSE(too_many.HasValue());
  EXPECT_EQ(too_many.Error(), FcwError::kTooManyObjects);

  const auto stale = logic.ProcessList({9, {kInvalid}}, kStartNs + kCycleNs);
  ASSERT_FALSE(stale.HasValue());
  EXPECT_EQ(stale.Error(), FcwError::kStaleTimestamp);
}

// REQ-09, REQ-12, REQ-14
TEST(WarningLogicTest, AcceptsOutOfRangeListsAndRefreshesTimeout) {
  WarningLogic logic;
  const auto initial = logic.ProcessList(ListWithTtc(1, 2.0), kStartNs);
  ASSERT_TRUE(initial.HasValue());
  ASSERT_EQ(initial.Value().level, Level::kCollision);

  for (std::uint64_t cycle = 1; cycle <= 4; ++cycle) {
    SCOPED_TRACE(cycle);
    const auto now_ns = kStartNs + cycle * kCycleNs;
    EXPECT_FALSE(logic.CheckTimeout(now_ns).degraded);
    const auto result =
        logic.ProcessList({cycle + 1, {{1, 200.01, -50.0, 100}}}, now_ns);
    ASSERT_TRUE(result.HasValue());
    EXPECT_EQ(result.Value().level, Level::kNone);
    EXPECT_FALSE(result.Value().ttc.has_ttc);
    EXPECT_EQ(result.Value().out_of_range_count, 1u);
  }

  const auto renewed_deadline_ns = kStartNs + 4 * kCycleNs + kTimeoutNs;
  EXPECT_FALSE(logic.CheckTimeout(renewed_deadline_ns - 1).degraded);
  EXPECT_TRUE(logic.CheckTimeout(renewed_deadline_ns).entered_degradation);
}

// REQ-09, REQ-12
TEST(WarningLogicTest, AcceptsMixedInvalidAndOutOfRangeList) {
  WarningLogic logic;
  const auto result = logic.ProcessList(
      {1, {{1, 200.01, -50.0, 100}, {2, kNaN, -10.0, 100}}}, kStartNs);
  ASSERT_TRUE(result.HasValue());
  EXPECT_EQ(result.Value().level, Level::kNone);
  EXPECT_FALSE(result.Value().ttc.has_ttc);
  EXPECT_EQ(result.Value().invalid_distance_count, 1u);
  EXPECT_EQ(result.Value().out_of_range_count, 1u);
  EXPECT_FALSE(logic.CheckTimeout(kStartNs).degraded);
}

// REQ-14, REQ-15
TEST(WarningLogicTest, UsesLocalReceiveTimeAndEntersDegradationOnlyOnce) {
  WarningLogic logic;
  const auto initial = logic.ProcessList(ListWithTtc(1, 2.0), kStartNs);
  ASSERT_TRUE(initial.HasValue());

  const auto before = logic.CheckTimeout(kStartNs + kTimeoutNs - 1);
  EXPECT_FALSE(before.degraded);
  EXPECT_FALSE(before.entered_degradation);

  const auto at_deadline = logic.CheckTimeout(kStartNs + kTimeoutNs);
  EXPECT_TRUE(at_deadline.degraded);
  EXPECT_TRUE(at_deadline.entered_degradation);

  const auto after = logic.CheckTimeout(kStartNs + kTimeoutNs + 1);
  EXPECT_TRUE(after.degraded);
  EXPECT_FALSE(after.entered_degradation);
}

// REQ-14
TEST(WarningLogicTest, EarlierLocalTimePreservesCollisionWarning) {
  WarningLogic logic;
  const auto initial = logic.ProcessList(ListWithTtc(1, 2.0), kStartNs);
  ASSERT_TRUE(initial.HasValue());
  ASSERT_EQ(initial.Value().level, Level::kCollision);

  const auto earlier = logic.CheckTimeout(kStartNs - 1);
  EXPECT_FALSE(earlier.degraded);
  EXPECT_FALSE(earlier.entered_degradation);

  const auto next = logic.ProcessList(ListWithTtc(2, 3.4), kStartNs + kCycleNs);
  ASSERT_TRUE(next.HasValue());
  EXPECT_EQ(next.Value().previous_level, Level::kCollision);
  EXPECT_EQ(next.Value().level, Level::kCollision);
  EXPECT_FALSE(next.Value().exited_degradation);
}

// REQ-12, REQ-15
TEST(WarningLogicTest, StartsDegradedUntilFirstAcceptedList) {
  WarningLogic logic;
  const auto startup = logic.CheckTimeout(kStartNs);
  EXPECT_TRUE(startup.degraded);
  EXPECT_FALSE(startup.entered_degradation);

  const auto invalid =
      logic.ProcessList({0, {{1, kNaN, -10.0, 100}}}, kStartNs + kCycleNs);
  ASSERT_FALSE(invalid.HasValue());
  EXPECT_EQ(invalid.Error(), FcwError::kAllObjectsInvalid);
  EXPECT_TRUE(logic.CheckTimeout(kStartNs + kCycleNs).degraded);

  const auto accepted = logic.ProcessList({0, {}}, kStartNs + 2 * kCycleNs);
  ASSERT_TRUE(accepted.HasValue());
  EXPECT_TRUE(accepted.Value().exited_degradation);
  EXPECT_EQ(accepted.Value().level, Level::kNone);
  EXPECT_FALSE(logic.CheckTimeout(kStartNs + 2 * kCycleNs).degraded);
}

// REQ-06, REQ-14, REQ-15, D-025
TEST(WarningLogicTest, ProcessingAtDeadlineBeforeTimeoutKeepsCollision) {
  WarningLogic logic;
  const auto initial = logic.ProcessList(ListWithTtc(1, 2.0), kStartNs);
  ASSERT_TRUE(initial.HasValue());
  ASSERT_EQ(initial.Value().level, Level::kCollision);

  const auto deadline_ns = kStartNs + kTimeoutNs;
  const auto result = logic.ProcessList(ListWithTtc(2, 3.4), deadline_ns);
  ASSERT_TRUE(result.HasValue());
  EXPECT_EQ(result.Value().previous_level, Level::kCollision);
  EXPECT_EQ(result.Value().level, Level::kCollision);
  EXPECT_FALSE(result.Value().exited_degradation);

  const auto timeout = logic.CheckTimeout(deadline_ns);
  EXPECT_FALSE(timeout.degraded);
  EXPECT_FALSE(timeout.entered_degradation);
}

// REQ-06, REQ-07, REQ-14, REQ-15, D-025
TEST(WarningLogicTest, TimeoutAtDeadlineBeforeProcessingResetsHysteresis) {
  WarningLogic logic;
  const auto initial = logic.ProcessList(ListWithTtc(1, 2.0), kStartNs);
  ASSERT_TRUE(initial.HasValue());
  ASSERT_EQ(initial.Value().level, Level::kCollision);

  const auto deadline_ns = kStartNs + kTimeoutNs;
  const auto timeout = logic.CheckTimeout(deadline_ns);
  ASSERT_TRUE(timeout.degraded);
  ASSERT_TRUE(timeout.entered_degradation);

  const auto result = logic.ProcessList(ListWithTtc(2, 3.4), deadline_ns);
  ASSERT_TRUE(result.HasValue());
  EXPECT_EQ(result.Value().previous_level, Level::kNone);
  EXPECT_EQ(result.Value().level, Level::kPreliminary);
  EXPECT_TRUE(result.Value().exited_degradation);
  EXPECT_FALSE(logic.CheckTimeout(deadline_ns).degraded);
}

// REQ-12, REQ-15
TEST(WarningLogicTest, TimeoutDoesNotResetTimestampOrdering) {
  WarningLogic logic;
  const auto initial = logic.ProcessList(ListWithTtc(5, 2.0), kStartNs);
  ASSERT_TRUE(initial.HasValue());

  const auto deadline_ns = kStartNs + kTimeoutNs;
  ASSERT_TRUE(logic.CheckTimeout(deadline_ns).entered_degradation);
  const auto stale = logic.ProcessList(ListWithTtc(5, 2.0), deadline_ns);
  ASSERT_FALSE(stale.HasValue());
  EXPECT_EQ(stale.Error(), FcwError::kStaleTimestamp);
  EXPECT_TRUE(logic.CheckTimeout(deadline_ns).degraded);

  const auto fresh = logic.ProcessList(ListWithTtc(6, 2.0), deadline_ns + 1);
  ASSERT_TRUE(fresh.HasValue());
  EXPECT_EQ(fresh.Value().level, Level::kCollision);
  EXPECT_TRUE(fresh.Value().exited_degradation);
}

}  // namespace
}  // namespace core
}  // namespace fcw
