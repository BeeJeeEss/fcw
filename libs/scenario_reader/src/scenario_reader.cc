// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "scenario_reader/scenario_reader.h"

#include <locale.h>

#include <array>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <limits>
#include <string>
#include <utility>

#include "fcw_core/constants.h"

namespace fcw {
namespace scenario_reader {
namespace {

using Code = ScenarioErrorCode;
using Result = core::Expected<Scenario, ScenarioError>;
constexpr char kColumns[] = "time_ms,id,distance_m,rel_speed_mps,quality_pct";

// Sprawdzamy także metadane, które mogą zawierać tekst spoza ASCII.
// Pierwszy bajt ogranicza zakres następnego, wykluczając zapisy nadmiarowe,
// surogaty UTF-16 i wartości powyżej U+10FFFF.
bool IsUtf8(const std::string& text) {
  int remaining = 0;
  unsigned char low = 0x80;
  unsigned char high = 0xbf;
  for (unsigned char byte : text) {
    if (remaining > 0) {
      if (byte < low || byte > high) return false;
      --remaining;
      low = 0x80;
      high = 0xbf;
    } else if (byte < 0x80) {
      continue;
    } else if (byte < 0xc2 || byte > 0xf4) {
      return false;
    } else if (byte < 0xe0) {
      remaining = 1;
    } else if (byte < 0xf0) {
      remaining = 2;
      if (byte == 0xe0) low = 0xa0;
      if (byte == 0xed) high = 0x9f;
    } else {
      remaining = 3;
      if (byte == 0xf0) low = 0x90;
      if (byte == 0xf4) high = 0x8f;
    }
  }
  return remaining == 0;
}

bool IsDigit(char c) { return c >= '0' && c <= '9'; }

template <typename UInt>
bool ParseUnsigned(const std::string& field, UInt* value) {
  if (field.empty()) return false;
  constexpr std::uint64_t kMax = std::numeric_limits<UInt>::max();
  std::uint64_t number = 0;
  for (char c : field) {
    if (!IsDigit(c)) return false;
    const auto digit = static_cast<std::uint64_t>(c - '0');
    if (number > (kMax - digit) / 10) return false;
    number = number * 10 + digit;
  }
  *value = static_cast<UInt>(number);
  return true;
}

bool ConsumeDigits(const std::string& text, std::size_t* pos) {
  const auto start = *pos;
  while (*pos < text.size() && IsDigit(text[*pos])) ++*pos;
  return *pos != start;
}

// Format v1, sekcja 4. Każda obecna część musi zawierać cyfry.
bool IsDecimal(const std::string& text) {
  if (text.empty()) return false;
  std::size_t pos = text.front() == '-' ? 1 : 0;
  if (!ConsumeDigits(text, &pos)) return false;
  if (text[pos] == '.') {
    ++pos;
    if (!ConsumeDigits(text, &pos)) return false;
  }
  if (text[pos] == 'e' || text[pos] == 'E') {
    ++pos;
    if (text[pos] == '-' || text[pos] == '+') ++pos;
    if (!ConsumeDigits(text, &pos)) return false;
  }
  return pos == text.size();
}

bool ParseReal(const std::string& field, locale_t numeric, double* value) {
  if (field == "nan") {
    *value = std::numeric_limits<double>::quiet_NaN();
  } else if (field == "inf" || field == "-inf") {
    constexpr double kInfinity = std::numeric_limits<double>::infinity();
    *value = field == "inf" ? kInfinity : -kInfinity;
  } else {
    if (!IsDecimal(field)) return false;
    // Lokalna kropka dziesiętna. ERANGE występuje też dla poprawnych
    // subnormalnych, dlatego odrzucamy wyłącznie przepełnienie.
    *value = strtod_l(field.c_str(), nullptr, numeric);
    return std::isfinite(*value);
  }
  return true;
}

struct Header {
  bool has_cycle = false;
  bool has_source = false;
  bool has_license = false;
  bool has_transform = false;
  std::uint64_t row_count = 0;
  std::size_t count_line = 0;
};

bool MarkOnce(bool* seen) { return !std::exchange(*seen, true); }

bool ParseHeader(const std::string& text, std::size_t line, Header* header) {
  if (line == 1) return text == "# fcw_scenario_version: 1";
  const auto separator = text.find(": ");
  if (text.compare(0, 2, "# ") != 0 || separator == std::string::npos ||
      text.find_first_not_of(" \t\v\f", separator + 2) != separator + 2) {
    return false;
  }
  const auto key = text.substr(2, separator - 2);
  if (key == "cycle_period_ms") {
    return MarkOnce(&header->has_cycle) &&
           text.substr(separator + 2) == std::to_string(core::kCyclePeriodMs);
  }
  if (key == "row_count" && header->count_line == 0) {
    header->count_line = line;
    return ParseUnsigned(text.substr(separator + 2), &header->row_count);
  }
  if (key == "source") return MarkOnce(&header->has_source);
  if (key == "license") return MarkOnce(&header->has_license);
  if (key == "transform") return MarkOnce(&header->has_transform);
  return false;
}

using Fields = std::array<std::string, 5>;

bool SplitRow(const std::string& text, Fields* fields) {
  if (text.empty() || text.front() == '#') return false;
  std::size_t start = 0;
  for (std::size_t i = 0; i < fields->size() - 1; ++i) {
    const auto comma = text.find(',', start);
    if (comma == std::string::npos) return false;
    (*fields)[i] = text.substr(start, comma - start);
    start = comma + 1;
  }
  if (text.find(',', start) != std::string::npos) return false;
  fields->back() = text.substr(start);
  const bool empty = (*fields)[1].empty();
  return !fields->front().empty() && (*fields)[2].empty() == empty &&
         (*fields)[3].empty() == empty && (*fields)[4].empty() == empty;
}

struct Row {
  std::uint64_t time_ms = 0;
  bool empty = false;
  core::RadarObject object;
};

// Różnicę liczymy dopiero po porównaniu, aby uniknąć przepełnienia.
bool IsFrameTime(const Scenario& frames, std::uint64_t time_ms) {
  if (frames.empty()) return time_ms == 0;
  const auto last_ms = frames.back().time_ms;
  return time_ms == last_ms ||
         (time_ms > last_ms && time_ms - last_ms == core::kCyclePeriodMs);
}

using RowResult = core::Expected<Row, Code>;

RowResult ParseRow(const std::string& text, locale_t numeric,
                   const Scenario& frames) {
  Fields fields;
  if (!SplitRow(text, &fields)) return RowResult::FromError(Code::kInvalidRow);
  Row row;
  if (!ParseUnsigned(fields[0], &row.time_ms)) {
    return RowResult::FromError(Code::kInvalidNumber);
  }
  row.empty = fields[1].empty();
  const bool same = !frames.empty() && frames.back().time_ms == row.time_ms;
  if (same && (row.empty || frames.back().objects.empty())) {
    return RowResult::FromError(Code::kInvalidRow);
  }
  if (!row.empty &&
      (!ParseUnsigned(fields[1], &row.object.id) ||
       !ParseReal(fields[2], numeric, &row.object.distance_m) ||
       !ParseReal(fields[3], numeric, &row.object.rel_speed_mps) ||
       !ParseUnsigned(fields[4], &row.object.quality_pct))) {
    return RowResult::FromError(Code::kInvalidNumber);
  }
  if (!IsFrameTime(frames, row.time_ms)) {
    return RowResult::FromError(Code::kInvalidFrameTime);
  }
  return RowResult::FromValue(row);
}

Result ParseFile(std::ifstream& input, locale_t numeric) {
  Header header;
  Scenario frames;
  std::size_t line = 0;
  std::size_t columns_line = 0;
  std::string text;
  while (std::getline(input, text)) {
    ++line;
    // getline ustawia eofbit przy wierszu urwanym przed LF.
    if (input.eof() || text.find('\r') != std::string::npos ||
        text.find("\xef\xbb\xbf") != std::string::npos || !IsUtf8(text)) {
      return Result::FromError({Code::kInvalidText, line});
    }
    if (columns_line == 0) {
      if (!text.empty() && text.front() == '#') {
        if (!ParseHeader(text, line, &header)) {
          return Result::FromError({Code::kInvalidHeader, line});
        }
        continue;
      }
      if (!header.has_cycle || !header.has_source || header.count_line == 0) {
        return Result::FromError({Code::kInvalidHeader, line});
      }
      if (text != kColumns) {
        return Result::FromError({Code::kInvalidColumns, line});
      }
      columns_line = line;
      continue;
    }
    const auto parsed = ParseRow(text, numeric, frames);
    if (!parsed.HasValue()) return Result::FromError({parsed.Error(), line});
    const Row& row = parsed.Value();
    if (frames.empty() || frames.back().time_ms != row.time_ms) {
      frames.push_back({row.time_ms, {}});
    }
    if (!row.empty) frames.back().objects.push_back(row.object);
  }
  if (input.bad() || !input.eof()) {
    return Result::FromError({Code::kFileReadFailed, 0});
  }
  if (columns_line == 0) {
    return Result::FromError({Code::kInvalidColumns, line});
  }
  // row_count służy wyłącznie do porównania, nigdy do alokacji.
  if (line - columns_line != header.row_count) {
    return Result::FromError({Code::kRowCountMismatch, header.count_line});
  }
  if (frames.empty()) return Result::FromError({Code::kNoFrames, columns_line});
  return Result::FromValue(std::move(frames));
}

}  // namespace

Result ReadScenario(const std::string& path) noexcept {
  if (path.find('\0') != std::string::npos) {
    return Result::FromError({Code::kFileOpenFailed, 0});
  }
  std::ifstream input(path, std::ios::binary);
  if (!input.is_open()) return Result::FromError({Code::kFileOpenFailed, 0});
  // strtod_l korzysta z osobnych ustawień, bez zmiany LC_NUMERIC procesu.
  locale_t numeric = newlocale(LC_NUMERIC_MASK, "C", nullptr);
  if (!numeric) return Result::FromError({Code::kFileReadFailed, 0});
  auto result = ParseFile(input, numeric);
  freelocale(numeric);
  return result;
}

}  // namespace scenario_reader
}  // namespace fcw
