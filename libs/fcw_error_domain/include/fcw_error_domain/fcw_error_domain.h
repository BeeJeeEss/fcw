// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef LIBS_FCW_ERROR_DOMAIN_INCLUDE_FCW_ERROR_DOMAIN_FCW_ERROR_DOMAIN_H_
#define LIBS_FCW_ERROR_DOMAIN_INCLUDE_FCW_ERROR_DOMAIN_FCW_ERROR_DOMAIN_H_

#include <cstdint>

#include "ara/core/error_code.h"
#include "ara/core/error_domain.h"

namespace fcw {
namespace error_domain {

// REQ-16. Wartości widoczne w logach obu aplikacji. Zero nie oznacza błędu.
enum class FcwErrc : std::uint8_t {
  // Consumer, REQ-10..12.
  kInvalidDistance = 1,
  kInvalidRelSpeed = 2,
  kInvalidQuality = 3,
  kLowQuality = 4,
  kTooManyObjects = 5,
  kStaleTimestamp = 6,
  kAllObjectsInvalid = 7,

  // Provider, REQ-13 i REQ-27.
  kScenarioFileOpenFailed = 8,
  kScenarioFileReadFailed = 9,
  kScenarioInvalidText = 10,
  kScenarioInvalidHeader = 11,
  kScenarioInvalidColumns = 12,
  kScenarioInvalidRow = 13,
  kScenarioInvalidNumber = 14,
  kScenarioInvalidFrameTime = 15,
  kScenarioRowCountMismatch = 16,
  kScenarioNoFrames = 17,

  kMissingArgument = 18,
  kInvalidArgument = 19
};

class FcwErrorDomain final : public ara::core::ErrorDomain {
 public:
  using Errc = FcwErrc;

  constexpr FcwErrorDomain() noexcept : ErrorDomain(kId) {}

  const char* Name() const noexcept override { return "FcwError"; }

  // REQ-25, REQ-27. Stały opis przyczyny, również dla nieznanego kodu.
  const char* Message(CodeType code) const noexcept override;

  // REQ-17. Wymagane przez ErrorDomain. Wywołanie kończy proces.
  [[noreturn]] void ThrowAsException(
      const ara::core::ErrorCode& code) const noexcept override;

 private:
  // Pierwsze trzy bajty to ASCII "FCW". Najwyższy bit jest wyzerowany.
  static constexpr IdType kId = 0x4643570000000001ULL;
};

// Domena musi istnieć przez cały czas życia każdego ErrorCode.
inline const ara::core::ErrorDomain& GetFcwErrorDomain() noexcept {
  static constexpr FcwErrorDomain kDomain;
  return kDomain;
}

// REQ-16, REQ-27. Dla błędów scenariusza data to numer wiersza od 1.
// Zero oznacza brak dodatkowych danych. Konstruktor ErrorCode szuka tej
// funkcji w przestrzeni nazw FcwErrc.
inline ara::core::ErrorCode MakeErrorCode(
    FcwErrc code, ara::core::ErrorDomain::SupportDataType data = 0) noexcept {
  return {static_cast<ara::core::ErrorDomain::CodeType>(code),
          GetFcwErrorDomain(), data};
}

}  // namespace error_domain
}  // namespace fcw

#endif  // LIBS_FCW_ERROR_DOMAIN_INCLUDE_FCW_ERROR_DOMAIN_FCW_ERROR_DOMAIN_H_
