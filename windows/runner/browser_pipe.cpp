#include "browser_pipe.h"

#include "../bridge/pipe_common.h"

namespace {
constexpr DWORD kIoTimeout = 5000;
constexpr DWORD kAnswerTimeout = 10000;
}  // namespace

BrowserPipe::BrowserPipe(HWND window)
    : window_(window),
      stop_(::CreateEventW(nullptr, TRUE, FALSE, nullptr)),
      io_(::CreateEventW(nullptr, TRUE, FALSE, nullptr)),
      thread_([this] { Run(); }) {}

BrowserPipe::~BrowserPipe() {
  ::SetEvent(stop_);
  thread_.join();
  ::CloseHandle(io_);
  ::CloseHandle(stop_);
}

void BrowserPipe::Run() {
  const std::wstring sid = cofre::UserSid();
  if (sid.empty()) return;
  // Full access for this user, nothing for anyone else.
  const std::wstring sddl = L"D:P(A;;GA;;;" + sid + L")";
  SECURITY_ATTRIBUTES security = {sizeof(security), nullptr, FALSE};
  if (!::ConvertStringSecurityDescriptorToSecurityDescriptorW(sddl.c_str(), SDDL_REVISION_1,
                                                              &security.lpSecurityDescriptor, nullptr)) {
    return;
  }
  // FIRST_PIPE_INSTANCE: fail rather than share a name another program took.
  HANDLE pipe = ::CreateNamedPipeW(
      cofre::PipeName(sid).c_str(), PIPE_ACCESS_DUPLEX | FILE_FLAG_OVERLAPPED | FILE_FLAG_FIRST_PIPE_INSTANCE,
      PIPE_TYPE_BYTE | PIPE_READMODE_BYTE | PIPE_WAIT | PIPE_REJECT_REMOTE_CLIENTS, 1, 64 * 1024, 64 * 1024, 0,
      &security);
  ::LocalFree(security.lpSecurityDescriptor);
  if (pipe == INVALID_HANDLE_VALUE) return;

  while (::WaitForSingleObject(stop_, 0) == WAIT_TIMEOUT) {
    OVERLAPPED overlapped = {};
    overlapped.hEvent = io_;
    ::ResetEvent(io_);
    bool connected = false;
    if (!::ConnectNamedPipe(pipe, &overlapped)) {
      const DWORD error = ::GetLastError();
      DWORD unused = 0;
      connected = error == ERROR_PIPE_CONNECTED ||
                  (error == ERROR_IO_PENDING && Finish(pipe, &overlapped, INFINITE, &unused));
      if (!connected && error != ERROR_IO_PENDING && error != ERROR_NO_DATA) {
        ::WaitForSingleObject(stop_, 1000);  // unexpected: don't spin
      }
    }
    if (connected) Serve(pipe);
    ::DisconnectNamedPipe(pipe);
  }
  ::CloseHandle(pipe);
}

void BrowserPipe::Serve(HANDLE pipe) {
  ULONG client = 0;
  if (!::GetNamedPipeClientProcessId(pipe, &client) || !cofre::IsSibling(client, L"cofre_bridge.exe")) return;

  uint32_t size = 0;
  if (!Transfer(pipe, &size, sizeof(size), false) || size == 0 || size > cofre::kMaxMessage) return;
  auto request = std::make_shared<Request>();
  request->message.resize(size);
  if (!Transfer(pipe, request->message.data(), size, false)) return;

  auto* posted = new std::shared_ptr<Request>(request);
  if (!::PostMessageW(window_, kMessage, 0, reinterpret_cast<LPARAM>(posted))) {
    delete posted;
    return;
  }
  HANDLE events[] = {request->done(), stop_};
  if (::WaitForMultipleObjects(2, events, FALSE, kAnswerTimeout) != WAIT_OBJECT_0) return;

  std::string reply = request->TakeReply();
  size = static_cast<uint32_t>(reply.size());
  if (Transfer(pipe, &size, sizeof(size), true) && Transfer(pipe, reply.data(), size, true)) {
    // Disconnecting drops unread bytes, so wait until the bridge, having read
    // the reply, closes its end (the read then fails).
    char end;
    Transfer(pipe, &end, 1, false);
  }
  ::SecureZeroMemory(reply.data(), reply.size());
}

bool BrowserPipe::Transfer(HANDLE pipe, void* data, DWORD size, bool write) {
  auto* p = static_cast<BYTE*>(data);
  while (size > 0) {
    OVERLAPPED overlapped = {};
    overlapped.hEvent = io_;
    ::ResetEvent(io_);
    const BOOL ok = write ? ::WriteFile(pipe, p, size, nullptr, &overlapped)
                          : ::ReadFile(pipe, p, size, nullptr, &overlapped);
    if (!ok && ::GetLastError() != ERROR_IO_PENDING) return false;
    DWORD n = 0;
    if (!Finish(pipe, &overlapped, kIoTimeout, &n) || n == 0) return false;
    p += n;
    size -= n;
  }
  return true;
}

bool BrowserPipe::Finish(HANDLE pipe, OVERLAPPED* overlapped, DWORD timeout, DWORD* transferred) {
  HANDLE events[] = {overlapped->hEvent, stop_};
  if (::WaitForMultipleObjects(2, events, FALSE, timeout) != WAIT_OBJECT_0) {
    ::CancelIoEx(pipe, overlapped);
    ::GetOverlappedResult(pipe, overlapped, transferred, TRUE);  // until it is really over
    return false;
  }
  return ::GetOverlappedResult(pipe, overlapped, transferred, FALSE) != 0;
}
