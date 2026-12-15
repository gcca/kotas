#include <algorithm>
#include <optional>
#include <string_view>
#include <vector>

struct StringHash {
  static constexpr std::size_t fixedRandomNumber = 0xA7F3B291C84D6E05ULL;

  std::size_t operator()(const std::string_view str) const noexcept {
    const std::size_t A = 6665339;
    const std::size_t B = 2534641;
    std::size_t h = fixedRandomNumber;
    for (char c : str) h = (h * A) ^ (c * B);
    return h;
  }
};

class Hte {
public:
  Hte() : buckets_(buckets_size_) {}

  [[nodiscard]]
  const void *Get(std::string_view rbuf) const noexcept;

  void Set(std::string_view rbuf, const void *data);

  std::size_t len() const noexcept {
    return std::ranges::fold_left(
        buckets_, std::size_t{0}, [](std::size_t len, const auto &bucket) {
          return len + (bucket ? bucket->first.size() : 0);
        });
  }

private:
  static constexpr std::size_t buckets_size_ = 1e3;

  using Key = std::string;
  using Value = const void *;
  using Bucket = std::pair<std::vector<Key>, std::vector<Value>>;

  std::vector<std::unique_ptr<Bucket>> buckets_;

  [[nodiscard]] std::optional<std::size_t>
  FindDataI(std::size_t bucket_i, std::string_view rbuf) const noexcept {
    auto &bucket = buckets_[bucket_i];
    if (!bucket) return std::nullopt;

    auto &kbufs = bucket->first;

    auto kbufs_it = std::ranges::find(kbufs, rbuf);
    if (kbufs_it == kbufs.end()) return std::nullopt;

    return static_cast<std::size_t>(kbufs_it - kbufs.begin());
  }

  [[nodiscard]] static std::size_t GetBucketI(std::string_view rbuf) noexcept {
    return StringHash{}(rbuf) % buckets_size_;
  }
};

const void *Hte::Get(std::string_view rbuf) const noexcept {
  std::size_t bucket_i = GetBucketI(rbuf);
  if (auto data_i = FindDataI(bucket_i, rbuf))
    return buckets_[bucket_i]->second[*data_i];
  return nullptr;
}

void Hte::Set(std::string_view rbuf, const void *data) {
  std::size_t bucket_i = GetBucketI(rbuf);

  auto &bucket = buckets_[bucket_i];
  if (!bucket) bucket = std::make_unique<Bucket>();

  if (auto data_i = FindDataI(bucket_i, rbuf)) {
    bucket->second[*data_i] = data;
    return;
  }

  try {
    bucket->second.push_back(data);
  } catch (...) {
    throw; // TODO
  }

  bucket->first.emplace_back(rbuf);
}
