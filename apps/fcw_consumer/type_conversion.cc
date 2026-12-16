// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "apps/fcw_consumer/type_conversion.h"

namespace fcw {
namespace consumer {
namespace {

service::WarningLevelType ToWarningLevelType(core::WarningLevel level) {
  switch (level) {
    case core::WarningLevel::kNone:
      return service::WarningLevelType::kNone;
    case core::WarningLevel::kPreliminary:
      return service::WarningLevelType::kPreliminary;
    case core::WarningLevel::kCollision:
      return service::WarningLevelType::kCollision;
    case core::WarningLevel::kUnavailable:
      return service::WarningLevelType::kUnavailable;
  }
  // Nieznany poziom nie może wyglądać jak brak zagrożenia.
  return service::WarningLevelType::kUnavailable;
}

}  // namespace

core::ObjectList ToObjectList(const service::ObjectListType& list) {
  core::ObjectList result;
  result.timestamp_ns = list.timestamp_ns;
  result.objects.reserve(list.objects.size());
  for (const service::RadarObjectType& source : list.objects) {
    core::RadarObject object;
    object.id = source.id;
    object.distance_m = source.distance_m;
    object.rel_speed_mps = source.rel_speed_mps;
    object.quality_pct = source.quality_pct;
    result.objects.push_back(object);
  }
  return result;
}

service::DriverWarningType ToDriverWarning(
    core::WarningLevel level, std::uint64_t source_timestamp_ns) noexcept {
  service::DriverWarningType warning{};
  warning.level = ToWarningLevelType(level);
  warning.source_timestamp_ns = source_timestamp_ns;
  return warning;
}

error_domain::FcwErrc ToFcwErrc(core::FcwError error) noexcept {
  using error_domain::FcwErrc;
  switch (error) {
    case core::FcwError::kInvalidDistance:
      return FcwErrc::kInvalidDistance;
    case core::FcwError::kInvalidRelSpeed:
      return FcwErrc::kInvalidRelSpeed;
    case core::FcwError::kInvalidQuality:
      return FcwErrc::kInvalidQuality;
    case core::FcwError::kLowQuality:
      return FcwErrc::kLowQuality;
    case core::FcwError::kTooManyObjects:
      return FcwErrc::kTooManyObjects;
    case core::FcwError::kStaleTimestamp:
      return FcwErrc::kStaleTimestamp;
    case core::FcwError::kAllObjectsInvalid:
      return FcwErrc::kAllObjectsInvalid;
  }
  return FcwErrc::kAllObjectsInvalid;
}

}  // namespace consumer
}  // namespace fcw
