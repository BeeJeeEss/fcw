// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "fcw_error_domain/fcw_error_domain.h"

#include "ara/core/abort.h"

namespace fcw {
namespace error_domain {

const char* FcwErrorDomain::Message(CodeType code) const noexcept {
  // CodeType ma 32 bity. Po zawężeniu np. 257 nie może oznaczać kodu 1.
  const auto error = static_cast<Errc>(code);
  if (static_cast<CodeType>(error) == code) {
    switch (error) {
      case Errc::kInvalidDistance:
        return "Invalid object distance";
      case Errc::kInvalidRelSpeed:
        return "Invalid relative speed";
      case Errc::kInvalidQuality:
        return "Object quality outside 0-100%";
      case Errc::kLowQuality:
        return "Object quality below threshold";
      case Errc::kTooManyObjects:
        return "Object list exceeds size limit";
      case Errc::kStaleTimestamp:
        return "Object list timestamp did not increase";
      case Errc::kAllObjectsInvalid:
        return "All objects in the list are invalid";
      case Errc::kScenarioFileOpenFailed:
        return "Cannot open scenario file";
      case Errc::kScenarioFileReadFailed:
        return "Cannot read scenario file";
      case Errc::kScenarioInvalidText:
        return "Invalid scenario text encoding or line ending";
      case Errc::kScenarioInvalidHeader:
        return "Invalid scenario header";
      case Errc::kScenarioInvalidColumns:
        return "Missing or invalid scenario column names";
      case Errc::kScenarioInvalidRow:
        return "Invalid scenario data row";
      case Errc::kScenarioInvalidNumber:
        return "Invalid or out-of-range number in scenario";
      case Errc::kScenarioInvalidFrameTime:
        return "Invalid scenario frame time";
      case Errc::kScenarioRowCountMismatch:
        return "Scenario row count differs from header";
      case Errc::kScenarioNoFrames:
        return "Scenario contains no frames";
      case Errc::kMissingArgument:
        return "Missing command-line argument";
      case Errc::kInvalidArgument:
        return "Invalid command-line argument";
    }
  }
  return "Unknown FCW error";
}

void FcwErrorDomain::ThrowAsException(
    const ara::core::ErrorCode& code) const noexcept {
  ara::core::Abort(Message(code.Value()));
}

}  // namespace error_domain
}  // namespace fcw
