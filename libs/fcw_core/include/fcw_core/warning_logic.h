// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef LIBS_FCW_CORE_INCLUDE_FCW_CORE_WARNING_LOGIC_H_
#define LIBS_FCW_CORE_INCLUDE_FCW_CORE_WARNING_LOGIC_H_

#include <cstdint>

#include "fcw_core/expected.h"
#include "fcw_core/types.h"

namespace fcw {
namespace core {

// Oba wywołania przyjmują niemalejący czas lokalny w ns. Czas wysłania
// z listy służy do sprawdzania kolejności, a nie do pomiaru timeoutu.
class WarningLogic {
 public:
  // REQ-07, REQ-15. Start w degradacji bez poprzedniej listy i bez błędu.
  WarningLogic() noexcept = default;

  // REQ-04..12, REQ-14, REQ-15. Z listy i czasu odbioru (ns) zwraca
  // decyzję z timestamp_ns listy, licznikami błędów i obiektów poza
  // zasięgiem. Błędy całej listy w kolejności pierwszeństwa:
  // 1. kTooManyObjects, jeśli wszystkich obiektów jest więcej niż kMaxObjects.
  // 2. kStaleTimestamp, jeśli timestamp_ns nie wzrósł od ostatniej przyjętej
  //    listy. Pierwsza może mieć znacznik 0. Timeout nie usuwa znacznika.
  // 3. kAllObjectsInvalid, jeśli lista jest niepusta i każdy obiekt ma błąd.
  // Odrzucenie pozostawia cały stan i termin timeoutu bez zmian.
  //
  // Wygrywa poprawny obiekt w zasięgu z najmniejszym TTC (s), przy remisie
  // bliższy (m), następnie z mniejszym id. Brak TTC, także na liście pustej
  // lub z samymi obiektami poza zasięgiem, daje od razu kNone.
  // TTC <= kCollisionTtcS daje kCollision, w przeciwnym razie TTC
  // <= kPreliminaryTtcS daje kPreliminary, powyżej obu progów kNone.
  // Wzrost następuje od razu. Przy spadku wybierany jest niższy z poziomów
  // poprzedniego i wyznaczonego po zwiększeniu obu progów o kTtcHysteresisS.
  // Każda przyjęta lista odnawia timeout. Tylko CheckTimeout wprowadza
  // w degradację (D-025). Jeśli od przyjęcia listy upłynęło kDataTimeoutMs
  // lub więcej, ale CheckTimeout jeszcze nie wykrył timeoutu, kolejna
  // przyjęta lista zachowuje histerezę i exited_degradation jest false.
  // Po starcie i po wykryciu timeoutu pierwsza przyjęta lista kończy
  // degradację, exited_degradation jest true, a previous_level to kNone.
  Expected<WarningDecision, FcwError> ProcessList(
      const ObjectList& list, std::uint64_t now_ns) noexcept;

  // REQ-14, REQ-15. Dla czasu lokalnego (ns) zwraca stan bez błędu.
  // degraded jest true przed pierwszą przyjętą listą oraz od upływu
  // kDataTimeoutMs (włącznie) od przyjęcia ostatniej. Oznacza kUnavailable.
  // entered_degradation jest true tylko dla wywołania, które zmieniło stan
  // na degradację. Przed sprawdzeniem należy obsłużyć dostępne listy.
  TimeoutStatus CheckTimeout(std::uint64_t now_ns) noexcept;

 private:
  WarningLevel previous_level_ = WarningLevel::kNone;
  bool degraded_ = true;
  bool has_accepted_list_ = false;
  std::uint64_t last_timestamp_ns_ = 0;
  std::uint64_t last_accepted_ns_ = 0;
};

}  // namespace core
}  // namespace fcw

#endif  // LIBS_FCW_CORE_INCLUDE_FCW_CORE_WARNING_LOGIC_H_
