// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef LIBS_FCW_CORE_INCLUDE_FCW_CORE_TTC_H_
#define LIBS_FCW_CORE_INCLUDE_FCW_CORE_TTC_H_

#include "fcw_core/types.h"

namespace fcw {
namespace core {

// REQ-01..03. Dane po walidacji (m, m/s). Funkcja nie zwraca błędów.
// Przy dodatniej odległości i rel_speed_mps < -kMinClosingSpeedMps
// zwraca czas do kolizji w sekundach (odległość / prędkość zbliżania).
// Przy odległości 0 m i prędkości względnej <= 0 m/s zwraca 0 s.
// W pozostałych przypadkach has_ttc jest false (brak przewidywanej kolizji).
Ttc ComputeTtc(double distance_m, double rel_speed_mps) noexcept;

}  // namespace core
}  // namespace fcw

#endif  // LIBS_FCW_CORE_INCLUDE_FCW_CORE_TTC_H_
