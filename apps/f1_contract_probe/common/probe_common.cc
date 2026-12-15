// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "common/probe_common.h"

#include <pthread.h>
#include <signal.h>
#include <sys/syscall.h>
#include <unistd.h>

#include <cerrno>
#include <cstdlib>
#include <cstring>
#include <string>
#include <thread>

namespace fcw_probe {

namespace {

constexpr char kLateArgument[] = "--late";
constexpr char kStartDelayArgument[] = "--start-delay-ms";
constexpr std::uint64_t kMaxStartDelayMs = 600000U;

std::int64_t CurrentThreadId() { return syscall(SYS_gettid); }

void SigTermHandler(int signal_number) {
  if (signal_number == SIGTERM) {
    g_continue_execution = false;
  }
}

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

}  // namespace

std::atomic_bool g_continue_execution{true};

bool ParseOptions(int argc, char* argv[], Options* options) {
  for (int i = 1; i < argc; ++i) {
    if (std::strcmp(argv[i], kLateArgument) == 0) {
      options->late = true;
    } else if (std::strcmp(argv[i], kStartDelayArgument) == 0 && i + 1 < argc) {
      ++i;
      if (!ParseDelay(argv[i], &options->start_delay)) {
        return false;
      }
    } else {
      return false;
    }
  }
  return true;
}

bool RegisterSigTermHandler() {
  struct sigaction action{};
  action.sa_handler = SigTermHandler;
  action.sa_flags = 0;
  sigemptyset(&action.sa_mask);
  return sigaction(SIGTERM, &action, nullptr) == 0;
}

bool SleepUnlessStopped(std::chrono::milliseconds total) {
  auto deadline = std::chrono::steady_clock::now() + total;
  while (g_continue_execution && std::chrono::steady_clock::now() < deadline) {
    std::this_thread::sleep_for(kPollPeriod);
  }
  return g_continue_execution;
}

std::uint64_t DoubleBits(double value) {
  std::uint64_t bits = 0U;
  static_assert(sizeof(bits) == sizeof(value), "double must be 64-bit");
  std::memcpy(&bits, &value, sizeof(bits));
  return bits;
}

double DoubleFromBits(std::uint64_t bits) {
  double value = 0.0;
  std::memcpy(&value, &bits, sizeof(value));
  return value;
}

std::string ToHex64(std::uint64_t bits) {
  constexpr char kDigits[] = "0123456789abcdef";
  std::string text = "0x";
  for (int shift = 60; shift >= 0; shift -= 4) {
    text.push_back(kDigits[(bits >> shift) & 0xFU]);
  }
  return text;
}

std::uint64_t SteadyNowNs() {
  return static_cast<std::uint64_t>(
      std::chrono::duration_cast<std::chrono::nanoseconds>(
          std::chrono::steady_clock::now().time_since_epoch())
          .count());
}

FindCall MakeFindCall(std::size_t handle_count) {
  FindCall call;
  call.time_ns = SteadyNowNs();
  call.handle_count = handle_count;
  call.thread_id = CurrentThreadId();
  char name[16] = {};
  if (pthread_getname_np(pthread_self(), name, sizeof(name)) == 0) {
    call.thread_name = name;
  }
  return call;
}

RecordFile::RecordFile(std::string const& name) : out_(kRecordDir + name) {}

bool RecordFile::IsOpen() const { return out_.is_open(); }

void RecordFile::Process(int argc, char* argv[]) {
  for (int i = 0; i < argc; ++i) {
    out_ << "A argv[" << i << "] " << argv[i] << "\n";
  }
  char cwd[4096] = {};
  bool has_cwd = getcwd(cwd, sizeof(cwd)) != nullptr;
  out_ << "A cwd " << (has_cwd ? cwd : "?") << "\n"
       << "A uid " << getuid() << "\n"
       << "A pid " << getpid() << "\n"
       << "A tid " << CurrentThreadId() << std::endl;
}

void RecordFile::List(fcw::service::ObjectListType const& list) {
  std::string timestamp = ToHex64(list.timestamp_ns);
  out_ << "L " << timestamp << " " << list.objects.size() << " "
       << SteadyNowNs() << "\n";
  std::uint32_t index = 0U;
  for (auto const& object : list.objects) {
    out_ << "O " << timestamp << " " << index << " " << object.id << " "
         << ToHex64(DoubleBits(object.distance_m)) << " "
         << ToHex64(DoubleBits(object.rel_speed_mps)) << " "
         << static_cast<std::uint32_t>(object.quality_pct) << "\n";
    ++index;
  }
  out_.flush();
}

void RecordFile::Warning(char const* source,
                         fcw::service::DriverWarningType const& warning) {
  out_ << "W " << source << " " << static_cast<std::uint32_t>(warning.level)
       << " " << ToHex64(warning.source_timestamp_ns) << " " << SteadyNowNs()
       << std::endl;
}

void RecordFile::Find(FindCall const& call) {
  out_ << "F " << call.handle_count << " " << call.thread_id << " "
       << (call.thread_name.empty() ? "?" : call.thread_name) << " "
       << call.time_ns << std::endl;
}

void RecordFile::Event(char const* name) {
  out_ << "E " << name << " " << SteadyNowNs() << std::endl;
}

}  // namespace fcw_probe
