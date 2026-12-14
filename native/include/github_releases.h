#pragma once
#include "update_service.h"

namespace sd::updates {
inline constexpr char kGitHubCanonicalLatest[] = "https://api.github.com/repos/serverdeck-app/client/releases/latest";
#ifdef SERVERDECK_LEGACY_MIGRATION_HELPER
// Compiled only into the 0.3.6 setup helper, never the application/bootstrap.
inline constexpr char kGitHubLatest[] = "https://api.github.com/repos/unng-lab/serverdeck/releases/latest";
inline constexpr char kGitHubDownloadPrefix[] = "https://github.com/unng-lab/serverdeck/releases/download/";
inline constexpr auto& kMetadataLatest = kGitHubLatest;
inline constexpr unsigned kRevokedStatus = 404;
inline constexpr char kMetadataTagPrefix[] = "https://api.github.com/repos/unng-lab/serverdeck/releases/tags/";
#else
inline constexpr auto& kGitHubLatest = kGitHubCanonicalLatest;
inline constexpr char kGitHubDownloadPrefix[] = "https://github.com/serverdeck-app/client/releases/download/";
// Keep the signed channel identity independent of the metadata transport.
inline constexpr char kMetadataLatest[] = "https://serverdeck.ru/v1/updates/latest";
inline constexpr char kMetadataTagPrefix[] = "https://serverdeck.ru/v1/updates/tags/";
inline constexpr unsigned kRevokedStatus = 410;
#endif
struct MetadataRequest {
  std::string url, headers;
  size_t limit = 0;
  uint64_t deadline = 0;
};
struct MetadataResponse {
  uint32_t status = 0;
  std::string location, body;
};
struct MetadataTransport {
  virtual ~MetadataTransport() = default;
  // No automatic redirects/retries/auth. The bounded body and any async buffers
  // remain owned until the request is fully closed, including cancellation.
  virtual MetadataResponse Get(const MetadataRequest&, const std::atomic<bool>&) = 0;
};
void ValidateGitHubPolicy(const Policy& policy);
std::unique_ptr<MetadataTransport> MakeWinHttpMetadataTransport(const Version& current);
class GitHubReleaseSource final : public CatalogSource {
 public:
  using Clock = std::function<uint64_t()>;
  GitHubReleaseSource(Policy policy, Version current, std::unique_ptr<MetadataTransport> transport,
                      Clock monotonic = {}, Clock utc = {});
  std::string Fetch(const std::atomic<bool>& cancel) override;
  CatalogWithPendingValidation FetchExcluding(const std::string& retiredVersion, const std::atomic<bool>& cancel) override;
  std::string FetchFor(const Release& consent, const std::atomic<bool>& cancel) override;
  std::string FetchForExcluding(const Release& consent, const std::string& retiredVersion,
      const std::atomic<bool>& cancel) override;
  CatalogWithPendingValidation FetchWithPending(const Release& consent, const std::atomic<bool>& cancel,
      const std::string& retiredVersion = {}) override;
 private:
  std::string FetchImpl(const Release*, const std::atomic<bool>&, CatalogWithPendingValidation* = nullptr,
      const std::string& = {});
  PendingValidation VerifyPending(const Catalog&, const Release&, uint64_t deadline, const std::atomic<bool>& cancel);
  MetadataResponse Get(const std::string& url, bool api, size_t limit, uint64_t deadline,
                       const std::atomic<bool>& cancel);
  void Gate(uint64_t deadline, const std::atomic<bool>& cancel) const;
  Policy policy_;
  Version current_;
  std::unique_ptr<MetadataTransport> transport_;
  Clock monotonic_, utc_;
};
}  // namespace sd::updates
