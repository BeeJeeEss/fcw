// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef APPS_FCW_CONSUMER_RATE_LIMITED_LOG_H_
#define APPS_FCW_CONSUMER_RATE_LIMITED_LOG_H_

#include <cstddef>
#include <cstdint>
#include <map>

#include "ara/core/error_code.h"
#include "ara/log/logger.h"
#include "fcw_error_domain/fcw_error_domain.h"

namespace fcw {
namespace consumer {

// REQ-25. Najwyżej 1 wpis na rodzaj na kLogRateLimitS. Rodzaj to kod błędu
// FCW albo operacja ara::com. now_ns to niemalejący czas lokalny.
class RateLimitedLog {
 public:
  enum class Operation : std::uint8_t { kConnect, kReceive, kPublish };

  // logger musi istnieć dłużej niż ten obiekt.
  explicit RateLimitedLog(ara::log::Logger& logger) noexcept
      : logger_(logger) {}

  // Przyjęta lista z pominiętymi obiektami. Zerowa liczba nie daje wpisu.
  void WarnInvalidObjects(error_domain::FcwErrc error, std::size_t count,
                          std::uint64_t now_ns);

  void WarnRejectedList(error_domain::FcwErrc error, std::uint64_t now_ns);

  void Error(Operation operation, const ara::core::ErrorCode& error,
             std::uint64_t now_ns);

 private:
  ara::log::Logger& logger_;
  std::map<error_domain::FcwErrc, std::uint64_t> last_warning_ns_;
  std::map<Operation, std::uint64_t> last_error_ns_;
};

}  // namespace consumer
}  // namespace fcw

#endif  // APPS_FCW_CONSUMER_RATE_LIMITED_LOG_H_
