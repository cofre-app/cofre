// cofre_bridge.exe: started by Chrome or Edge for each message from the Cofre
// extension. Passes that message to the running Cofre and the reply back.
// It knows nothing about vaults and keeps nothing.

#include "pipe_common.h"

namespace {

bool ReadAll(HANDLE file, void* data, DWORD size) {
  auto* p = static_cast<BYTE*>(data);
  while (size > 0) {
    DWORD n = 0;
    if (!::ReadFile(file, p, size, &n, nullptr) || n == 0) return false;
    p += n;
    size -= n;
  }
  return true;
}

bool WriteAll(HANDLE file, const void* data, DWORD size) {
  auto* p = static_cast<const BYTE*>(data);
  while (size > 0) {
    DWORD n = 0;
    if (!::WriteFile(file, p, size, &n, nullptr) || n == 0) return false;
    p += n;
    size -= n;
  }
  return true;
}

bool ReadMessage(HANDLE file, std::string* message) {
  uint32_t size = 0;
  if (!ReadAll(file, &size, sizeof(size)) || size == 0 || size > cofre::kMaxMessage) return false;
  message->resize(size);
  return ReadAll(file, message->data(), size);
}

bool WriteMessage(HANDLE file, const std::string& message) {
  const uint32_t size = static_cast<uint32_t>(message.size());
  return WriteAll(file, &size, sizeof(size)) && WriteAll(file, message.data(), size);
}

HANDLE Connect() {
  const std::wstring sid = cofre::UserSid();
  if (sid.empty()) return INVALID_HANDLE_VALUE;
  const std::wstring name = cofre::PipeName(sid);
  for (int i = 0; i < 5; i++) {
    // SECURITY_IDENTIFICATION: the other end may not act as this user.
    HANDLE pipe = ::CreateFileW(name.c_str(), GENERIC_READ | GENERIC_WRITE, 0, nullptr, OPEN_EXISTING,
                                SECURITY_SQOS_PRESENT | SECURITY_IDENTIFICATION, nullptr);
    if (pipe != INVALID_HANDLE_VALUE) return pipe;
    if (::GetLastError() != ERROR_PIPE_BUSY) return INVALID_HANDLE_VALUE;
    ::WaitNamedPipeW(name.c_str(), 1000);
  }
  return INVALID_HANDLE_VALUE;
}

bool StartCofre() {
  std::wstring exe = cofre::Sibling(L"Cofre.exe");
  if (exe.empty()) return false;
  std::wstring command = L"\"" + exe + L"\"";
  STARTUPINFOW startup = {sizeof(startup)};
  PROCESS_INFORMATION info = {};
  // Out of the browser's job if there is one, so Cofre outlives the browser.
  for (DWORD flags : {static_cast<DWORD>(CREATE_BREAKAWAY_FROM_JOB), 0ul}) {
    if (::CreateProcessW(exe.c_str(), command.data(), nullptr, nullptr, FALSE, flags, nullptr, nullptr, &startup,
                         &info)) {
      ::AllowSetForegroundWindow(info.dwProcessId);
      ::CloseHandle(info.hThread);
      ::CloseHandle(info.hProcess);
      return true;
    }
  }
  return false;
}

std::string Ask(const std::string& request) {
  HANDLE pipe = Connect();
  if (pipe == INVALID_HANDLE_VALUE) {
    // The extension's exact message for its "Open Cofre" button.
    if (request == "{\"type\":\"open\"}") {
      return StartCofre() ? "{\"status\":\"ok\"}" : "{\"status\":\"error\"}";
    }
    return "{\"status\":\"notRunning\"}";
  }
  std::string reply = "{\"status\":\"error\"}";
  DWORD server = 0;
  // Only talk to the Cofre installed next to this program.
  if (::GetNamedPipeServerProcessId(pipe, &server) && cofre::IsSibling(server, L"Cofre.exe")) {
    ::AllowSetForegroundWindow(server);
    std::string answer;
    if (WriteMessage(pipe, request) && ReadMessage(pipe, &answer)) reply = answer;
    if (!answer.empty()) ::SecureZeroMemory(answer.data(), answer.size());
  }
  ::CloseHandle(pipe);
  return reply;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE, _In_opt_ HINSTANCE, _In_ wchar_t*, _In_ int) {
  std::string request;
  if (!ReadMessage(::GetStdHandle(STD_INPUT_HANDLE), &request)) return 1;
  std::string reply = Ask(request);
  const bool sent = WriteMessage(::GetStdHandle(STD_OUTPUT_HANDLE), reply);
  ::SecureZeroMemory(reply.data(), reply.size());
  return sent ? 0 : 1;
}
