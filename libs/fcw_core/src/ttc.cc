// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "fcw_core/ttc.h"

#include "fcw_core/constants.h"

namespace fcw {
namespace core {

Ttc ComputeTtc(double distance_m, double rel_speed_mps) noexcept {
  if (distance_m <= 0.0) {
    return {rel_speed_mps <= 0.0, 0.0};
  }
  if (rel_speed_mps >= -kMinClosingSpeedMps) {
    return {};
  }
  return {true, distance_m / -rel_speed_mps};
}

}  // namespace core
}  // namespace fcw
