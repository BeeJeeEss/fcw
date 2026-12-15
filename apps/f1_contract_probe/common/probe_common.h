// Copyright 2026 Borys Strzeboński, Konrad Sawina
//
// F1-07: wspolne funkcje pary probnej kontraktu FCW. To nie jest kod FCW.
// Kazdy proces zapisuje rekordy do pliku w kRecordDir (klasa RecordFile),
// a porownuje je scripts/lib/f1_contract_eval.py.

#ifndef APPS_F1_CONTRACT_PROBE_COMMON_PROBE_COMMON_H_
#define APPS_F1_CONTRACT_PROBE_COMMON_PROBE_COMMON_H_

#include <atomic>
#include <chrono>
#include <cstddef>
#include <cstdint>
#include <fstream>
#include <string>

#include "fcw/service/impl_type_driverwarningtype.h"
#include "fcw/service/impl_type_objectlisttype.h"

namespace fcw_probe {

// Katalog tworzy scripts/f1_contract_run.sh przed startem procesow.
constexpr char kRecordDir[] = "/tmp/fcw_f1_contract/";
constexpr std::chrono::milliseconds kPollPeriod{20};

// Argumenty procesu z manifestu (PROCESS-ARGUMENTS).
struct Options {
  bool late = false;
  std::chrono::milliseconds start_delay{0};
};

// Zwraca false przy nieznanym argumencie albo zlej liczbie.
bool ParseOptions(int argc, char* argv[], Options* options);

// false po SIGTERM.
extern std::atomic_bool g_continue_execution;
bool RegisterSigTermHandler();

// Zwraca false, gdy w czasie czekania przyszedl SIGTERM.
bool SleepUnlessStopped(std::chrono::milliseconds total);

std::uint64_t DoubleBits(double value);
double DoubleFromBits(std::uint64_t bits);
std::string ToHex64(std::uint64_t bits);
std::uint64_t SteadyNowNs();

// Jedno wywolanie handlera StartFindService.
struct FindCall {
  std::size_t handle_count = 0U;
  std::int64_t thread_id = 0;
  std::string thread_name;
  std::uint64_t time_ns = 0U;
};

// Wypelnia FindCall danymi biezacego watku i biezacym czasem.
FindCall MakeFindCall(std::size_t handle_count);

// Plik rekordow, jeden rekord w linii, pola oddzielone spacja:
//   A nazwa wartosc       argv[i], cwd, uid, pid (jak w logu emd) albo
//                         tid watku main
//   L ts liczba t_ns      lista (wyslana albo odebrana)
//   O ts nr id d v q      obiekt listy; d i v to 64 bity double
//   W zrodlo poziom ts t_ns   DriverWarning; zrodlo: update, notify, get
//   F liczba tid watek t_ns   wywolanie handlera StartFindService: liczba
//                             uchwytow, watek i czas wejscia do handlera
//   E nazwa t_ns          zdarzenie: offer i offered (przed i po
//                         OfferService ObjectList), find_start, find_started,
//                         find_stop, find_stopped, subscribe, subscribed,
//                         done, stopped
// ts to timestamp_ns albo source_timestamp_ns z kontraktu, t_ns to
// steady_clock w chwili zapisu.
class RecordFile {
 public:
  explicit RecordFile(std::string const& name);

  bool IsOpen() const;
  void Process(int argc, char* argv[]);
  void List(fcw::service::ObjectListType const& list);
  void Warning(char const* source,
               fcw::service::DriverWarningType const& warning);
  void Find(FindCall const& call);
  void Event(char const* name);

 private:
  std::ofstream out_;
};

}  // namespace fcw_probe

#endif  // APPS_F1_CONTRACT_PROBE_COMMON_PROBE_COMMON_H_
