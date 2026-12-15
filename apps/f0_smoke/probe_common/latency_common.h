// Copyright 2026 Borys Strzeboński, Konrad Sawina
//
// F1-01: wspolne stale i funkcje pomiaru opoznienia SOME/IP (tryb latency w
// probe_provider i probe_consumer). Uruchamia scripts/f1_latency_run.sh,
// pliki CSV ocenia scripts/lib/f1_latency_eval.py.

#ifndef APPS_F0_SMOKE_PROBE_COMMON_LATENCY_COMMON_H_
#define APPS_F0_SMOKE_PROBE_COMMON_LATENCY_COMMON_H_

#include <time.h>
#include <unistd.h>

#include <chrono>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <ostream>
#include <string>

namespace fcw_latency {

// Liczba probek fieldu i eventu w jednym przebiegu oraz okres wysylki (20 Hz).
constexpr std::uint32_t kSampleCount = 1000U;
constexpr std::chrono::milliseconds kSendPeriod{50};
// Event idzie w polowie okresu fieldu, zeby pomiary sobie nie przeszkadzaly.
constexpr std::chrono::milliseconds kEventOffset{25};
// Ile razy na koncu powtarzamy Update() z ta sama wartoscia (REQ-21).
constexpr std::uint32_t kRepeatCount = 10U;

// Katalog tworzy scripts/f1_latency_run.sh przed startem procesow.
constexpr char kProviderCsv[] = "/tmp/fcw_f1_latency/provider.csv";
constexpr char kConsumerCsv[] = "/tmp/fcw_f1_latency/consumer.csv";

inline std::uint64_t SteadyNowNs() {
  return static_cast<std::uint64_t>(
      std::chrono::duration_cast<std::chrono::nanoseconds>(
          std::chrono::steady_clock::now().time_since_epoch())
          .count());
}

inline std::uint64_t MonotonicNowNs() {
  struct timespec now{};
  static_cast<void>(clock_gettime(CLOCK_MONOTONIC, &now));
  return (static_cast<std::uint64_t>(now.tv_sec) * 1000000000ULL) +
         static_cast<std::uint64_t>(now.tv_nsec);
}

// Event `value_f64` to sam double: znacznik czasu jedzie w jego 64 bitach.
// F0-06 potwierdzil, ze bity double przechodza bez zmian.
inline double DoubleFromBits(std::uint64_t bits) {
  double value = 0.0;
  static_assert(sizeof(bits) == sizeof(value), "double must be 64-bit");
  std::memcpy(&value, &bits, sizeof(value));
  return value;
}

inline std::uint64_t BitsFromDouble(double value) {
  std::uint64_t bits = 0U;
  std::memcpy(&bits, &value, sizeof(bits));
  return bits;
}

// Naglowek CSV z dowodem zegara: steady_clock lezy miedzy dwoma odczytami
// CLOCK_MONOTONIC, a ten zegar jest wspolny w jednej przestrzeni czasu jadra
// (/proc/self/ns/time). Skrypt porownuje przestrzen czasu obu procesow.
inline void WriteClockHeader(std::ostream& out) {
  char link[64] = {};
  ssize_t length = readlink("/proc/self/ns/time", link, sizeof(link) - 1U);
  std::uint64_t before = MonotonicNowNs();
  std::uint64_t steady = SteadyNowNs();
  std::uint64_t after = MonotonicNowNs();
  bool same_clock = before <= steady && steady <= after;
  out << "# pid=" << getpid()
      << " time_ns=" << (length > 0 ? std::string(link) : std::string("?"))
      << " steady_is_monotonic=" << (same_clock ? "yes" : "no") << "\n";
}

}  // namespace fcw_latency

#endif  // APPS_F0_SMOKE_PROBE_COMMON_LATENCY_COMMON_H_
