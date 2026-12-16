// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef LIBS_SCENARIO_READER_INCLUDE_SCENARIO_READER_SCENARIO_READER_H_
#define LIBS_SCENARIO_READER_INCLUDE_SCENARIO_READER_SCENARIO_READER_H_

#include <cstdint>
#include <string>
#include <vector>

#include "fcw_core/expected.h"
#include "fcw_core/types.h"
#include "scenario_reader/scenario_error.h"

namespace fcw {
namespace scenario_reader {

// REQ-13, REQ-27. Wiersze o tym samym czasie tworzą jedną ramkę.
// Czas wysłania ustala Provider dopiero przy publikacji.
struct Frame {
  std::uint64_t time_ms;  // Milisekundy od początku scenariusza.
  // Kolejność z pliku, także pusta lista i ponad 32 obiekty. Pola obiektu
  // to id, odległość [m], prędkość względna [m/s] i jakość [%], bez filtracji.
  std::vector<core::RadarObject> objects;
};

// REQ-27. Ramki do odtworzenia od 0 ms co 50 ms, w kolejności z pliku.
using Scenario = std::vector<Frame>;

// REQ-13, REQ-17, REQ-27. Czyta plik ze ścieżki path w formacie scenariusza
// v1. Zwraca cały niepusty scenariusz albo pierwszy błąd z numerem wiersza.
// Przed Value() lub Error() sprawdź HasValue().
//
// D-027. Rozszerzenie ścieżki jest dowolne. W metadanych „# klucz: wartość”
// po # i po dwukropku występuje po jednej spacji. Wartość musi być niepusta.
// Wersja w pierwszym wierszu i cykl to dokładnie „1” i „50”. W row_count,
// time_ms, id i quality_pct dozwolone są wyłącznie cyfry ASCII, także
// z zerami wiodącymi.
core::Expected<Scenario, ScenarioError> ReadScenario(
    const std::string& path) noexcept;

}  // namespace scenario_reader
}  // namespace fcw

#endif  // LIBS_SCENARIO_READER_INCLUDE_SCENARIO_READER_SCENARIO_READER_H_
