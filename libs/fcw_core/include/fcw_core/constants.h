// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef LIBS_FCW_CORE_INCLUDE_FCW_CORE_CONSTANTS_H_
#define LIBS_FCW_CORE_INCLUDE_FCW_CORE_CONSTANTS_H_

#include <cstddef>
#include <cstdint>

namespace fcw {
namespace core {

// REQ-01, REQ-02, REQ-05, REQ-06
constexpr double kMinClosingSpeedMps = 0.1;
constexpr double kPreliminaryTtcS = 4.0;
constexpr double kCollisionTtcS = 3.0;
constexpr double kTtcHysteresisS = 0.5;

// REQ-10, REQ-11, REQ-12
constexpr double kMaxDistanceM = 200.0;
constexpr double kMaxRelSpeedMps = 50.0;
constexpr std::uint8_t kMinQualityPct = 50;
constexpr std::size_t kMaxObjects = 32;

// REQ-14, REQ-19, REQ-20, REQ-25, REQ-26
constexpr std::uint64_t kCyclePeriodMs = 50;
constexpr std::uint64_t kDataTimeoutMs = 150;
constexpr std::uint64_t kMaxLatencyMs = 20;
constexpr std::uint64_t kLogRateLimitS = 1;
constexpr std::uint64_t kShutdownTimeoutMs = 1000;

namespace internal {
// REQ-11. Górna granica skali procentowej.
constexpr std::uint8_t kMaxQualityPct = 100;
}  // namespace internal

}  // namespace core
}  // namespace fcw

#endif  // LIBS_FCW_CORE_INCLUDE_FCW_CORE_CONSTANTS_H_
