// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "scenario_reader/scenario_reader.h"

#include <dirent.h>
#include <unistd.h>

#include <algorithm>
#include <cerrno>
#include <clocale>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iterator>
#include <limits>
#include <locale>
#include <memory>
#include <sstream>
#include <string>
#include <vector>

#include "gtest/gtest.h"

namespace fcw {
namespace scenario_reader {
namespace {

using Code = ScenarioErrorCode;

constexpr char kColumns[] = "time_ms,id,distance_m,rel_speed_mps,quality_pct\n";
constexpr char kFirstRow[] = "0,1,40.0,-10.0,90\n";
constexpr char kMetadataPrefix[] = R"(# fcw_scenario_version: 1
# cycle_period_ms: 50
# row_count: )";
constexpr char kDataDir[] = FCW_SCENARIOS_DIR;
constexpr double kNaN = std::numeric_limits<double>::quiet_NaN();
constexpr double kInf = std::numeric_limits<double>::infinity();

std::string Header(const std::string& row_count) {
  return kMetadataPrefix + row_count + "\n# source: synthetic\n";
}

std::string Document(const std::string& row_count, const std::string& rows) {
  return Header(row_count) + kColumns + rows;
}

std::uint64_t DoubleBits(double value) {
  std::uint64_t bits = 0;
  static_assert(sizeof(bits) == sizeof(value), "FCW uses binary64 double");
  std::memcpy(&bits, &value, sizeof(bits));
  return bits;
}

void ExpectReal(double actual, double expected) {
  if (std::isnan(expected)) {
    EXPECT_TRUE(std::isnan(actual));
  } else {
    EXPECT_EQ(DoubleBits(actual), DoubleBits(expected))
        << "actual=" << actual << ", expected=" << expected;
  }
}

void ExpectReadError(const std::string& path, Code code, std::size_t line) {
  SCOPED_TRACE(path);
  const auto result = ReadScenario(path);
  ASSERT_FALSE(result.HasValue());
  EXPECT_EQ(result.Error().code, code);
  EXPECT_EQ(result.Error().line, line);
}

class ScenarioReaderFileTest : public ::testing::Test {
 protected:
  void SetUp() override {
    char directory[] = "/tmp/fcw-scenario-reader-XXXXXX";
    ASSERT_NE(mkdtemp(directory), nullptr);
    directory_ = directory;
    // Dowolne rozszerzenie ścieżki jest dozwolone (D-027.1).
    path_ = directory_ + "/scenario.dat";
  }

  void TearDown() override {
    if (!directory_.empty()) {
      if (std::remove(path_.c_str()) != 0) {
        EXPECT_EQ(errno, ENOENT);
      }
      EXPECT_EQ(rmdir(directory_.c_str()), 0);
    }
  }

  void Write(const std::string& bytes) const {
    std::ofstream file(path_, std::ios::binary);
    ASSERT_TRUE(file.is_open()) << path_;
    file << bytes;
    file.close();
    ASSERT_TRUE(file.good()) << path_;
  }

  void ExpectRejected(const std::string& bytes, Code code,
                      std::size_t line) const {
    SCOPED_TRACE(::testing::PrintToString(bytes));
    ASSERT_NO_FATAL_FAILURE(Write(bytes));
    ExpectReadError(path_, code, line);
  }

  std::string directory_;
  std::string path_;
};

// REQ-13, REQ-27. D-027.1
TEST_F(ScenarioReaderFileTest, ReadsContractExampleFieldByField) {
  ASSERT_NO_FATAL_FAILURE(
      Write(std::string(kMetadataPrefix) +
            "8\n# source: synthetic, example for model/scenario_format.md\n" +
            kColumns +
            "0,1,40.0,-10.0,90\n"
            "50,1,39.5,-10.0,90\n"
            "50,2,60.0,2.0,80\n"
            "100,,,,\n"
            "150,1,nan,-10.0,90\n"
            "150,2,38.0,-inf,90\n"
            "200,1,25.0,-10.0,90\n"
            "250,1,250.0,-10.0,90\n"));

  const Scenario expected = {
      {0, {{1, 40.0, -10.0, 90}}},
      {50, {{1, 39.5, -10.0, 90}, {2, 60.0, 2.0, 80}}},
      {100, {}},
      {150, {{1, kNaN, -10.0, 90}, {2, 38.0, -kInf, 90}}},
      {200, {{1, 25.0, -10.0, 90}}},
      {250, {{1, 250.0, -10.0, 90}}},
  };

  const auto result = ReadScenario(path_);
  ASSERT_TRUE(result.HasValue());
  const auto& frames = result.Value();
  ASSERT_EQ(frames.size(), expected.size());
  for (std::size_t frame_index = 0; frame_index < expected.size();
       ++frame_index) {
    SCOPED_TRACE(frame_index);
    const auto& frame = frames[frame_index];
    const auto& expected_frame = expected[frame_index];
    EXPECT_EQ(frame.time_ms, expected_frame.time_ms);
    ASSERT_EQ(frame.objects.size(), expected_frame.objects.size());
    for (std::size_t i = 0; i < frame.objects.size(); ++i) {
      SCOPED_TRACE(i);
      const auto& object = frame.objects[i];
      const auto& expected_object = expected_frame.objects[i];
      EXPECT_EQ(object.id, expected_object.id);
      ExpectReal(object.distance_m, expected_object.distance_m);
      ExpectReal(object.rel_speed_mps, expected_object.rel_speed_mps);
      EXPECT_EQ(object.quality_pct, expected_object.quality_pct);
    }
  }
}

// REQ-13, REQ-27
TEST_F(ScenarioReaderFileTest, ReadsOneFrameWithAnEmptyList) {
  ASSERT_NO_FATAL_FAILURE(Write(Document("1", "0,,,,\n")));
  const auto result = ReadScenario(path_);
  ASSERT_TRUE(result.HasValue());
  const auto& frames = result.Value();
  ASSERT_EQ(frames.size(), 1u);
  EXPECT_EQ(frames.front().time_ms, 0u);
  EXPECT_TRUE(frames.front().objects.empty());
}

// REQ-13, REQ-27
TEST_F(ScenarioReaderFileTest, KeepsAllThirtyThreeObjectsInInputOrder) {
  std::string rows;
  for (std::uint32_t i = 0; i < 33; ++i) {
    // Powtórzone id w kolejnych wierszach jednej ramki jest dozwolone.
    rows += "0,7," + std::to_string(300 - i) + ",-1.0,49\n";
  }
  ASSERT_NO_FATAL_FAILURE(Write(Document("33", rows)));
  const auto result = ReadScenario(path_);
  ASSERT_TRUE(result.HasValue());
  const auto& frames = result.Value();
  ASSERT_EQ(frames.size(), 1u);
  EXPECT_EQ(frames.front().time_ms, 0u);
  const auto& objects = frames.front().objects;
  ASSERT_EQ(objects.size(), 33u);
  for (std::size_t i = 0; i < objects.size(); ++i) {
    SCOPED_TRACE(i);
    EXPECT_EQ(objects[i].id, 7u);
    EXPECT_DOUBLE_EQ(objects[i].distance_m, static_cast<double>(300 - i));
    EXPECT_DOUBLE_EQ(objects[i].rel_speed_mps, -1.0);
    EXPECT_EQ(objects[i].quality_pct, 49);
  }
}

// REQ-13, REQ-27. D-027.6
TEST_F(ScenarioReaderFileTest, PreservesFloatingPointAndIntegerBoundaries) {
  ASSERT_NO_FATAL_FAILURE(
      Write(Document("0004",
                     "000,000,-0.0,inf,000\n"
                     "000,4294967295,4.9406564584124654e-324,nan,255\n"
                     "050,0007,nan,-inf,101\n"
                     "050,8,-1.2345678901234567E+00,-0.0,100\n")));
  const auto result = ReadScenario(path_);
  ASSERT_TRUE(result.HasValue());
  const auto& frames = result.Value();
  ASSERT_EQ(frames.size(), 2u);
  EXPECT_EQ(frames[0].time_ms, 0u);
  EXPECT_EQ(frames[1].time_ms, 50u);
  ASSERT_EQ(frames[0].objects.size(), 2u);
  ASSERT_EQ(frames[1].objects.size(), 2u);

  const auto& first = frames[0].objects[0];
  EXPECT_EQ(first.id, 0u);
  ExpectReal(first.distance_m, -0.0);
  ExpectReal(first.rel_speed_mps, kInf);
  EXPECT_EQ(first.quality_pct, 0);

  const auto& second = frames[0].objects[1];
  EXPECT_EQ(second.id, std::numeric_limits<std::uint32_t>::max());
  ExpectReal(second.distance_m, std::numeric_limits<double>::denorm_min());
  ExpectReal(second.rel_speed_mps, kNaN);
  EXPECT_EQ(second.quality_pct, std::numeric_limits<std::uint8_t>::max());

  const auto& third = frames[1].objects[0];
  EXPECT_EQ(third.id, 7u);
  ExpectReal(third.distance_m, kNaN);
  ExpectReal(third.rel_speed_mps, -kInf);
  EXPECT_EQ(third.quality_pct, 101);

  const auto& fourth = frames[1].objects[1];
  EXPECT_EQ(fourth.id, 8u);
  ExpectReal(fourth.distance_m, -1.2345678901234567);
  ExpectReal(fourth.rel_speed_mps, -0.0);
  EXPECT_EQ(fourth.quality_pct, 100);
}

// REQ-13, REQ-27. D-027.2
TEST_F(ScenarioReaderFileTest, AcceptsUtf8AndOptionalMetadata) {
  const auto bytes = Header("1") +
                     "# license: synthetic\n"
                     "# transform: źródło, próba 😀\n" +
                     kColumns + kFirstRow;
  ASSERT_NO_FATAL_FAILURE(Write(bytes));
  const auto result = ReadScenario(path_);
  ASSERT_TRUE(result.HasValue());
  ASSERT_EQ(result.Value().size(), 1u);
  EXPECT_EQ(result.Value().front().objects.size(), 1u);
}

// REQ-13, REQ-17, REQ-27
TEST_F(ScenarioReaderFileTest, ReportsMissingFileAtLineZero) {
  ExpectReadError(path_, Code::kFileOpenFailed, 0);
}

// REQ-13, REQ-17, REQ-27. D-027.3
TEST_F(ScenarioReaderFileTest, ReportsDirectoryAsReadFailureAtLineZero) {
  ExpectReadError(directory_, Code::kFileReadFailed, 0);
}

// REQ-13, REQ-17, REQ-27. D-027.2, D-027.11
TEST_F(ScenarioReaderFileTest, RejectsInvalidUtf8AndBomAtTheOffendingLine) {
  constexpr char kBom[] = "\xEF\xBB\xBF";
  const std::string good_prefix =
      std::string(kMetadataPrefix) + "1\n# source: synthetic ";
  const std::string suffix = std::string("\n") + kColumns + kFirstRow;
  for (const char* invalid :
       {"\xC3(", "\x80", "\xC0\xAF", "\xE0\x80\x80", "\xF0\x80\x80\x80",
        "\xED\xA0\x80", "\xF4\x90\x80\x80", "\xF5\x80\x80\x80", "\xE2\x82",
        kBom}) {
    std::string bytes = good_prefix;
    bytes.append(invalid).append(suffix);
    ExpectRejected(bytes, Code::kInvalidText, 4);
  }
  ExpectRejected(kBom + Document("1", kFirstRow), Code::kInvalidText, 1);
  ExpectRejected(Document("1", std::string("0,1,40") + kBom + ",-10,90\n"),
                 Code::kInvalidText, 6);
}

// REQ-13, REQ-17, REQ-27
TEST_F(ScenarioReaderFileTest, RejectsCarriageReturnAndMissingFinalLineFeed) {
  ExpectRejected(Document("1", "0,1,40.0,-10.0,90\r\n"), Code::kInvalidText, 6);
  ExpectRejected(Document("1", "0,1,40.0,-10.0,90"), Code::kInvalidText, 6);
  ExpectRejected(Header("1") + "# license: exam\rple\n" + kColumns + kFirstRow,
                 Code::kInvalidText, 5);
}

// REQ-13, REQ-17, REQ-27. D-027.4, D-027.10
TEST_F(ScenarioReaderFileTest, RequiresExactMetadataSyntaxAndNonemptyValue) {
  const std::string prefix = std::string(kMetadataPrefix) + "1\n";
  for (const char* source :
       {"#source: synthetic\n", "#  source: synthetic\n",
        "# source:synthetic\n", "# source : synthetic\n", "# source: \n",
        "# source:  synthetic\n", "# source: \tsynthetic\n",
        "# source: \vsynthetic\n", "# source: \fsynthetic\n"}) {
    ExpectRejected(prefix + source + kColumns + kFirstRow, Code::kInvalidHeader,
                   4);
  }
}

// REQ-13, REQ-17, REQ-27. D-027.5
TEST_F(ScenarioReaderFileTest, RequiresExactVersionAndCycleValues) {
  for (const char* version : {"2", "01", "+1", "1 "}) {
    const std::string bytes = std::string("# fcw_scenario_version: ") +
                              version +
                              "\n# cycle_period_ms: 50\n"
                              "# row_count: 1\n# source: synthetic\n" +
                              kColumns + kFirstRow;
    ExpectRejected(bytes, Code::kInvalidHeader, 1);
  }
  for (const char* cycle : {"100", "050", "+50", "50 "}) {
    const std::string bytes =
        std::string("# fcw_scenario_version: 1\n# cycle_period_ms: ") + cycle +
        "\n# row_count: 1\n# source: synthetic\n" + kColumns + kFirstRow;
    ExpectRejected(bytes, Code::kInvalidHeader, 2);
  }
}

// REQ-13, REQ-17, REQ-27
TEST_F(ScenarioReaderFileTest, RejectsUnknownDuplicateAndMisplacedKeys) {
  ExpectRejected(Header("1") + "# unknown: x\n" + kColumns + kFirstRow,
                 Code::kInvalidHeader, 5);
  ExpectRejected(Header("1") + "# source: duplicate\n" + kColumns + kFirstRow,
                 Code::kInvalidHeader, 5);
  ExpectRejected(Header("1") + "# cycle_period_ms: 50\n" + kColumns + kFirstRow,
                 Code::kInvalidHeader, 5);
  ExpectRejected(Header("1") + "# row_count: 1\n" + kColumns + kFirstRow,
                 Code::kInvalidHeader, 5);
  ExpectRejected("# source: synthetic\n" + std::string(kMetadataPrefix) +
                     "1\n" + kColumns + kFirstRow,
                 Code::kInvalidHeader, 1);
}

// REQ-13, REQ-17, REQ-27. D-027.6, D-027.7
TEST_F(ScenarioReaderFileTest, RejectsOutOfRangeAndNonAsciiIntegers) {
  for (const char* count : {"18446744073709551616", "+1", "-0", "1 ", "١"}) {
    ExpectRejected(Document(count, kFirstRow), Code::kInvalidHeader, 3);
  }
  for (const char* row :
       {"18446744073709551616,1,40,-10,90\n", "0,4294967296,40,-10,90\n",
        "0,1,40,-10,256\n", "+0,1,40,-10,90\n", "0,-1,40,-10,90\n",
        "0,١,40,-10,90\n", "0,1,40,-10,+90\n", "0,1,40,-10,90 \n"}) {
    ExpectRejected(Document("1", row), Code::kInvalidNumber, 6);
  }
  // uint64_t max mieści się w typie, ale narusza regułę czasu / liczby wierszy.
  ExpectRejected(Document("1", "18446744073709551615,1,40,-10,90\n"),
                 Code::kInvalidFrameTime, 6);
  ExpectRejected(Document("18446744073709551615", kFirstRow),
                 Code::kRowCountMismatch, 3);
}

// REQ-13, REQ-17, REQ-27. D-027.8
TEST_F(ScenarioReaderFileTest, ReportsMissingMetadataBeforeBadColumns) {
  const std::string prefix = std::string(kMetadataPrefix) + "1\n";
  ExpectRejected(prefix + kColumns + kFirstRow, Code::kInvalidHeader, 4);
  ExpectRejected(prefix + "wrong,headings\n" + kFirstRow, Code::kInvalidHeader,
                 4);
  ExpectRejected(prefix + "\n" + kFirstRow, Code::kInvalidHeader, 4);
  ExpectRejected(prefix, Code::kInvalidColumns, 3);
}

// REQ-13, REQ-17, REQ-27. D-027.8
TEST_F(ScenarioReaderFileTest, RejectsMissingOrIncorrectColumns) {
  ExpectRejected("", Code::kInvalidColumns, 0);
  ExpectRejected(Header("1"), Code::kInvalidColumns, 4);
  ExpectRejected(Header("1") +
                     "time_ms,id,rel_speed_mps,distance_m,quality_pct\n" +
                     kFirstRow,
                 Code::kInvalidColumns, 5);
  ExpectRejected(Header("1") + kFirstRow, Code::kInvalidColumns, 5);
}

// REQ-13, REQ-17, REQ-27. D-027.9
TEST_F(ScenarioReaderFileTest, RejectsInvalidRowsAndEmptyListConflicts) {
  for (const char* row :
       {"\n", "# inserted comment\n", "0,1,40,90\n", "0,1,40,-10,90,extra\n",
        "0,1,40,,90\n", "0,1,40,-10,\n", ",1,40,-10,90\n", ",,,,\n"}) {
    ExpectRejected(Document("1", row), Code::kInvalidRow, 6);
  }
  ExpectRejected(Document("3", std::string(kFirstRow) + "#0,1,40,-10,90\n"
                                                        "50,1,39,-10,90\n"),
                 Code::kInvalidRow, 7);
  for (const char* rows :
       {"0,,,,\n0,,,,\n", "0,,,,\n0,1,40,-10,90\n", "0,1,40,-10,90\n0,,,,\n"}) {
    ExpectRejected(Document("2", rows), Code::kInvalidRow, 7);
  }
}

// REQ-13, REQ-17, REQ-27
TEST_F(ScenarioReaderFileTest, RejectsInvalidRealGrammarAndOverflow) {
  for (const char* real :
       {"NaN", "+inf", "-nan", "+1.0", ".5", "1.", " 40.0", "40.0 ", "\"40.0\"",
        "0x1p3", "1e", "1e+", "1.0x", "1e999", "-1e999"}) {
    ExpectRejected(Document("1", std::string("0,1,") + real + ",-10,90\n"),
                   Code::kInvalidNumber, 6);
    ExpectRejected(Document("1", std::string("0,1,40,") + real + ",90\n"),
                   Code::kInvalidNumber, 6);
  }
}

// REQ-13, REQ-17, REQ-27
TEST_F(ScenarioReaderFileTest, RejectsNonzeroStartAndBrokenFrameSequence) {
  ExpectRejected(Document("1", "50,1,40,-10,90\n"), Code::kInvalidFrameTime, 6);
  ExpectRejected(Document("2", std::string(kFirstRow) + "100,,,,\n"),
                 Code::kInvalidFrameTime, 7);
  ExpectRejected(Document("2", std::string(kFirstRow) + "49,,,,\n"),
                 Code::kInvalidFrameTime, 7);
  ExpectRejected(Document("3", std::string(kFirstRow) + "50,,,,\n0,,,,\n"),
                 Code::kInvalidFrameTime, 8);
}

// REQ-13, REQ-17, REQ-27
TEST_F(ScenarioReaderFileTest, ChecksRowCountAndRequiresAtLeastOneFrame) {
  ExpectRejected(Document("2", kFirstRow), Code::kRowCountMismatch, 3);
  ExpectRejected(Document("0", kFirstRow), Code::kRowCountMismatch, 3);
  ExpectRejected(Document("1", ""), Code::kRowCountMismatch, 3);
  ExpectRejected(Document("0", ""), Code::kNoFrames, 5);
}

// REQ-13, REQ-17, REQ-27
TEST_F(ScenarioReaderFileTest, PrefersEarlierErrorCodeInTheSameLine) {
  ExpectRejected(Document("1", "50,,bad,-10,90\r\n"), Code::kInvalidText, 6);
  ExpectRejected(Document("1", "50,,bad,-10,90\n"), Code::kInvalidRow, 6);
  ExpectRejected(Document("1", "50,1,bad,-10,90\n"), Code::kInvalidNumber, 6);
  // Przy poprawnych polach pozostaje błąd czasu.
  ExpectRejected(Document("1", "50,1,40,-10,90\n"), Code::kInvalidFrameTime, 6);
}

// REQ-13, REQ-17, REQ-27
TEST_F(ScenarioReaderFileTest, ReportsFirstBadLineBeforeLaterErrors) {
  ExpectRejected(
      Document("3", std::string(kFirstRow) + "50,1,broken,-10,90\n100,,,,\r\n"),
      Code::kInvalidNumber, 7);
  // Niezgodność liczby wierszy jest sprawdzana po odczycie danych.
  ExpectRejected(Document("1", std::string(kFirstRow) + "50,1,broken,-10,90\n"),
                 Code::kInvalidNumber, 7);
}

class ScopedNumericLocale {
 public:
  ScopedNumericLocale() : original_(std::setlocale(LC_NUMERIC, nullptr)) {}
  ~ScopedNumericLocale() { std::setlocale(LC_NUMERIC, original_.c_str()); }

  ScopedNumericLocale(const ScopedNumericLocale&) = delete;
  ScopedNumericLocale& operator=(const ScopedNumericLocale&) = delete;

  bool UseDecimalComma() const {
    for (const char* name : {"pl_PL.UTF-8", "de_DE.UTF-8", "fr_FR.UTF-8"}) {
      if (std::setlocale(LC_NUMERIC, name) != nullptr &&
          std::strcmp(std::localeconv()->decimal_point, ",") == 0) {
        return true;
      }
    }
    return false;
  }

 private:
  const std::string original_;
};

// REQ-13, REQ-27
TEST_F(ScenarioReaderFileTest, ReadsDecimalDotWithDecimalCommaLocale) {
  const ScopedNumericLocale locale;
  if (!locale.UseDecimalComma()) {
    GTEST_SKIP() << "Brak ustawień LC_NUMERIC z przecinkiem dziesiętnym "
                    "(sprawdzono pl_PL, de_DE i fr_FR UTF-8).";
  }
  ASSERT_NO_FATAL_FAILURE(Write(Document("1", "0,1,40.25,-10.5,90\n")));
  const auto result = ReadScenario(path_);
  ASSERT_TRUE(result.HasValue());
  ASSERT_EQ(result.Value().size(), 1u);
  const auto& objects = result.Value().front().objects;
  ASSERT_EQ(objects.size(), 1u);
  ExpectReal(objects.front().distance_m, 40.25);
  ExpectReal(objects.front().rel_speed_mps, -10.5);
}

void CollectCsvNames(const std::string& directory,
                     std::vector<std::string>* names) {
  const auto close_dir = [](DIR* handle) { closedir(handle); };
  const std::unique_ptr<DIR, decltype(close_dir)> dir(
      opendir(directory.c_str()), close_dir);
  ASSERT_NE(dir, nullptr) << directory;
  for (;;) {
    errno = 0;
    const auto* entry = readdir(dir.get());
    if (entry == nullptr) {
      EXPECT_EQ(errno, 0) << directory;
      break;
    }
    const std::string name(entry->d_name);
    if (name.size() >= 4 && name.compare(name.size() - 4, 4, ".csv") == 0) {
      names->push_back(name);
    }
  }
  std::sort(names->begin(), names->end());
}

// REQ-13, REQ-27
TEST(ScenarioReaderRepositoryTest, AcceptsAllRepositoryScenarios) {
  std::vector<std::string> names;
  ASSERT_NO_FATAL_FAILURE(CollectCsvNames(kDataDir, &names));
  constexpr char kExpectedSuffix[] = ".expected.csv";
  constexpr std::size_t kExpectedSuffixLength = sizeof(kExpectedSuffix) - 1;
  std::size_t scenarios = 0;
  for (const auto& name : names) {
    if (name.size() >= kExpectedSuffixLength &&
        name.compare(name.size() - kExpectedSuffixLength, kExpectedSuffixLength,
                     kExpectedSuffix) == 0) {
      continue;
    }
    ++scenarios;
    SCOPED_TRACE(name);
    const auto result = ReadScenario(std::string(kDataDir) + "/" + name);
    ASSERT_TRUE(result.HasValue())
        << "code=" << static_cast<int>(result.Error().code)
        << ", line=" << result.Error().line;
    ASSERT_FALSE(result.Value().empty());
    for (std::size_t i = 0; i < result.Value().size(); ++i) {
      EXPECT_EQ(result.Value()[i].time_ms, i * 50) << "frame=" << i;
    }
  }
  EXPECT_GT(scenarios, 0u);
}

// REQ-13, REQ-17, REQ-27
TEST(ScenarioReaderRepositoryTest, RejectsIndexedFilesWithExpectedCodeAndLine) {
  const std::string directory = std::string(kDataDir) + "/invalid";
  const std::string path_prefix = directory + "/";
  std::ifstream index(path_prefix + "index.csv");
  ASSERT_TRUE(index.is_open());
  std::string row;
  ASSERT_TRUE(static_cast<bool>(std::getline(index, row)));
  ASSERT_EQ(row, "file,code,line");

  constexpr struct {
    const char* name;
    Code code;
  } kCodes[] = {
      {"kFileOpenFailed", Code::kFileOpenFailed},
      {"kFileReadFailed", Code::kFileReadFailed},
      {"kInvalidText", Code::kInvalidText},
      {"kInvalidHeader", Code::kInvalidHeader},
      {"kInvalidColumns", Code::kInvalidColumns},
      {"kInvalidRow", Code::kInvalidRow},
      {"kInvalidNumber", Code::kInvalidNumber},
      {"kInvalidFrameTime", Code::kInvalidFrameTime},
      {"kRowCountMismatch", Code::kRowCountMismatch},
      {"kNoFrames", Code::kNoFrames},
  };

  std::vector<std::string> indexed_names;
  while (std::getline(index, row)) {
    SCOPED_TRACE(row);
    std::istringstream fields(row);
    fields.imbue(std::locale::classic());
    std::string file_name;
    std::string code_name;
    std::size_t line = 0;
    ASSERT_TRUE(static_cast<bool>(std::getline(fields, file_name, ',') &&
                                  std::getline(fields, code_name, ',') &&
                                  fields >> line));
    ASSERT_TRUE(fields.eof()) << "Nadmiarowe dane w indeksie";
    const auto code = std::find_if(
        std::begin(kCodes), std::end(kCodes),
        [&code_name](const auto& entry) { return entry.name == code_name; });
    ASSERT_NE(code, std::end(kCodes)) << "Nieznany kod w indeksie";
    indexed_names.push_back(file_name);
    ExpectReadError(path_prefix + file_name, code->code, line);
  }
  ASSERT_TRUE(index.eof());
  ASSERT_FALSE(indexed_names.empty());

  std::vector<std::string> actual_names;
  ASSERT_NO_FATAL_FAILURE(CollectCsvNames(directory, &actual_names));
  const auto index_file =
      std::find(actual_names.begin(), actual_names.end(), "index.csv");
  ASSERT_NE(index_file, actual_names.end());
  actual_names.erase(index_file);
  std::sort(indexed_names.begin(), indexed_names.end());
  EXPECT_EQ(actual_names, indexed_names);
}

}  // namespace
}  // namespace scenario_reader
}  // namespace fcw
