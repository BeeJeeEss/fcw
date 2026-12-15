// Copyright 2026 Borys Strzeboński, Konrad Sawina
//
// F1-01: odbiorca pomiaru opoznienia SOME/IP. Opis w latency_consumer.h.

#include "probe_consumer/src/latency_consumer.h"

#include <chrono>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <mutex>
#include <thread>
#include <utility>
#include <vector>

#include "probe_common/latency_common.h"

namespace {

using ProbeProxy = fcw::f0::proxy::F0ProbeServiceProxy;
using WarningType = fcw::f0::F0WarningType;

constexpr std::size_t kMaxSampleCount = 20U;
// Wariant kPoll: ten sam okres co w F0-06.
constexpr std::chrono::milliseconds kPollPeriod{20};
// Wariant kHandler: petla glowna tylko sprawdza, czy to koniec.
constexpr std::chrono::milliseconds kIdlePeriod{100};
constexpr std::uint64_t kQuietNs = 3000000000ULL;
constexpr std::chrono::seconds kTotalTimeout{90};

struct ReceivedSample {
  bool is_field;
  std::uint32_t seq;        // 0 dla eventu: skrypt laczy po source_ns
  std::uint64_t source_ns;  // steady_clock nadawcy
  std::uint64_t wake_ns;    // wejscie do handlera albo poczatek odpytania
  std::uint64_t recv_ns;    // probka zdeserializowana, w naszym kodzie
};

// Handler dziala w watku CAPI, petla glowna w watku main, stad mutex.
class Recorder {
 public:
  Recorder() {
    samples_.reserve((3U * fcw_latency::kSampleCount) +
                     (2U * fcw_latency::kRepeatCount));
  }

  void Add(ReceivedSample const& sample) {
    std::lock_guard<std::mutex> lock(mutex_);
    samples_.push_back(sample);
    // Probka level 0 to wartosc poczatkowa fieldu, przed pomiarem.
    if (!sample.is_field || sample.seq != 0U) {
      last_recv_ns_ = sample.recv_ns;
    }
    on_main_thread_ = std::this_thread::get_id() == main_thread_;
  }

  bool Finished() const {
    std::lock_guard<std::mutex> lock(mutex_);
    return last_recv_ns_ != 0U &&
           fcw_latency::SteadyNowNs() > last_recv_ns_ + kQuietNs;
  }

  bool OnMainThread() const {
    std::lock_guard<std::mutex> lock(mutex_);
    return on_main_thread_;
  }

  std::vector<ReceivedSample> Samples() const {
    std::lock_guard<std::mutex> lock(mutex_);
    return samples_;
  }

 private:
  mutable std::mutex mutex_;
  std::vector<ReceivedSample> samples_;
  std::uint64_t last_recv_ns_ = 0U;
  std::thread::id main_thread_ = std::this_thread::get_id();
  bool on_main_thread_ = false;
};

// Pusta kolejka to kMaxSamplesReached (nsomeip_event.h:308-314), a utrate
// probek i tak wykryje skrypt, wiec wynik GetNewSamples pomijamy.
void TakeField(ProbeProxy& proxy, Recorder& recorder) {
  std::uint64_t wake_ns = fcw_latency::SteadyNowNs();
  static_cast<void>(proxy.warning.GetNewSamples(
      [&recorder, wake_ns](ara::com::SamplePtr<WarningType const> sample) {
        recorder.Add({true, sample->level, sample->source_timestamp_ns, wake_ns,
                      fcw_latency::SteadyNowNs()});
      },
      kMaxSampleCount));
}

void TakeEvent(ProbeProxy& proxy, Recorder& recorder) {
  std::uint64_t wake_ns = fcw_latency::SteadyNowNs();
  static_cast<void>(proxy.value_f64.GetNewSamples(
      [&recorder, wake_ns](ara::com::SamplePtr<double const> sample) {
        recorder.Add({false, 0U, fcw_latency::BitsFromDouble(*sample), wake_ns,
                      fcw_latency::SteadyNowNs()});
      },
      kMaxSampleCount));
}

bool WriteCsv(std::vector<ReceivedSample> const& samples) {
  std::ofstream out(fcw_latency::kConsumerCsv, std::ios::trunc);
  fcw_latency::WriteClockHeader(out);
  out << "kind,seq,source_ns,wake_ns,recv_ns\n";
  for (ReceivedSample const& sample : samples) {
    out << (sample.is_field ? "field" : "event") << ',' << sample.seq << ','
        << sample.source_ns << ',' << sample.wake_ns << ',' << sample.recv_ns
        << "\n";
  }
  out.close();
  return !out.fail();
}

// Log dla REQ-21: kolejne probki fieldu identyczne z poprzednia.
void LogRepeats(ara::log::Logger& logger,
                std::vector<ReceivedSample> const& samples) {
  std::uint32_t repeats = 0U;
  ReceivedSample previous{};
  for (ReceivedSample const& sample : samples) {
    if (!sample.is_field) {
      continue;
    }
    if (sample.seq != 0U && sample.seq == previous.seq &&
        sample.source_ns == previous.source_ns) {
      ++repeats;
      logger.LogInfo() << "F1 latency consumer unchanged value received n="
                       << repeats << "seq=" << sample.seq
                       << "source_ns=" << sample.source_ns
                       << "recv_ns=" << sample.recv_ns;
    }
    previous = sample;
  }
  logger.LogInfo() << "F1 latency consumer unchanged values total=" << repeats;
}

}  // namespace

int RunLatencyConsumer(ara::log::Logger& logger,
                       ProbeProxy::HandleType const& handle,
                       LatencyVariant variant,
                       std::atomic_bool const& keep_running) {
  auto proxy_result = ProbeProxy::Create(handle);
  if (!proxy_result) {
    logger.LogError() << "F1 latency consumer: proxy create failed:"
                      << proxy_result.Error();
    return EXIT_FAILURE;
  }
  // Recorder przed proxy: handlery trzymaja referencje do obu.
  Recorder recorder;
  ProbeProxy proxy = std::move(proxy_result).Value();

  bool use_handler = variant == LatencyVariant::kHandler;
  if (use_handler) {
    // SetReceiveHandler: proxy/field.h:488, proxy/event.h:254.
    auto field_handler = proxy.warning.SetReceiveHandler(
        [&proxy, &recorder]() { TakeField(proxy, recorder); });
    auto event_handler = proxy.value_f64.SetReceiveHandler(
        [&proxy, &recorder]() { TakeEvent(proxy, recorder); });
    if (!field_handler || !event_handler) {
      logger.LogError() << "F1 latency consumer: SetReceiveHandler failed";
      return EXIT_FAILURE;
    }
  }
  // Field przed eventem (SKILL.md sekcja i).
  auto field_sub = proxy.warning.Subscribe(kMaxSampleCount);
  auto event_sub = proxy.value_f64.Subscribe(kMaxSampleCount);
  if (!field_sub || !event_sub) {
    logger.LogError() << "F1 latency consumer: Subscribe failed";
    return EXIT_FAILURE;
  }
  logger.LogInfo() << "F1 latency consumer: subscribed, variant="
                   << (use_handler ? "handler" : "poll");

  auto deadline = std::chrono::steady_clock::now() + kTotalTimeout;
  while (keep_running && !recorder.Finished() &&
         std::chrono::steady_clock::now() < deadline) {
    if (!use_handler) {
      TakeField(proxy, recorder);
      TakeEvent(proxy, recorder);
    }
    std::this_thread::sleep_for(use_handler ? kIdlePeriod : kPollPeriod);
  }

  std::vector<ReceivedSample> samples = recorder.Samples();
  LogRepeats(logger, samples);
  if (WriteCsv(samples)) {
    logger.LogInfo() << "F1 latency consumer done, samples="
                     << static_cast<std::uint32_t>(samples.size())
                     << "received_on_main_thread="
                     << (recorder.OnMainThread() ? "yes" : "no");
  } else {
    logger.LogError() << "F1 latency consumer: cannot write"
                      << fcw_latency::kConsumerCsv;
  }

  while (keep_running) {
    std::this_thread::sleep_for(kIdlePeriod);
  }
  if (use_handler) {
    static_cast<void>(proxy.warning.UnsetReceiveHandler());
    static_cast<void>(proxy.value_f64.UnsetReceiveHandler());
  }
  proxy.value_f64.Unsubscribe();
  proxy.warning.Unsubscribe();
  logger.LogInfo() << "F1 latency consumer: stopped after SIGTERM";
  return EXIT_SUCCESS;
}
