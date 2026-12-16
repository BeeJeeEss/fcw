// Copyright 2026 Borys Strzeboński, Konrad Sawina

// F2-11: radar_provider. Jedyny plik z ara/core/initialization.h (D-017).
// Argumenty (D-021, D-028): --scenario <ścieżka bezwzględna>
// [--start-delay-ms <ms>]. Plik jest sprawdzany w całości przed OfferService.

#include <signal.h>

#include <atomic>
#include <cstdint>
#include <cstdlib>
#include <string>
#include <utility>

#include "apps/radar_provider/object_list_host.h"
#include "apps/radar_provider/provider_app.h"
#include "ara/core/error_code.h"
#include "ara/core/initialization.h"
#include "ara/log/logger.h"

namespace {

std::atomic_bool g_stop_requested{false};

// Handler tylko ustawia flagę. Pętla odtwarzania widzi ją najpóźniej po
// kCyclePeriodMs (architektura 4.5).
void HandleSigTerm(int /*signal_number*/) { g_stop_requested = true; }

bool RegisterSigTermHandler() {
  struct sigaction action{};
  action.sa_handler = HandleSigTerm;
  sigemptyset(&action.sa_mask);
  action.sa_flags = 0;
  return sigaction(SIGTERM, &action, nullptr) == 0;
}

// REQ-25, REQ-27. Wpis Error z ścieżką, numerem wiersza i tekstem z Message().
void LogScenarioError(ara::log::Logger& logger, const std::string& path,
                      const ara::core::ErrorCode& error) {
  logger.LogError() << "Blad scenariusza:" << path.c_str() << "wiersz:"
                    << static_cast<std::uint64_t>(error.SupportData())
                    << error.Message().data();
}

int Run(ara::log::Logger& logger, int argc, char* argv[]) {
  if (!RegisterSigTermHandler()) {
    logger.LogError() << "Blad: nie udalo sie ustawic obslugi SIGTERM";
    return EXIT_FAILURE;
  }
  auto parsed = fcw::provider::ParseOptions(argc, argv);
  if (!parsed.HasValue()) {
    logger.LogError() << "Blad argumentow procesu:"
                      << parsed.Error().Message().data();
    return EXIT_FAILURE;
  }
  const fcw::provider::Options& options = parsed.Value();
  logger.LogInfo() << "Start radar_provider, scenariusz:"
                   << options.scenario_path.c_str();

  auto loaded = fcw::provider::LoadScenario(options.scenario_path);
  if (!loaded.HasValue()) {
    LogScenarioError(logger, options.scenario_path, loaded.Error());
    return EXIT_FAILURE;
  }
  const fcw::scenario_reader::Scenario& frames = loaded.Value();

  auto created = fcw::provider::ObjectListHost::Create();
  if (!created.HasValue()) {
    logger.LogError() << "Blad tworzenia skeletonu ObjectList:"
                      << created.Error();
    return EXIT_FAILURE;
  }
  fcw::provider::ObjectListHost host = std::move(created).Value();
  fcw::provider::SystemPlaybackClock clock;
  auto ran = fcw::provider::RunProvider(frames, options.start_delay,
                                        g_stop_requested, clock, logger, host);
  if (!ran.HasValue()) {
    return EXIT_FAILURE;
  }
  logger.LogInfo() << "Stop radar_provider";
  return EXIT_SUCCESS;
}

}  // namespace

int main(int argc, char* argv[]) {
  // D-031. Przy nieudanym Initialize nie ma loggera, więc bez wpisu.
  if (!ara::core::Initialize().HasValue()) {
    return EXIT_FAILURE;
  }
  ara::log::Logger& logger = ara::log::CreateLogger(
      "RADP", "radar_provider FCW", ara::log::LogLevel::kInfo);
  const int exit_code = Run(logger, argc, argv);
  // D-031. Błąd Deinitialize kończy proces bez wpisu w logu.
  if (!ara::core::Deinitialize().HasValue()) {
    return EXIT_FAILURE;
  }
  return exit_code;
}
