#include "flutter_window.h"

#include <flutter/method_result_functions.h>
#include <flutter/standard_method_codec.h>
#include <wtsapi32.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  system_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "pass/system",
          &flutter::StandardMethodCodec::GetInstance());
  system_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        if (call.method_name() == "bringToFront") {
          BringToFront();
          result->Success();
        } else {
          result->NotImplemented();
        }
      });
  browser_pipe_ = std::make_unique<BrowserPipe>(GetHandle());
  // Ask Windows for lock / unlock / user switch messages (WM_WTSSESSION_CHANGE).
  WTSRegisterSessionNotification(GetHandle(), NOTIFY_FOR_THIS_SESSION);
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  WTSUnRegisterSessionNotification(GetHandle());
  browser_pipe_ = nullptr;
  // Messages that were still waiting for this window.
  MSG left;
  while (::PeekMessageW(&left, GetHandle(), BrowserPipe::kMessage, BrowserPipe::kMessage, PM_REMOVE)) {
    delete reinterpret_cast<std::shared_ptr<BrowserPipe::Request>*>(left.lParam);
  }
  system_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case BrowserPipe::kMessage: {
      std::unique_ptr<std::shared_ptr<BrowserPipe::Request>> request(
          reinterpret_cast<std::shared_ptr<BrowserPipe::Request>*>(lparam));
      if (request) {
        OnBrowserRequest(*request);
      }
      return 0;
    }
    case WM_WTSSESSION_CHANGE:
      if (wparam == WTS_SESSION_LOCK || wparam == WTS_CONSOLE_DISCONNECT ||
          wparam == WTS_REMOTE_DISCONNECT) {
        NotifySystemEvent("sessionLocked");
      }
      break;
    case WM_POWERBROADCAST:
      if (wparam == PBT_APMSUSPEND) {
        NotifySystemEvent("suspending");
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

void FlutterWindow::NotifySystemEvent(const char* method) {
  if (system_channel_) {
    system_channel_->InvokeMethod(method, nullptr);
  }
}

void FlutterWindow::OnBrowserRequest(
    std::shared_ptr<BrowserPipe::Request> request) {
  const std::string failed = "{\"status\":\"error\"}";
  if (!system_channel_) {
    request->Answer(failed);
    return;
  }
  system_channel_->InvokeMethod(
      "browserRequest",
      std::make_unique<flutter::EncodableValue>(request->message),
      std::make_unique<flutter::MethodResultFunctions<flutter::EncodableValue>>(
          [request, failed](const flutter::EncodableValue* value) {
            const auto* text = value ? std::get_if<std::string>(value) : nullptr;
            request->Answer(text ? *text : failed);
          },
          [request, failed](const std::string&, const std::string&,
                            const flutter::EncodableValue*) {
            request->Answer(failed);
          },
          [request, failed]() { request->Answer(failed); }));
}

void FlutterWindow::BringToFront() {
  if (::IsIconic(GetHandle())) {
    ::ShowWindow(GetHandle(), SW_RESTORE);
  }
  ::SetForegroundWindow(GetHandle());
}
