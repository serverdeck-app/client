#import "files_bridge.h"

#include "../include/files_port.h"

namespace {
namespace files = sd::files;

std::string Text(NSString* value) {
  // The longest string in a request is a canonical UUID.
  files::Require([value isKindOfClass:NSString.class] && value.length <= 36);
  const char* text = value.UTF8String;
  files::Require(text != nullptr);
  return {text, [value lengthOfBytesUsingEncoding:NSUTF8StringEncoding]};
}

struct Arguments {
  NSDictionary* map;
  size_t Size() const { return map.count; }
  std::string Text(const char* key) const { return ::Text(map[@(key)]); }
  int64_t Int(const char* key) const {
    NSNumber* number = map[@(key)];
    files::Require([number isKindOfClass:NSNumber.class] &&
                   CFGetTypeID((__bridge CFTypeRef)number) != CFBooleanGetTypeID() &&
                   !CFNumberIsFloatType((__bridge CFNumberRef)number));
    return number.longLongValue;
  }
  std::pair<const uint8_t*, size_t> Bytes() const {
    NSData* data = map[@"bytes"];
    files::Require([data isKindOfClass:NSData.class]);
    return {static_cast<const uint8_t*>(data.bytes), data.length};
  }
};

id Result(const files::Response& response) {
  switch (response.method) {
    case files::Method::pick:
      if (response.token.empty()) return nil;
      return @{@"token": @(response.token.c_str()), @"name": @(response.name.c_str()),
               @"size": response.size < 0 ? (id)NSNull.null : @(response.size)};
    case files::Method::verify: return @{@"size": @(response.size)};
    case files::Method::read:
      return response.bytes.empty() ? nil :
          [NSData dataWithBytes:response.bytes.data() length:response.bytes.size()];
    case files::Method::write: return @(response.size);
    case files::Method::finish: return @YES;
    default: return nil;
  }
}
}  // namespace

@implementation SDFilesPort {
  sd::files::Port _port;
  SDFilesReply _pending;
  bool _choosing;
}

- (void)complete:(id)value error:(NSString*)error {
  SDFilesReply reply = _pending;
  _pending = nil;
  if (reply) reply(value, error);
}

- (SDFilesPanel)handle:(NSString*)method
             arguments:(NSDictionary<NSString*, id>*)arguments
                 reply:(SDFilesReply)reply {
  try {
    auto request = files::Decode(Text(method), Arguments{arguments});
    if (request.method == files::Method::cancel) {
      const bool dismiss = _port.Cancel(request) && _choosing;
      if (dismiss) {
        _choosing = false;
        [self complete:nil error:@"STALE"];
      }
      reply(@YES, nil);
      return dismiss ? SDFilesPanelCancel : SDFilesPanelIdle;
    }
    if (request.method == files::Method::pick) {
      _port.Begin(request);
      _pending = [reply copy];
      _choosing = true;
      return request.upload ? SDFilesPanelOpen : SDFilesPanelSave;
    }
    _port.Submit(std::move(request));
    _pending = [reply copy];
  } catch (files::Failure failure) {
    reply(nil, @(failure.code));
  } catch (...) {
    reply(nil, @"LOCAL_IO");
  }
  return SDFilesPanelIdle;
}

- (void)drain {
  auto response = _port.Take();
  if (!response) return;
  if (response->error) [self complete:nil error:@(response->error)];
  else [self complete:Result(*response) error:nil];
}

- (void)selected:(NSURL*)url {
  if (!_choosing) return;
  _choosing = false;
  if (!url) {
    _port.Dismiss();
    [self complete:nil error:nil];
    return;
  }
  try {
    files::Require(url.isFileURL && (!url.host.length || [url.host isEqualToString:@"localhost"]),
                   "UNSUPPORTED_TYPE");
    const char* path = url.fileSystemRepresentation;
    files::Require(path && *path, "INVALID_PATH");
    // The worker never owns the engine, window or pending Flutter result.
    __weak SDFilesPort* owner = self;
    dispatch_block_t deliver = ^{ [owner drain]; };
    _port.Selected([selected = files::Path(path)](const auto&) { return selected; },
                   [deliver] { dispatch_async(dispatch_get_main_queue(), deliver); });
  } catch (files::Failure failure) {
    _port.Dismiss();
    [self complete:nil error:@(failure.code)];
  } catch (...) {
    _port.Dismiss();
    [self complete:nil error:@"LOCAL_IO"];
  }
}
@end
