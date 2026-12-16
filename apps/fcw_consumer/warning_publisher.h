// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef APPS_FCW_CONSUMER_WARNING_PUBLISHER_H_
#define APPS_FCW_CONSUMER_WARNING_PUBLISHER_H_

#include <cstdint>
#include <memory>

#include "ara/core/result.h"
#include "fcw_core/types.h"

namespace fcw {
namespace consumer {

// REQ-21, REQ-24. Usługa DriverWarning. Nagłówek nie dołącza ara::com
// (D-030). Wszystkie metody wolno wołać tylko z wątku main.
class WarningPublisher {
 public:
  struct UpdateTimes {
    std::uint64_t before_ns;
    std::uint64_t after_ns;
  };

  // Tworzy Skeleton. Usługa nie jest jeszcze oferowana.
  static ara::core::Result<WarningPublisher> Create();

  // Wycofuje ofertę, jeśli nie zrobiło tego StopOffer().
  ~WarningPublisher();
  WarningPublisher(WarningPublisher&& other) noexcept;
  WarningPublisher& operator=(WarningPublisher&& other) = delete;
  WarningPublisher(const WarningPublisher&) = delete;
  WarningPublisher& operator=(const WarningPublisher&) = delete;

  // Pierwsze wywołanie musi być przed Offer() (REQ-24). Jeśli podano times,
  // zapisuje granice Update() z zegara monotonicznego także przy błędzie.
  ara::core::Result<void> Publish(core::WarningLevel level,
                                  std::uint64_t source_timestamp_ns,
                                  UpdateTimes* times = nullptr);

  ara::core::Result<void> Offer();
  void StopOffer();

 private:
  struct Impl;

  explicit WarningPublisher(std::unique_ptr<Impl> impl) noexcept;

  std::unique_ptr<Impl> impl_;
};

}  // namespace consumer
}  // namespace fcw

#endif  // APPS_FCW_CONSUMER_WARNING_PUBLISHER_H_
