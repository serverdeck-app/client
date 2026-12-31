/* Unix desktop. Secrets stay in the OS vault, never in argv or files. */
#include "kem_api.h"
#include "pq_random.h"
#include "catalog_import_unix.h"
#include <errno.h>
#include <sys/statvfs.h>
SD_CRYPTO_API int64_t sd_free_bytes(const char *path) {
  struct statvfs stats;
  if (statvfs(path, &stats)) return -1;
  return (int64_t)stats.f_frsize * stats.f_bavail;
}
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
SD_CRYPTO_API int sd_workspace_key(uint8_t *key, int create) {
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
SD_CRYPTO_API int sd_workspace_key(uint8_t *key, int create) {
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
      "ServerDeck", encoded, NULL, &error, "account", "workspace-v1", NULL);
  sd_crypto_wipe(encoded, strlen(encoded));
  g_free(encoded);
  g_clear_error(&error);
  return ok ? 0 : -1;
}
#endif

/* Export only the per-client proof, separate from the workspace key.
   op 0 = read, 1 = replace, 2 = delete. Version (8 bytes BE) + 32 random bytes. */
SD_CRYPTO_API int sd_grant(const char *id, uint8_t *value, int op) {
  if (!id || strlen(id) != 36 || !value) return -1;
#ifdef __APPLE__
  const char service[] = "ru.serverdeck.mcp";
  UInt32 size = 0;
  void *data = NULL;
  SecKeychainItemRef item = NULL;
  OSStatus status = SecKeychainFindGenericPassword(NULL, sizeof(service)-1,
      service, 36, id, &size, &data, &item);
  if (status == errSecItemNotFound) {
    if (op == 2) return 0;
    if (op != 1) return -1;
    return SecKeychainAddGenericPassword(NULL, sizeof(service)-1, service,
        36, id, 40, value, NULL) == errSecSuccess ? 0 : -1;
  }
  if (status != errSecSuccess) return -1;
  if (op == 0 && size == 40) memcpy(value, data, 40);
  SecKeychainItemFreeContent(NULL, data);
  if (op == 1) status = SecKeychainItemModifyAttributesAndData(item, NULL, 40, value);
  if (op == 2) status = SecKeychainItemDelete(item);
  CFRelease(item);
  return status == errSecSuccess && (op || size == 40) ? 0 : -1;
#else
  static const SecretSchema schema = {"ru.serverdeck.mcp", SECRET_SCHEMA_NONE,
    {{"client", SECRET_SCHEMA_ATTRIBUTE_STRING}, {NULL, 0}}};
  GError *error = NULL;
  gboolean ok = FALSE;
  if (op == 1) {
    gchar *encoded = g_base64_encode(value, 40);
    ok = secret_password_store_sync(&schema, SECRET_COLLECTION_DEFAULT,
      "ServerDeck MCP", encoded, NULL, &error, "client", id, NULL);
    sd_crypto_wipe(encoded, strlen(encoded));
    g_free(encoded);
  } else if (op == 2) {
    secret_password_clear_sync(&schema, NULL, &error, "client", id, NULL);
    ok = !error;
  } else {
    gchar *encoded = secret_password_lookup_sync(&schema, NULL, &error, "client", id, NULL);
    if (encoded) {
      gsize length = 0;
      guchar *raw = g_base64_decode(encoded, &length);
      secret_password_free(encoded);
      if (length == 40) { memcpy(value, raw, 40); ok = TRUE; }
      sd_crypto_wipe(raw, length);
      g_free(raw);
    }
  }
  g_clear_error(&error);
  return ok ? 0 : -1;
#endif
}
