/* Unix preview only. Secrets stay in the OS vault, never in argv or files. */
#include "kem_api.h"
#include "pq_random.h"
#include <errno.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#include <string.h>

SD_CRYPTO_API int sd_private_root(const char *path) {
  if (mkdir(path, 0700) && errno != EEXIST) return -1;
  struct stat st;
  return lstat(path, &st) == 0 && S_ISDIR(st.st_mode) &&
         st.st_uid == geteuid() && !(st.st_mode & 0077) ? 0 : -1;
}

SD_CRYPTO_API int sd_sync_path(const char *path) {
  int fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
  if (fd < 0) return -1;
  int result = fsync(fd);
  close(fd);
  return result;
}

#ifdef __APPLE__
#include <Security/Security.h>
SD_CRYPTO_API int sd_preview_key(uint8_t *key, int create) {
  const char service[] = "ru.serverdeck.preview";
  const char account[] = "workspace-v1";
  UInt32 size = 0;
  void *value = NULL;
  OSStatus status = SecKeychainFindGenericPassword(NULL, sizeof(service)-1,
      service, sizeof(account)-1, account, &size, &value, NULL);
  if (status == errSecSuccess) {
    if (size == 32) memcpy(key, value, 32);
    SecKeychainItemFreeContent(NULL, value);
    return size == 32 ? 0 : -1;
  }
  if (status != errSecItemNotFound || !create || sd_random_bytes(key, 32))
    return -1;
  return SecKeychainAddGenericPassword(NULL, sizeof(service)-1, service,
      sizeof(account)-1, account, 32, key, NULL) == errSecSuccess ? 0 : -1;
}
#else
#include <libsecret/secret.h>
SD_CRYPTO_API int sd_preview_key(uint8_t *key, int create) {
  static const SecretSchema schema = {
    "ru.serverdeck.preview", SECRET_SCHEMA_NONE,
    {{"account", SECRET_SCHEMA_ATTRIBUTE_STRING}, {NULL, 0}}
  };
  GError *error = NULL;
  gchar *password = secret_password_lookup_sync(&schema, NULL, &error,
      "account", "workspace-v1", NULL);
  if (error) {
    g_error_free(error);
    return -1;
  }
  if (password) {
    gsize length = 0;
    guchar *raw = g_base64_decode(password, &length);
    secret_password_free(password);
    if (length == 32) memcpy(key, raw, 32);
    sd_crypto_wipe(raw, length);
    g_free(raw);
    return length == 32 ? 0 : -1;
  }
  if (!create || sd_random_bytes(key, 32)) return -1;
  gchar *encoded = g_base64_encode(key, 32);
  gboolean ok = secret_password_store_sync(&schema, SECRET_COLLECTION_DEFAULT,
      "ServerDeck Preview", encoded, NULL, &error, "account", "workspace-v1", NULL);
  sd_crypto_wipe(encoded, strlen(encoded));
  g_free(encoded);
  g_clear_error(&error);
  return ok ? 0 : -1;
}
#endif
