// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef LIBS_FCW_CORE_INCLUDE_FCW_CORE_TYPES_H_
#define LIBS_FCW_CORE_INCLUDE_FCW_CORE_TYPES_H_

#include <cstddef>
#include <cstdint>
#include <vector>

namespace fcw {
namespace core {

struct RadarObject {
  std::uint32_t id = 0;
  double distance_m = 0.0;
  double rel_speed_mps = 0.0;  // Ujemna przy zbliżaniu.
  std::uint8_t quality_pct = 0;
};

struct ObjectList {
  std::uint64_t timestamp_ns = 0;    // Czas wysłania przez Provider.
  std::vector<RadarObject> objects;  // Także ponad limit, do oceny wg REQ-12.
};

struct Ttc {
  bool has_ttc = false;
  double ttc_s = 0.0;  // Ma znaczenie tylko przy has_ttc == true.
};

enum class ObjectRange : std::uint8_t { kInRange, kOutOfRange };

// W obrębie obiektu i listy kolejność odpowiada pierwszeństwu błędów.
enum class FcwError : std::uint8_t {
  kInvalidDistance,
  kInvalidRelSpeed,
  kInvalidQuality,
  kLowQuality,
  kTooManyObjects,
  kStaleTimestamp,
  kAllObjectsInvalid
};

enum class WarningLevel : std::uint8_t {
  kNone = 0,
  kPreliminary = 1,
  kCollision = 2,
  kUnavailable = 3  // Poza porządkiem ważności (REQ-04).
};

struct WarningDecision {
  WarningLevel level = WarningLevel::kNone;
  WarningLevel previous_level = WarningLevel::kNone;  // Do histerezy (REQ-07).
  bool exited_degradation = false;
  std::uint32_t id = 0;  // Ważne, gdy ttc.has_ttc. Zero jest poprawnym id.
  Ttc ttc;
  std::uint64_t timestamp_ns = 0;  // Z przyjętej listy.

  // Każdy pominięty z tych przyczyn obiekt zwiększa tylko jeden licznik.
  std::size_t invalid_distance_count = 0;
  std::size_t invalid_rel_speed_count = 0;
  std::size_t invalid_quality_count = 0;
  std::size_t low_quality_count = 0;
  std::size_t out_of_range_count = 0;
};

struct TimeoutStatus {
  bool degraded = true;
  bool entered_degradation = false;
};

}  // namespace core
}  // namespace fcw

#endif  // LIBS_FCW_CORE_INCLUDE_FCW_CORE_TYPES_H_
