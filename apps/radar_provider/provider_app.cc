// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "apps/radar_provider/provider_app.h"

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <string>
#include <utility>

#include "apps/radar_provider/error_conversion.h"
#include "apps/radar_provider/frame_conversion.h"
#include "fcw_error_domain/fcw_error_domain.h"

namespace fcw {
namespace provider {
namespace {

using Clock = PlaybackClock::Clock;

constexpr char kScenarioOption[] = "--scenario";
constexpr char kStartDelayOption[] = "--start-delay-ms";

template <typename T>
ara::core::Result<T> Fail(error_domain::FcwErrc code) {
  return ara::core::Result<T>(error_domain::MakeErrorCode(code));
}

// Akceptuje tylko cyfry ASCII w zakresie 0..kMaxStartDelayMs. Wartość nigdy
// nie przekracza kMaxStartDelayMs przed kolejnym mnożeniem, więc nie ma
// przepełnienia.
bool ParseDelayMs(const char* text, std::chrono::milliseconds* delay) {
  if (*text == '\0') {
    return false;
  }
  std::int64_t value = 0;
  for (const char* c = text; *c != '\0'; ++c) {
    if (*c < '0' || *c > '9') {
      return false;
    }
    value = value * 10 + (*c - '0');
    if (value > kMaxStartDelayMs) {
      return false;
    }
  }
  *delay = std::chrono::milliseconds(value);
  return true;
}

}  // namespace

ara::core::Result<Options> ParseOptions(int argc, const char* const argv[]) {
  Options options;
  bool has_scenario = false;
  bool has_delay = false;
  for (int i = 1; i < argc; ++i) {
    const std::string arg = argv[i];
    if (arg != kScenarioOption && arg != kStartDelayOption) {
      return Fail<Options>(error_domain::FcwErrc::kInvalidArgument);
    }
    if (i + 1 >= argc) {
      return Fail<Options>(error_domain::FcwErrc::kMissingArgument);
    }
    const char* value = argv[++i];
    if (arg == kScenarioOption) {
      if (has_scenario || value[0] != '/') {
        return Fail<Options>(error_domain::FcwErrc::kInvalidArgument);
      }
      options.scenario_path = value;
      has_scenario = true;
    } else {
      if (has_delay || !ParseDelayMs(value, &options.start_delay)) {
        return Fail<Options>(error_domain::FcwErrc::kInvalidArgument);
      }
      has_delay = true;
    }
  }
  if (!has_scenario) {
    return Fail<Options>(error_domain::FcwErrc::kMissingArgument);
  }
  return ara::core::Result<Options>(std::move(options));
}

ara::core::Result<scenario_reader::Scenario> LoadScenario(
    const std::string& path) {
  auto read = scenario_reader::ReadScenario(path);
  if (!read.HasValue()) {
    return ara::core::Result<scenario_reader::Scenario>(
        ToErrorCode(read.Error()));
  }
  return ara::core::Result<scenario_reader::Scenario>(std::move(read).Value());
}

void PlayScenario(const scenario_reader::Scenario& frames,
                  std::chrono::milliseconds start_delay,
                  const std::atomic_bool& stop, PlaybackClock& clock,
                  ara::log::Logger& logger, ProviderPort& port) {
  const Clock::duration cycle = std::chrono::milliseconds(kCyclePeriodMs);
  const std::chrono::milliseconds error_interval(kSendErrorIntervalMs);

  // Odcinki najwyżej jednego okresu, żeby SIGTERM działał od razu
  // (architektura 4.5).
  auto wait_until = [&stop, &clock, cycle](Clock::time_point target) {
    while (!stop) {
      const Clock::time_point now = clock.Now();
      if (now >= target) {
        return;
      }
      clock.SleepFor(std::min(target - now, cycle));
    }
  };

  const Clock::time_point origin = clock.Now() + start_delay;
  logger.LogInfo() << "Start odtwarzania, opoznienie ms:"
                   << static_cast<std::uint64_t>(start_delay.count());

  bool error_logged = false;
  Clock::time_point last_error_log{};
  for (std::size_t index = 0; index < frames.size(); ++index) {
    // Termin ramki k liczony od origin, więc odchyłki nie sumują się (REQ-19).
    // Format gwarantuje czas ramki k × kCyclePeriodMs, więc indeks wystarcza.
    const Clock::time_point due =
        origin + cycle * static_cast<std::int64_t>(index);
    wait_until(due);
    if (stop) {
      return;
    }
    const auto& frame = frames[index];
    const auto sent = port.Send(ToObjectList(frame));
    const std::uint64_t frame_number = static_cast<std::uint64_t>(index) + 1U;
    if (!sent.HasValue()) {
      const Clock::time_point now = clock.Now();
      if (!error_logged || now - last_error_log >= error_interval) {
        logger.LogError() << "Blad wyslania listy, ramka:" << frame_number
                          << sent.Error();
        error_logged = true;
        last_error_log = now;
      }
    }
    logger.LogDebug() << "Cykl, ramka:" << frame_number << "obiektow:"
                      << static_cast<std::uint64_t>(frame.objects.size());
  }

  logger.LogInfo() << "Koniec scenariusza, ramek:"
                   << static_cast<std::uint64_t>(frames.size());
  // Usługa nadal oferowana, bez nowych list, aż do stop (REQ-27).
  while (!stop) {
    clock.SleepFor(cycle);
  }
}

ara::core::Result<void> RunProvider(const scenario_reader::Scenario& frames,
                                    std::chrono::milliseconds start_delay,
                                    const std::atomic_bool& stop,
                                    PlaybackClock& clock,
                                    ara::log::Logger& logger,
                                    ProviderPort& port) {
  auto offered = port.Offer();
  if (!offered.HasValue()) {
    logger.LogError() << "Blad OfferService ObjectList:" << offered.Error();
    return offered;
  }
  auto running = port.ReportRunning();
  if (!running.HasValue()) {
    logger.LogError() << "Blad ReportExecutionState kRunning:"
                      << running.Error();
    port.StopOffer();
    return running;
  }
  logger.LogInfo() << "kRunning zgloszony";
  PlayScenario(frames, start_delay, stop, clock, logger, port);
  port.StopOffer();
  return ara::core::Result<void>();
}

}  // namespace provider
}  // namespace fcw
