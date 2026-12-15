#include <gtest/gtest.h>

#include "hte.cc"

TEST(Hte_Get, NoRecorded) {
  Hte hte;

  ASSERT_EQ(hte.Get("key"), nullptr);
}

TEST(Hte_Set, Record) {
  Hte hte;
  std::string key = "key";
  std::string value = "data";

  hte.Set(key, value.data());

  ASSERT_EQ(hte.Get("key"), value.data());
}

TEST(Hte_size, Some) {
  Hte hte;
  
  for (int i = 0; i < 10; i++)
    hte.Set(std::to_string(i), nullptr);

  ASSERT_EQ(hte.len(), 10);
}
