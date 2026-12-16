// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include <signal.h>

#include <atomic>
#include <cerrno>
#include <cstdint>
#include <cstdlib>

#include "apps/fcw_consumer/consumer_app.h"
#include "ara/core/initialization.h"
#include "ara/log/logger.h"

namespace {

std::atomic_bool g_stop{false};

// REQ-26. Tylko znacznik. Pętla główna sprawdza go co kCyclePeriodMs.
void HandleSigTerm(int /*signal_number*/) { g_stop = true; }

bool RegisterSigTermHandler() {
  struct sigaction action{};
  action.sa_handler = HandleSigTerm;
  sigemptyset(&action.sa_mask);
  return sigaction(SIGTERM, &action, nullptr) == 0;
}

int Run() {
  ara::log::Logger& logger =
      ara::log::CreateLogger("FCWC", "FCW consumer", ara::log::LogLevel::kInfo);
  logger.LogInfo() << "fcw_consumer started";
  if (!RegisterSigTermHandler()) {
    const std::int32_t error = errno;  // Przed wpisem, który może go zmienić.
    logger.LogError() << "SIGTERM handler registration failed, errno:" << error;
    return EXIT_FAILURE;
  }
  const auto result = fcw::consumer::RunConsumer(g_stop, logger);
  logger.LogInfo() << "fcw_consumer stopped";
  return result.HasValue() ? EXIT_SUCCESS : EXIT_FAILURE;
}

}  // namespace

int main() {
  // D-031. Poza okresem Initialize..Deinitialize bez wpisów w logu.
  const auto initialized = ara::core::Initialize();
  if (!initialized.HasValue()) {
    return EXIT_FAILURE;
  }
  const int exit_code = Run();
  const auto deinitialized = ara::core::Deinitialize();
  if (!deinitialized.HasValue()) {
    return EXIT_FAILURE;
  }
  return exit_code;
}
