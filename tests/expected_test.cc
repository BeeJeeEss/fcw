// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "fcw_core/expected.h"

#include <csignal>
#include <cstdint>
#include <memory>
#include <type_traits>
#include <utility>

#include "gtest/gtest.h"

namespace fcw {
namespace core {
namespace {

enum class TestError : std::uint8_t { kFailure };
using Result = Expected<int, TestError>;

// REQ-17, D-026
static_assert(std::is_nothrow_move_constructible<Result>::value,
              "Expected must support moving without exceptions");
static_assert(!std::is_copy_constructible<Result>::value,
              "Expected must not be copyable");
static_assert(!std::is_copy_assignable<Result>::value &&
                  !std::is_move_assignable<Result>::value,
              "Expected must not support assignment");

// REQ-17, D-026
TEST(ExpectedTest, HoldsValue) {
  const auto result = Result::FromValue(42);
  ASSERT_TRUE(result.HasValue());
  EXPECT_EQ(result.Value(), 42);
}

// REQ-17, D-026
TEST(ExpectedTest, HoldsError) {
  const auto result = Result::FromError(TestError::kFailure);
  ASSERT_FALSE(result.HasValue());
  EXPECT_EQ(result.Error(), TestError::kFailure);
}

// REQ-17, D-026
TEST(ExpectedTest, MovesAndExtractsMoveOnlyValue) {
  using MoveOnlyResult = Expected<std::unique_ptr<int>, TestError>;
  auto source = MoveOnlyResult::FromValue(std::make_unique<int>(42));
  MoveOnlyResult result(std::move(source));
  ASSERT_TRUE(result.HasValue());

  const auto value = std::move(result).Value();
  ASSERT_NE(value, nullptr);
  EXPECT_EQ(*value, 42);
}

// REQ-17, D-026
TEST(ExpectedTest, MovesAndExtractsMoveOnlyError) {
  using MoveOnlyResult = Expected<int, std::unique_ptr<int>>;
  auto source = MoveOnlyResult::FromError(std::make_unique<int>(42));
  MoveOnlyResult result(std::move(source));
  ASSERT_FALSE(result.HasValue());

  const auto error = std::move(result).Error();
  ASSERT_NE(error, nullptr);
  EXPECT_EQ(*error, 42);
}

// REQ-17, D-026
TEST(ExpectedDeathTest, AbortsOnUncheckedValueRead) {
  const auto result = Result::FromValue(42);
  EXPECT_EXIT(static_cast<void>(result.Value()),
              ::testing::KilledBySignal(SIGABRT), "");
}

// REQ-17, D-026
TEST(ExpectedDeathTest, AbortsOnUncheckedErrorRead) {
  const auto result = Result::FromError(TestError::kFailure);
  EXPECT_EXIT(static_cast<void>(result.Error()),
              ::testing::KilledBySignal(SIGABRT), "");
}

// REQ-17, D-026
TEST(ExpectedDeathTest, AbortsOnValueReadFromError) {
  const auto result = Result::FromError(TestError::kFailure);
  ASSERT_FALSE(result.HasValue());
  EXPECT_EXIT(static_cast<void>(result.Value()),
              ::testing::KilledBySignal(SIGABRT), "");
}

// REQ-17, D-026
TEST(ExpectedDeathTest, AbortsOnErrorReadFromValue) {
  const auto result = Result::FromValue(42);
  ASSERT_TRUE(result.HasValue());
  EXPECT_EXIT(static_cast<void>(result.Error()),
              ::testing::KilledBySignal(SIGABRT), "");
}

// REQ-17, D-026
TEST(ExpectedDeathTest, MustCheckAgainAfterMove) {
  auto source = Result::FromValue(42);
  ASSERT_TRUE(source.HasValue());
  const Result result(std::move(source));
  EXPECT_EXIT(static_cast<void>(result.Value()),
              ::testing::KilledBySignal(SIGABRT), "");
}

}  // namespace
}  // namespace core
}  // namespace fcw
