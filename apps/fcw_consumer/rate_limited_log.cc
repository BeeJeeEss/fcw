// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "apps/fcw_consumer/rate_limited_log.h"

#include <map>

#include "fcw_core/constants.h"

namespace fcw {
namespace consumer {
namespace {

constexpr std::uint64_t kLogRateLimitNs = core::kLogRateLimitS * 1000000000U;

template <typename Kind>
bool Allow(Kind kind, std::uint64_t now_ns,
           std::map<Kind, std::uint64_t>& last_ns) {
  const auto inserted = last_ns.emplace(kind, now_ns);
  if (inserted.second) {
    return true;
  }
  std::uint64_t& last = inserted.first->second;
  if (now_ns - last < kLogRateLimitNs) {
    return false;
  }
  last = now_ns;
  return true;
}

const char* Describe(RateLimitedLog::Operation operation) {
  switch (operation) {
    case RateLimitedLog::Operation::kConnect:
      return "Blad subskrypcji ObjectList, ponawiam wyszukiwanie:";
    case RateLimitedLog::Operation::kReceive:
      return "Blad GetNewSamples ObjectList:";
    case RateLimitedLog::Operation::kPublish:
      return "Blad Update DriverWarning:";
  }
  return "Blad nieznanej operacji:";
}

}  // namespace

void RateLimitedLog::WarnInvalidObjects(error_domain::FcwErrc error,
                                        std::size_t count,
                                        std::uint64_t now_ns) {
  if (count == 0 || !Allow(error, now_ns, last_warning_ns_)) {
    return;
  }
  logger_.LogWarn() << "Pominieto niepoprawne obiekty:"
                    << static_cast<std::uint64_t>(count)
                    << error_domain::MakeErrorCode(error);
}

void RateLimitedLog::WarnRejectedList(error_domain::FcwErrc error,
                                      std::uint64_t now_ns) {
  if (!Allow(error, now_ns, last_warning_ns_)) {
    return;
  }
  logger_.LogWarn() << "Lista ObjectList odrzucona:"
                    << error_domain::MakeErrorCode(error);
}

void RateLimitedLog::Error(Operation operation,
                           const ara::core::ErrorCode& error,
                           std::uint64_t now_ns) {
  if (!Allow(operation, now_ns, last_error_ns_)) {
    return;
  }
  logger_.LogError() << Describe(operation) << error;
}

}  // namespace consumer
}  // namespace fcw
