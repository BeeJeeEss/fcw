// Copyright 2026 Borys Strzeboński, Konrad Sawina
//
// F2-01: atrapa radar_provider do sprawdzenia wdrozenia z config/fcw/. To nie
// jest kod FCW. Argumenty jak w manifescie (D-021):
//   --scenario <sciezka bezwzgledna>  plik musi dac sie otworzyc
//   --start-delay-ms <ms>             opoznienie pierwszej listy
// Oferuje ObjectList, raportuje kRunning i do SIGTERM wysyla co kSendPeriod
// liste z jednym obiektem. Bez wyjatkow: kazdy ara::core::Result sprawdzany.

#include <signal.h>

#include <atomic>
#include <cerrno>
#include <chrono>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <string>
#include <thread>
#include <utility>

#include "ara/core/initialization.h"
#include "ara/core/instance_specifier.h"
#include "ara/exec/execution_client.h"
#include "ara/log/logger.h"
#include "fcw/service/objectlist_skeleton.h"

namespace {

using fcw::service::ObjectListType;
using fcw::service::RadarObjectType;
using fcw::service::skeleton::ObjectListSkeleton;

constexpr char kObjectListPort[] = "radar_provider/provider/object_list_PPort";
constexpr char kScenarioArgument[] = "--scenario";
constexpr char kStartDelayArgument[] = "--start-delay-ms";
constexpr std::uint64_t kMaxStartDelayMs = 600000U;
constexpr std::chrono::milliseconds kSendPeriod{100};
constexpr std::chrono::milliseconds kPollPeriod{20};

std::atomic_bool g_continue_execution{true};

void SigTermHandler(int signal_number) {
  if (signal_number == SIGTERM) {
    g_continue_execution = false;
  }
}

bool RegisterSigTermHandler() {
  struct sigaction action{};
  action.sa_handler = SigTermHandler;
  action.sa_flags = 0;
  sigemptyset(&action.sa_mask);
  return sigaction(SIGTERM, &action, nullptr) == 0;
}

struct Options {
  std::string scenario;
  std::chrono::milliseconds start_delay{0};
};

bool ParseDelay(char const* text, std::chrono::milliseconds* delay) {
  if (text[0] < '0' || text[0] > '9') {
    return false;
  }
  char* end = nullptr;
  errno = 0;
  std::uint64_t value = std::strtoull(text, &end, 10);
  if (errno != 0 || *end != '\0' || value > kMaxStartDelayMs) {
    return false;
  }
  *delay = std::chrono::milliseconds{value};
  return true;
}

bool ParseOptions(int argc, char* argv[], Options* options) {
  for (int i = 1; i < argc; ++i) {
    if (i + 1 >= argc) {
      return false;
    }
    if (std::strcmp(argv[i], kScenarioArgument) == 0) {
      ++i;
      options->scenario = argv[i];
    } else if (std::strcmp(argv[i], kStartDelayArgument) == 0) {
      ++i;
      if (!ParseDelay(argv[i], &options->start_delay)) {
        return false;
      }
    } else {
      return false;
    }
  }
  return !options->scenario.empty() && options->scenario[0] == '/';
}

ObjectListType MakeList(std::uint64_t index) {
  ObjectListType list{};
  list.timestamp_ns = index;
  RadarObjectType object{};
  object.id = 1U;
  object.distance_m = 50.0;
  object.rel_speed_mps = -5.0;
  object.quality_pct = 100U;
  list.objects.push_back(object);
  return list;
}

bool SendLoop(ara::log::Logger& logger, ObjectListSkeleton& skeleton,
              std::chrono::milliseconds delay) {
  std::uint64_t sent = 0U;
  auto next_send = std::chrono::steady_clock::now() + delay;
  while (g_continue_execution) {
    if (std::chrono::steady_clock::now() >= next_send) {
      auto result = skeleton.object_list.Send(MakeList(sent));
      if (!result) {
        logger.LogError() << "F2 stub: Send object_list:" << result.Error();
        return false;
      }
      ++sent;
      if (sent == 1U) {
        logger.LogInfo() << "F2 stub: first list sent";
      }
      next_send += kSendPeriod;
    }
    std::this_thread::sleep_for(kPollPeriod);
  }
  logger.LogInfo() << "F2 stub: lists sent" << sent;
  return true;
}

int Run(ara::log::Logger& logger, int argc, char* argv[]) {
  Options options;
  if (!ParseOptions(argc, argv, &options)) {
    logger.LogError() << "F2 stub: bad process arguments";
    return EXIT_FAILURE;
  }
  std::ifstream scenario(options.scenario);
  if (!scenario.is_open()) {
    logger.LogError() << "F2 stub: cannot open scenario"
                      << options.scenario.c_str();
    return EXIT_FAILURE;
  }
  logger.LogInfo() << "F2 stub: scenario" << options.scenario.c_str()
                   << "start delay ms"
                   << static_cast<std::uint64_t>(options.start_delay.count());
  if (!RegisterSigTermHandler()) {
    logger.LogError() << "F2 stub: unable to register SIGTERM";
    return EXIT_FAILURE;
  }
  auto port = ara::core::InstanceSpecifier::Create(kObjectListPort);
  if (!port) {
    logger.LogError() << "F2 stub: invalid instance specifier";
    return EXIT_FAILURE;
  }
  auto created = ObjectListSkeleton::Create(port.Value());
  if (!created) {
    logger.LogError() << "F2 stub: ObjectList skeleton:" << created.Error();
    return EXIT_FAILURE;
  }
  ObjectListSkeleton skeleton = std::move(created).Value();
  auto offered = skeleton.OfferService();
  if (!offered) {
    logger.LogError() << "F2 stub: OfferService ObjectList:" << offered.Error();
    return EXIT_FAILURE;
  }
  auto reported = ara::exec::ExecutionClient{}.ReportExecutionState(
      ara::exec::ExecutionState::kRunning);
  if (!reported) {
    logger.LogError() << "F2 stub: ReportExecutionState:" << reported.Error();
    skeleton.StopOfferService();
    return EXIT_FAILURE;
  }
  bool ok = SendLoop(logger, skeleton, options.start_delay);
  skeleton.StopOfferService();
  logger.LogInfo() << "F2 stub: stopped";
  return ok ? EXIT_SUCCESS : EXIT_FAILURE;
}

}  // namespace

int main(int argc, char* argv[]) {
  if (!ara::core::Initialize()) {
    return EXIT_FAILURE;
  }
  ara::log::Logger& logger = ara::log::CreateLogger(
      "RADP", "radar_provider F2 stub", ara::log::LogLevel::kInfo);
  int exit_code = Run(logger, argc, argv);
  if (!ara::core::Deinitialize()) {
    return EXIT_FAILURE;
  }
  return exit_code;
}
