#ifndef BRIDGE_PIPE_COMMON_H_
#define BRIDGE_PIPE_COMMON_H_

// Shared by Cofre.exe (runner/browser_pipe.cpp) and cofre_bridge.exe.
//
// Messages on the pipe use the same form as the browser's native messaging:
// a 32-bit length followed by that many bytes of UTF-8 JSON.

#include <windows.h>

#include <sddl.h>  // needs windows.h first

#include <cstdint>
#include <string>
#include <vector>

namespace cofre {

constexpr uint32_t kMaxMessage = 256 * 1024;

// The current user's SID as text ("S-1-5-21-..."), or empty on failure.
inline std::wstring UserSid() {
  HANDLE token = nullptr;
  if (!::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token)) return L"";
  DWORD size = 0;
  ::GetTokenInformation(token, TokenUser, nullptr, 0, &size);
  std::vector<BYTE> buffer(size);
  std::wstring result;
  if (size > 0 && ::GetTokenInformation(token, TokenUser, buffer.data(), size, &size)) {
    LPWSTR text = nullptr;
    if (::ConvertSidToStringSidW(reinterpret_cast<TOKEN_USER*>(buffer.data())->User.Sid, &text)) {
      result = text;
      ::LocalFree(text);
    }
  }
  ::CloseHandle(token);
  return result;
}

// One pipe per user and Windows session.
inline std::wstring PipeName(const std::wstring& sid) {
  DWORD session = 0;
  ::ProcessIdToSessionId(::GetCurrentProcessId(), &session);
  return L"\\\\.\\pipe\\CofreBrowser-" + sid + L"-" + std::to_wstring(session);
}

inline std::wstring ImagePath(HANDLE process) {
  std::wstring path(32768, L'\0');
  DWORD size = static_cast<DWORD>(path.size());
  if (!::QueryFullProcessImageNameW(process, 0, path.data(), &size)) return L"";
  path.resize(size);
  return path;
}

// Path of |file| in the folder this program runs from.
inline std::wstring Sibling(const wchar_t* file) {
  std::wstring own = ImagePath(::GetCurrentProcess());
  const size_t slash = own.find_last_of(L'\\');
  return slash == std::wstring::npos ? L"" : own.substr(0, slash + 1) + file;
}

// Whether process |pid| is the program |file| from our own folder.
inline bool IsSibling(DWORD pid, const wchar_t* file) {
  HANDLE process = ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (!process) return false;
  const std::wstring actual = ImagePath(process);
  ::CloseHandle(process);
  const std::wstring expected = Sibling(file);
  return !actual.empty() && !expected.empty() &&
         ::CompareStringOrdinal(actual.c_str(), -1, expected.c_str(), -1, TRUE) == CSTR_EQUAL;
}

}  // namespace cofre

#endif  // BRIDGE_PIPE_COMMON_H_
