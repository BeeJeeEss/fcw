// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "apps/fcw_consumer/consumer_app.h"

#include <algorithm>
#include <cstdint>
#include <utility>
#include <vector>

#include "apps/fcw_consumer/object_list_receiver.h"
#include "apps/fcw_consumer/rate_limited_log.h"
#include "apps/fcw_consumer/type_conversion.h"
#include "apps/fcw_consumer/warning_publisher.h"
#include "ara/core/steady_clock.h"
#include "ara/exec/execution_client.h"
#include "fcw_core/constants.h"
#include "fcw_core/warning_logic.h"

namespace fcw {
namespace consumer {
namespace {

using VoidResult = ara::core::Result<void>;

constexpr std::uint64_t kNsPerMs = 1000000;
constexpr std::uint64_t kCyclePeriodNs = core::kCyclePeriodMs * kNsPerMs;
constexpr std::uint64_t kDataTimeoutNs = core::kDataTimeoutMs * kNsPerMs;

std::uint64_t NowNs() {
  return static_cast<std::uint64_t>(
      ara::core::SteadyClock::now().time_since_epoch().count());
}

const char* LevelName(core::WarningLevel level) {
  switch (level) {
    case core::WarningLevel::kNone:
      return "kNone";
    case core::WarningLevel::kPreliminary:
      return "kPreliminary";
    case core::WarningLevel::kCollision:
      return "kCollision";
    case core::WarningLevel::kUnavailable:
      return "kUnavailable";
  }
  return "nieznany";
}

VoidResult LogFailure(ara::log::Logger& logger, const char* operation,
                      const ara::core::ErrorCode& error) {
  logger.LogError() << operation << error;
  return VoidResult::FromError(error);
}

// Stan i decyzje pętli głównej. Wyłącznie wątek main.
class ConsumerLoop {
 public:
  ConsumerLoop(ara::log::Logger& logger, WarningPublisher& publisher,
               ObjectListReceiver& receiver)
      : logger_(logger),
        publisher_(publisher),
        receiver_(receiver),
        rate_limited_log_(logger) {}

  // REQ-20. Dane przed timeoutem, więc kUnavailable nie nadpisze poziomu
  // z listy, która właśnie przyszła.
  VoidResult Run(const std::atomic_bool& stop) {
    VoidResult result = StartFinding();
    while (result.HasValue() && !stop) {
      receiver_.WaitUntil(NextDeadlineNs(NowNs()));
      result = UpdateConnection(NowNs());
      ReceiveLists();
      CheckTimeout(NowNs());
    }
    return result;
  }

 private:
  // Najbliższy termin: timeout danych, publikacja w degradacji albo
  // sprawdzenie znacznika zatrzymania.
  std::uint64_t NextDeadlineNs(std::uint64_t now_ns) const {
    const std::uint64_t event_ns = level_ == core::WarningLevel::kUnavailable
                                       ? next_publication_ns_
                                       : accepted_at_ns_ + kDataTimeoutNs;
    return std::min(now_ns + kCyclePeriodNs, event_ns);
  }

  VoidResult StartFinding() {
    const VoidResult started = receiver_.StartFinding();
    if (!started.HasValue()) {
      return LogFailure(logger_,
                        "Blad StartFindService ObjectList:", started.Error());
    }
    return {};
  }

  // REQ-23. Tylko nieudane StartFindService kończy pracę.
  VoidResult UpdateConnection(std::uint64_t now_ns) {
    const auto connected = receiver_.TryConnect(now_ns);
    if (!connected.HasValue()) {
      rate_limited_log_.Error(RateLimitedLog::Operation::kConnect,
                              connected.Error(), now_ns);
      return StartFinding();
    }
    if (connected.Value()) {
      logger_.LogInfo() << "Znaleziono usluge ObjectList, subskrypcja aktywna";
    }
    return {};
  }

  void ReceiveLists() {
    std::vector<core::ObjectList> lists;
    const VoidResult taken = receiver_.TakeLists(lists);
    if (!taken.HasValue()) {
      rate_limited_log_.Error(RateLimitedLog::Operation::kReceive,
                              taken.Error(), NowNs());
    }
    for (const core::ObjectList& list : lists) {
      ProcessList(list, NowNs());
    }
  }

  // REQ-12, REQ-21. Publikacja po każdej liście. Odrzucona nie zmienia
  // poziomu ani czasu. Wpisy dopiero po publikacji (REQ-20).
  void ProcessList(const core::ObjectList& list, std::uint64_t now_ns) {
    const auto processed = logic_.ProcessList(list, now_ns);
    if (!processed.HasValue()) {
      Publish(now_ns, "odrzucona", list.timestamp_ns);
      rate_limited_log_.WarnRejectedList(ToFcwErrc(processed.Error()), now_ns);
      return;
    }
    const core::WarningDecision& decision = processed.Value();
    const core::WarningLevel old_level = level_;
    level_ = decision.level;
    source_timestamp_ns_ = decision.timestamp_ns;
    accepted_at_ns_ = now_ns;
    Publish(now_ns, "lista", list.timestamp_ns);
    if (decision.exited_degradation) {
      logger_.LogWarn() << "Koniec degradacji";
    }
    LogLevelChange(old_level, decision.ttc, decision.id);
    LogInvalidObjects(decision, now_ns);
  }

  // REQ-14, REQ-15, REQ-21.
  void CheckTimeout(std::uint64_t now_ns) {
    const core::TimeoutStatus status = logic_.CheckTimeout(now_ns);
    if (status.entered_degradation) {
      const core::WarningLevel old_level = level_;
      level_ = core::WarningLevel::kUnavailable;
      Publish(now_ns, "timeout", 0);
      logger_.LogWarn()
          << "Wejscie w degradacje, brak poprawnej ObjectList od ms:"
          << (now_ns - accepted_at_ns_) / kNsPerMs;
      LogLevelChange(old_level, core::Ttc{}, 0);
    } else if (status.degraded && now_ns >= next_publication_ns_) {
      Publish(now_ns, "okresowa", 0);
    }
  }

  void Publish(std::uint64_t now_ns, const char* reason,
               std::uint64_t list_ns) {
    WarningPublisher::UpdateTimes times{};
    const VoidResult published =
        publisher_.Publish(level_, source_timestamp_ns_, &times);
    next_publication_ns_ = now_ns + kCyclePeriodNs;
    const bool success = published.HasValue();
    if (!success) {
      rate_limited_log_.Error(RateLimitedLog::Operation::kPublish,
                              published.Error(), now_ns);
    }
    logger_.LogDebug() << "Publikacja: przyczyna=" << reason
                       << "lista_ns=" << list_ns
                       << "source_ns=" << source_timestamp_ns_
                       << "przyjeto_ns=" << accepted_at_ns_
                       << "przed_ns=" << times.before_ns
                       << "po_ns=" << times.after_ns
                       << "poziom=" << static_cast<std::uint32_t>(level_)
                       << "wynik=" << (success ? "ok" : "blad");
  }

  // REQ-25. id ma znaczenie tylko razem z TTC.
  void LogLevelChange(core::WarningLevel old_level, const core::Ttc& ttc,
                      std::uint32_t id) {
    if (level_ == old_level) {
      return;
    }
    if (ttc.has_ttc) {
      logger_.LogInfo() << "Zmiana poziomu ostrzezenia:" << LevelName(old_level)
                        << "->" << LevelName(level_) << "TTC [s]:" << ttc.ttc_s
                        << "id:" << id;
    } else {
      logger_.LogInfo() << "Zmiana poziomu ostrzezenia:" << LevelName(old_level)
                        << "->" << LevelName(level_) << "bez TTC i id obiektu";
    }
  }

  // REQ-25. Obiekt poza zasięgiem nie jest błędem i nie daje wpisu.
  void LogInvalidObjects(const core::WarningDecision& decision,
                         std::uint64_t now_ns) {
    using error_domain::FcwErrc;
    rate_limited_log_.WarnInvalidObjects(
        FcwErrc::kInvalidDistance, decision.invalid_distance_count, now_ns);
    rate_limited_log_.WarnInvalidObjects(
        FcwErrc::kInvalidRelSpeed, decision.invalid_rel_speed_count, now_ns);
    rate_limited_log_.WarnInvalidObjects(
        FcwErrc::kInvalidQuality, decision.invalid_quality_count, now_ns);
    rate_limited_log_.WarnInvalidObjects(FcwErrc::kLowQuality,
                                         decision.low_quality_count, now_ns);
  }

  ara::log::Logger& logger_;
  WarningPublisher& publisher_;
  ObjectListReceiver& receiver_;
  RateLimitedLog rate_limited_log_;
  core::WarningLogic logic_;
  core::WarningLevel level_ = core::WarningLevel::kUnavailable;
  std::uint64_t source_timestamp_ns_ = 0;  // Z ostatniej przyjętej listy.
  std::uint64_t accepted_at_ns_ = 0;
  std::uint64_t next_publication_ns_ = 0;
};

}  // namespace

VoidResult RunConsumer(const std::atomic_bool& stop, ara::log::Logger& logger) {
  auto created_publisher = WarningPublisher::Create();
  if (!created_publisher.HasValue()) {
    return LogFailure(logger, "Blad tworzenia skeletonu DriverWarning:",
                      created_publisher.Error());
  }
  // Przed odbiornikiem, więc proxy znika przed Skeletonem.
  WarningPublisher publisher = std::move(created_publisher).Value();
  auto created_receiver = ObjectListReceiver::Create();
  if (!created_receiver.HasValue()) {
    return LogFailure(logger, "Blad konfiguracji portu ObjectList:",
                      created_receiver.Error());
  }
  ObjectListReceiver receiver = std::move(created_receiver).Value();

  const VoidResult published =
      publisher.Publish(core::WarningLevel::kUnavailable, 0);
  if (!published.HasValue()) {
    return LogFailure(
        logger, "Blad pierwszego Update DriverWarning:", published.Error());
  }
  const VoidResult offered = publisher.Offer();
  if (!offered.HasValue()) {
    return LogFailure(logger,
                      "Blad OfferService DriverWarning:", offered.Error());
  }
  const VoidResult reported = ara::exec::ExecutionClient{}.ReportExecutionState(
      ara::exec::ExecutionState::kRunning);
  if (!reported.HasValue()) {
    return LogFailure(logger,
                      "Blad ReportExecutionState kRunning:", reported.Error());
  }
  logger.LogInfo() << "kRunning zgloszony";

  ConsumerLoop loop(logger, publisher, receiver);
  VoidResult result = loop.Run(stop);

  const VoidResult stopped = receiver.Stop();
  if (!stopped.HasValue()) {
    logger.LogError() << "Blad UnsetReceiveHandler ObjectList:"
                      << stopped.Error();
  }
  publisher.StopOffer();
  return result;
}

}  // namespace consumer
}  // namespace fcw
