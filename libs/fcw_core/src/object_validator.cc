// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "fcw_core/object_validator.h"

#include <cmath>

#include "fcw_core/constants.h"

namespace fcw {
namespace core {

Expected<ObjectRange, FcwError> ValidateObject(
    const RadarObject& object) noexcept {
  using Result = Expected<ObjectRange, FcwError>;
  if (!std::isfinite(object.distance_m) || object.distance_m < 0.0) {
    return Result::FromError(FcwError::kInvalidDistance);
  }
  if (!std::isfinite(object.rel_speed_mps) ||
      std::abs(object.rel_speed_mps) > kMaxRelSpeedMps) {
    return Result::FromError(FcwError::kInvalidRelSpeed);
  }
  if (object.quality_pct > internal::kMaxQualityPct) {
    return Result::FromError(FcwError::kInvalidQuality);
  }
  if (object.quality_pct < kMinQualityPct) {
    return Result::FromError(FcwError::kLowQuality);
  }

  // REQ-10. Nawet dla dalekiego obiektu błąd ma pierwszeństwo.
  return Result::FromValue(object.distance_m > kMaxDistanceM
                               ? ObjectRange::kOutOfRange
                               : ObjectRange::kInRange);
}

}  // namespace core
}  // namespace fcw
