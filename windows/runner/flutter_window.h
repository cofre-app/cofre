#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

#include "browser_pipe.h"
#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Tells the app when Windows locks, switches user or goes to sleep, so
  // the vault can be locked too.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      system_channel_;

  void NotifySystemEvent(const char* method);

  // Messages from the browser extension, answered by lib/app/browser_link.dart.
  std::unique_ptr<BrowserPipe> browser_pipe_;

  void OnBrowserRequest(std::shared_ptr<BrowserPipe::Request> request);
  void BringToFront();
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
