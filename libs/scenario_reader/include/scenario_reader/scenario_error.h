// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef LIBS_SCENARIO_READER_INCLUDE_SCENARIO_READER_SCENARIO_ERROR_H_
#define LIBS_SCENARIO_READER_INCLUDE_SCENARIO_READER_SCENARIO_ERROR_H_

#include <cstddef>
#include <cstdint>

namespace fcw {
namespace scenario_reader {

// REQ-13, REQ-27. Przyczyny odrzucenia pliku według architektury 2.2.
// W jednym wierszu wygrywa wcześniejszy kod. Ostatnie dwa dotyczą końca pliku.
//
// D-027. Otwarty katalog na Linuksie daje kFileReadFailed w wierszu 0.
// kInvalidText wskazuje wiersz z błędnym UTF-8, także przy nadmiarowym
// kodowaniu, surogacie lub wartości powyżej U+10FFFF.
// Przekroczenie uint64_t przez row_count daje kInvalidHeader w wierszu
// tego klucza, a przez time_ms daje kInvalidNumber w wierszu danych.
enum class ScenarioErrorCode : std::uint8_t {
  kFileOpenFailed,  // Nie można otworzyć pliku, wiersz 0.
  kFileReadFailed,  // Nie można dokończyć odczytu, wiersz 0.
  kInvalidText,     // Błędny tekst UTF-8, BOM, CR lub brak końcowego LF.
  kInvalidHeader,  // Błąd klucza lub wartości. Brak klucza przy nazwach kolumn.
  kInvalidColumns,    // Błędne nazwy. Przy braku nazw ostatni wiersz lub 0.
  kInvalidRow,        // Złe pola lub drugi wiersz przy pustej liście.
  kInvalidNumber,     // Błędny zapis lub przekroczenie zakresu typu pola.
  kInvalidFrameTime,  // Czas początkowy różny od 0 ms lub krok inny niż 50 ms.
  kRowCountMismatch,  // Liczba wierszy danych inna niż w wierszu row_count.
  kNoFrames  // Zero wierszy danych i row_count = 0. Wiersz nazw kolumn.
};

// REQ-13, REQ-27. Pierwszy błąd ReadScenario, bez częściowych danych.
struct ScenarioError {
  ScenarioErrorCode code;  // Przyczyna odrzucenia pliku.
  std::size_t line;        // Od 1 z nagłówkiem. 0 oznacza brak wiersza.
};

}  // namespace scenario_reader
}  // namespace fcw

#endif  // LIBS_SCENARIO_READER_INCLUDE_SCENARIO_READER_SCENARIO_ERROR_H_
