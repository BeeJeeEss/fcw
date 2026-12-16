// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "fcw_core/warning_logic.h"

#include <algorithm>
#include <cstdint>
#include <tuple>

#include "fcw_core/constants.h"
#include "fcw_core/object_validator.h"
#include "fcw_core/ttc.h"

namespace fcw {
namespace core {
namespace {

constexpr std::uint64_t kNsPerMs = 1000000;

struct Thresholds {
  double collision_s;
  double preliminary_s;
};

WarningLevel LevelFor(double ttc_s, Thresholds thresholds) noexcept {
  if (ttc_s <= thresholds.collision_s) {
    return WarningLevel::kCollision;
  }
  if (ttc_s <= thresholds.preliminary_s) {
    return WarningLevel::kPreliminary;
  }
  return WarningLevel::kNone;
}

// REQ-05, REQ-06. Histereza może podtrzymać poziom, ale nie może go podnieść.
WarningLevel NextLevel(Ttc ttc, WarningLevel previous) noexcept {
  constexpr Thresholds kEntry{kCollisionTtcS, kPreliminaryTtcS};
  constexpr Thresholds kExit{kCollisionTtcS + kTtcHysteresisS,
                             kPreliminaryTtcS + kTtcHysteresisS};

  if (!ttc.has_ttc) {
    return WarningLevel::kNone;
  }
  const auto level = LevelFor(ttc.ttc_s, kEntry);
  if (level >= previous) {
    return level;
  }
  return std::min(previous, LevelFor(ttc.ttc_s, kExit));
}

void CountError(FcwError error, WarningDecision* decision) noexcept {
  switch (error) {
    case FcwError::kInvalidDistance:
      ++decision->invalid_distance_count;
      break;
    case FcwError::kInvalidRelSpeed:
      ++decision->invalid_rel_speed_count;
      break;
    case FcwError::kInvalidQuality:
      ++decision->invalid_quality_count;
      break;
    case FcwError::kLowQuality:
      ++decision->low_quality_count;
      break;
    case FcwError::kTooManyObjects:
    case FcwError::kStaleTimestamp:
    case FcwError::kAllObjectsInvalid:
      break;  // Błędy listy nie są błędami obiektu.
  }
}

}  // namespace

Expected<WarningDecision, FcwError> WarningLogic::ProcessList(
    const ObjectList& list, std::uint64_t now_ns) noexcept {
  using Result = Expected<WarningDecision, FcwError>;
  if (list.objects.size() > kMaxObjects) {
    return Result::FromError(FcwError::kTooManyObjects);
  }
  if (has_accepted_list_ && list.timestamp_ns <= last_timestamp_ns_) {
    return Result::FromError(FcwError::kStaleTimestamp);
  }

  WarningDecision decision;
  double best_distance_m = 0.0;
  bool has_valid_object = false;
  for (const auto& object : list.objects) {
    const auto range = ValidateObject(object);
    if (!range.HasValue()) {
      CountError(range.Error(), &decision);
      continue;
    }
    has_valid_object = true;
    if (range.Value() == ObjectRange::kOutOfRange) {
      ++decision.out_of_range_count;
      continue;
    }

    const Ttc ttc = ComputeTtc(object.distance_m, object.rel_speed_mps);
    if (!ttc.has_ttc) {
      continue;
    }
    // REQ-08. Kolejne pola rozstrzygają tylko dokładne remisy.
    if (!decision.ttc.has_ttc ||
        std::tie(ttc.ttc_s, object.distance_m, object.id) <
            std::tie(decision.ttc.ttc_s, best_distance_m, decision.id)) {
      decision.ttc = ttc;
      decision.id = object.id;
      best_distance_m = object.distance_m;
    }
  }
  if (!list.objects.empty() && !has_valid_object) {
    return Result::FromError(FcwError::kAllObjectsInvalid);
  }

  decision.previous_level = previous_level_;
  decision.level = NextLevel(decision.ttc, previous_level_);
  decision.exited_degradation = degraded_;
  decision.timestamp_ns = list.timestamp_ns;

  // REQ-12. Stan aktualizujemy dopiero po przyjęciu całej listy.
  previous_level_ = decision.level;
  degraded_ = false;
  has_accepted_list_ = true;
  last_timestamp_ns_ = list.timestamp_ns;
  last_accepted_ns_ = now_ns;
  return Result::FromValue(decision);
}

TimeoutStatus WarningLogic::CheckTimeout(std::uint64_t now_ns) noexcept {
  // Odejmujemy dopiero po sprawdzeniu kolejności czasu. Dzielenie czasu
  // przez jednostkę nie przepełni się nawet przy końcu zakresu licznika.
  const bool entered =
      !degraded_ && now_ns >= last_accepted_ns_ &&
      (now_ns - last_accepted_ns_) / kNsPerMs >= kDataTimeoutMs;
  if (entered) {
    degraded_ = true;
    previous_level_ = WarningLevel::kNone;
  }
  return {degraded_, entered};
}

}  // namespace core
}  // namespace fcw
