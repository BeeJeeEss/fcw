// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef APPS_RADAR_PROVIDER_PROVIDER_APP_H_
#define APPS_RADAR_PROVIDER_PROVIDER_APP_H_

#include <atomic>
#include <chrono>
#include <cstdint>
#include <string>
#include <thread>

#include "ara/core/result.h"
#include "ara/log/logger.h"
#include "fcw/service/impl_type_objectlisttype.h"
#include "scenario_reader/scenario_reader.h"

namespace fcw {
namespace provider {

// REQ-19. Okres publikacji ObjectList, czyli odstęp między terminami ramek.
constexpr std::int64_t kCyclePeriodMs = 50;
// D-021. Opóźnienie pierwszej listy od kRunning, gdy brak --start-delay-ms.
constexpr std::int64_t kDefaultStartDelayMs = 3000;
// Najwyższa wartość --start-delay-ms (10 minut). Większa to kInvalidArgument.
constexpr std::int64_t kMaxStartDelayMs = 600000;
// REQ-25. Najwyżej jeden wpis Error o błędzie wysyłania na ten czas.
constexpr std::int64_t kSendErrorIntervalMs = 1000;

// D-021, D-028. Ścieżka musi być bezwzględna. Opóźnienie liczone od kRunning.
struct Options {
  std::string scenario_path;
  std::chrono::milliseconds start_delay{kDefaultStartDelayMs};
};

// Zegar odtwarzania. Wstrzykiwany, żeby testy mogły sterować czasem (REQ-19).
class PlaybackClock {
 public:
  using Clock = std::chrono::steady_clock;

  virtual ~PlaybackClock() = default;
  virtual Clock::time_point Now() const = 0;
  virtual void SleepFor(Clock::duration duration) = 0;
};

// Zegar systemowy. Czeka w odcinkach, które wywołujący ogranicza sam.
class SystemPlaybackClock final : public PlaybackClock {
 public:
  Clock::time_point Now() const override { return Clock::now(); }
  void SleepFor(Clock::duration duration) override {
    std::this_thread::sleep_for(duration);
  }
};

// REQ-22, REQ-25, REQ-26. Granica do ara::com i ara::exec (D-030).
// Implementacja jest w object_list_host.{h,cc}. Tu nie ma nagłówków ara::com.
class ProviderPort {
 public:
  ProviderPort() = default;
  ProviderPort(const ProviderPort&) = delete;
  ProviderPort& operator=(const ProviderPort&) = delete;
  ProviderPort(ProviderPort&&) = default;
  ProviderPort& operator=(ProviderPort&&) = default;
  virtual ~ProviderPort() = default;
  // OfferService usługi ObjectList.
  virtual ara::core::Result<void> Offer() = 0;
  // ReportExecutionState(kRunning).
  virtual ara::core::Result<void> ReportRunning() = 0;
  // Wysyła listę. Implementacja ustawia timestamp_ns tuż przed wysłaniem.
  virtual ara::core::Result<void> Send(service::ObjectListType list) = 0;
  // StopOfferService.
  virtual void StopOffer() = 0;
};

// REQ-16, REQ-17. Zwraca kMissingArgument, gdy brakuje --scenario albo wartości
// opcji, a kInvalidArgument dla nieznanej opcji, powtórzenia, ścieżki
// względnej albo złej liczby.
ara::core::Result<Options> ParseOptions(int argc, const char* const argv[]);

// REQ-13, REQ-27. Czyta cały plik przed Offer(). Błąd niesie numer wiersza
// w SupportData i opis z Message().
ara::core::Result<scenario_reader::Scenario> LoadScenario(
    const std::string& path);

// REQ-19, REQ-25, REQ-27. Ramka k idzie w terminie start + k × kCyclePeriodMs,
// liczonym bezwzględnie, a spóźniona leci od razu, bez pomijania. Po ostatniej
// ramce czeka na stop. Błąd Send jest logowany najwyżej raz na sekundę.
void PlayScenario(const scenario_reader::Scenario& frames,
                  std::chrono::milliseconds start_delay,
                  const std::atomic_bool& stop, PlaybackClock& clock,
                  ara::log::Logger& logger, ProviderPort& port);

// REQ-22, REQ-25, REQ-26, REQ-27. Offer, kRunning, PlayScenario, StopOffer.
// Błąd Offer albo kRunning jest logowany i zwracany z kodem platformy. Po
// błędzie kRunning oferta jest wycofywana. Przy zwykłym zatrzymaniu zwraca
// wartość.
ara::core::Result<void> RunProvider(const scenario_reader::Scenario& frames,
                                    std::chrono::milliseconds start_delay,
                                    const std::atomic_bool& stop,
                                    PlaybackClock& clock,
                                    ara::log::Logger& logger,
                                    ProviderPort& port);

}  // namespace provider
}  // namespace fcw

#endif  // APPS_RADAR_PROVIDER_PROVIDER_APP_H_
