// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef LIBS_FCW_CORE_INCLUDE_FCW_CORE_OBJECT_VALIDATOR_H_
#define LIBS_FCW_CORE_INCLUDE_FCW_CORE_OBJECT_VALIDATOR_H_

#include "fcw_core/expected.h"
#include "fcw_core/types.h"

namespace fcw {
namespace core {

// REQ-10, REQ-11. Dla jednego obiektu zwraca pierwszy z błędów:
// kInvalidDistance (odległość w m nieskończona, NaN lub ujemna),
// kInvalidRelSpeed (prędkość w m/s nieskończona, NaN lub moduł powyżej
// kMaxRelSpeedMps), kInvalidQuality (jakość > 100%), kLowQuality (jakość
// poniżej kMinQualityPct). Dopiero przy braku błędów zwraca kInRange
// do kMaxDistanceM włącznie albo kOutOfRange dla dalszych obiektów.
Expected<ObjectRange, FcwError> ValidateObject(
    const RadarObject& object) noexcept;

}  // namespace core
}  // namespace fcw

#endif  // LIBS_FCW_CORE_INCLUDE_FCW_CORE_OBJECT_VALIDATOR_H_
