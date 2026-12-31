#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

#include "../include/files_port.h"

namespace {
using namespace sd::files;

struct Arguments {
  FlValue* map;
  size_t Size() const { return fl_value_get_length(map); }
  FlValue* Field(const char* key, FlValueType type) const {
    auto* value = fl_value_lookup_string(map, key);
    Require(value && fl_value_get_type(value) == type);
    return value;
  }
  std::string Text(const char* key) const {
    return fl_value_get_string(Field(key, FL_VALUE_TYPE_STRING));
  }
  int64_t Int(const char* key) const {
    return fl_value_get_int(Field(key, FL_VALUE_TYPE_INT));
  }
  std::pair<const uint8_t*, size_t> Bytes() const {
    auto* data = Field("bytes", FL_VALUE_TYPE_UINT8_LIST);
    return {fl_value_get_uint8_list(data), fl_value_get_length(data)};
  }
};

FlValue* Result(const Response& reply) {
  switch (reply.method) {
    case Method::pick:
    case Method::verify: {
      if (reply.method == Method::pick && reply.token.empty()) return fl_value_new_null();
      auto* result = fl_value_new_map();
      if (reply.method == Method::pick) {
        fl_value_set_string_take(result, "token", fl_value_new_string(reply.token.c_str()));
        fl_value_set_string_take(result, "name", fl_value_new_string(reply.name.c_str()));
      }
      fl_value_set_string_take(result, "size", reply.size < 0 ?
          fl_value_new_null() : fl_value_new_int(reply.size));
      return result;
    }
    case Method::read:
      return reply.bytes.empty() ? fl_value_new_null() :
          fl_value_new_uint8_list(reply.bytes.data(), reply.bytes.size());
    case Method::write: return fl_value_new_int(reply.size);
    case Method::finish: return fl_value_new_bool(TRUE);
    default: return fl_value_new_null();
  }
}

class FilesChannel : public std::enable_shared_from_this<FilesChannel> {
 public:
  explicit FilesChannel(GtkWindow* window) : window_(window) {
    g_object_add_weak_pointer(G_OBJECT(window_), reinterpret_cast<gpointer*>(&window_));
  }
  ~FilesChannel() {
    port_.Stop();
    ClosePicker();
    if (pending_) Respond("STALE");
    if (window_) g_object_remove_weak_pointer(G_OBJECT(window_), reinterpret_cast<gpointer*>(&window_));
  }

  void Handle(FlMethodCall* call) {
    try {
      auto* map = fl_method_call_get_args(call);
      Require(map && fl_value_get_type(map) == FL_VALUE_TYPE_MAP);
      auto request = Decode(fl_method_call_get_name(call), Arguments{map});
      if (request.method == Method::cancel) {
        if (port_.Cancel(request) && picker_) {
          ClosePicker();
          Respond("STALE");
        }
        g_autoptr(FlValue) success = fl_value_new_bool(TRUE);
        fl_method_call_respond_success(call, success, nullptr);
        return;
      }
      Require(window_ != nullptr, "SHUTTING_DOWN");
      if (request.method == Method::pick) {
        port_.Begin(request);
        pending_ = FL_METHOD_CALL(g_object_ref(call));
        Pick(request.upload);
      } else {
        port_.Submit(std::move(request));
        pending_ = FL_METHOD_CALL(g_object_ref(call));
      }
    } catch (Failure failure) {
      fl_method_call_respond_error(call, failure.code, nullptr, nullptr, nullptr);
    } catch (...) {
      fl_method_call_respond_error(call, "LOCAL_IO", nullptr, nullptr, nullptr);
    }
  }

 private:
  void Respond(const char* error, FlValue* result = nullptr) {
    g_autoptr(FlMethodCall) call = std::exchange(pending_, nullptr);
    if (error) fl_method_call_respond_error(call, error, nullptr, nullptr, nullptr);
    else fl_method_call_respond_success(call, result, nullptr);
  }
  void Pick(bool upload) {
    picker_ = gtk_file_chooser_native_new(upload ? "Выберите файл" : "Сохранить файл", window_,
        upload ? GTK_FILE_CHOOSER_ACTION_OPEN : GTK_FILE_CHOOSER_ACTION_SAVE, nullptr, nullptr);
    if (!picker_) {
      port_.Dismiss();
      Respond("LOCAL_IO");
      return;
    }
    auto* chooser = GTK_FILE_CHOOSER(picker_);
    gtk_file_chooser_set_local_only(chooser, TRUE);
    gtk_file_chooser_set_select_multiple(chooser, FALSE);
    if (!upload) gtk_file_chooser_set_current_name(chooser, "download.bin");
    gtk_native_dialog_set_modal(GTK_NATIVE_DIALOG(picker_), TRUE);
    g_signal_connect(picker_, "response", G_CALLBACK(Selected), this);
    gtk_native_dialog_show(GTK_NATIVE_DIALOG(picker_));
  }
  void ClosePicker() {
    if (!picker_) return;
    auto* picker = std::exchange(picker_, nullptr);
    g_signal_handlers_disconnect_by_data(picker, this);
    gtk_native_dialog_destroy(GTK_NATIVE_DIALOG(picker));
    g_object_unref(picker);
  }
  static void Selected(GtkNativeDialog* picker, gint response, gpointer data) {
    auto self = static_cast<FilesChannel*>(data)->shared_from_this();
    if (GTK_NATIVE_DIALOG(self->picker_) != picker) return;
    g_autofree gchar* path = response == GTK_RESPONSE_ACCEPT ?
        gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(picker)) : nullptr;
    self->ClosePicker();
    if (response != GTK_RESPONSE_ACCEPT || !path || !*path) {
      self->port_.Dismiss();
      self->Respond(response == GTK_RESPONSE_CANCEL || response == GTK_RESPONSE_DELETE_EVENT ?
                    nullptr : "LOCAL_IO");
      return;
    }
    try {
      self->port_.Selected([selected = Path(path)](const auto&) { return selected; },
          [owner = self->weak_from_this()] {
        // g_main_context_invoke may call synchronously. An idle source always
        // delivers on the GTK loop and holds no live engine reference.
        using Weak = std::weak_ptr<FilesChannel>;
        g_idle_add_full(G_PRIORITY_DEFAULT, [](gpointer value) -> gboolean {
          if (auto channel = static_cast<Weak*>(value)->lock()) channel->Drain();
          return G_SOURCE_REMOVE;
        }, new Weak(owner), [](gpointer value) { delete static_cast<Weak*>(value); });
      });
    } catch (...) {
      self->port_.Dismiss();
      self->Respond("LOCAL_IO");
    }
  }
  void Drain() {
    auto reply = port_.Take();
    if (!reply || !pending_) return;
    g_autoptr(FlValue) value = reply->error ? nullptr : Result(*reply);
    Respond(reply->error, value);
  }

  Port port_;
  GtkWindow* window_;
  GtkFileChooserNative* picker_ = nullptr;
  FlMethodCall* pending_ = nullptr;
};
}  // namespace

void install_files_channel(GtkWindow* window, FlBinaryMessenger* messenger) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_autoptr(FlMethodChannel) channel =
      fl_method_channel_new(messenger, "serverdeck/files.v1", FL_METHOD_CODEC(codec));
  using Owner = std::shared_ptr<FilesChannel>;
  fl_method_channel_set_method_call_handler(channel,
      [](FlMethodChannel*, FlMethodCall* call, gpointer data) {
        auto owner = *static_cast<Owner*>(data);
        owner->Handle(call);
      }, new Owner(std::make_shared<FilesChannel>(window)),
      [](gpointer data) { delete static_cast<Owner*>(data); });
}
