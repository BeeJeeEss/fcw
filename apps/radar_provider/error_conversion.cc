// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "apps/radar_provider/error_conversion.h"

#include <cstddef>
#include <limits>

#include "fcw_error_domain/fcw_error_domain.h"

namespace fcw {
namespace provider {
namespace {

error_domain::FcwErrc ToFcwError(scenario_reader::ScenarioErrorCode code) {
  using Code = scenario_reader::ScenarioErrorCode;
  using error_domain::FcwErrc;
  switch (code) {
    case Code::kFileOpenFailed:
      return FcwErrc::kScenarioFileOpenFailed;
    case Code::kFileReadFailed:
      return FcwErrc::kScenarioFileReadFailed;
    case Code::kInvalidText:
      return FcwErrc::kScenarioInvalidText;
    case Code::kInvalidHeader:
      return FcwErrc::kScenarioInvalidHeader;
    case Code::kInvalidColumns:
      return FcwErrc::kScenarioInvalidColumns;
    case Code::kInvalidRow:
      return FcwErrc::kScenarioInvalidRow;
    case Code::kInvalidNumber:
      return FcwErrc::kScenarioInvalidNumber;
    case Code::kInvalidFrameTime:
      return FcwErrc::kScenarioInvalidFrameTime;
    case Code::kRowCountMismatch:
      return FcwErrc::kScenarioRowCountMismatch;
    case Code::kNoFrames:
      return FcwErrc::kScenarioNoFrames;
  }
  return FcwErrc::kScenarioFileReadFailed;
}

}  // namespace

ara::core::ErrorCode ToErrorCode(
    scenario_reader::ScenarioError error) noexcept {
  using Data = ara::core::ErrorDomain::SupportDataType;
  // CAPI ma tylko 31 bitów na dodatni numer. Przy braku reprezentacji
  // zgłaszamy brak danych zamiast numeru innego wiersza.
  constexpr std::size_t kMaxLine = std::numeric_limits<Data>::max();
  const Data line = error.line <= kMaxLine ? static_cast<Data>(error.line) : 0;
  return error_domain::MakeErrorCode(ToFcwError(error.code), line);
}

}  // namespace provider
}  // namespace fcw
