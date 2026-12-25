#ifndef RUNNER_BROWSER_PIPE_H_
#define RUNNER_BROWSER_PIPE_H_

#include <windows.h>

#include <atomic>
#include <memory>
#include <mutex>
#include <string>
#include <thread>

// Receives messages from the browser extension, through cofre_bridge.exe, on
// a named pipe that only the current user can open. A background thread serves
// one message at a time; each is answered on the window's thread.
class BrowserPipe {
 public:
  // Posted to the window for each message; lparam is a std::shared_ptr<Request>*
  // the receiver must delete.
  static constexpr UINT kMessage = WM_APP + 0x43;

  class Request {
   public:
    Request() : done_(::CreateEventW(nullptr, TRUE, FALSE, nullptr)) {}
    ~Request() { ::CloseHandle(done_); }
    Request(const Request&) = delete;
    Request& operator=(const Request&) = delete;

    void Answer(const std::string& reply) {
      {
        std::lock_guard<std::mutex> lock(mutex_);
        reply_ = reply;
      }
      ::SetEvent(done_);
    }
    std::string TakeReply() {
      std::lock_guard<std::mutex> lock(mutex_);
      return std::move(reply_);
    }
    HANDLE done() const { return done_; }

    std::string message;

   private:
    HANDLE done_;
    std::mutex mutex_;
    std::string reply_;
  };

  explicit BrowserPipe(HWND window);
  ~BrowserPipe();

 private:
  void Run();
  void Serve(HANDLE pipe);
  // Reads or writes exactly |size| bytes, giving up after a few seconds.
  bool Transfer(HANDLE pipe, void* data, DWORD size, bool write);
  // Waits for |overlapped| to finish; false on timeout or when stopping.
  bool Finish(HANDLE pipe, OVERLAPPED* overlapped, DWORD timeout, DWORD* transferred);

  HWND window_;
  HANDLE stop_;
  HANDLE io_;
  std::thread thread_;
};

#endif  // RUNNER_BROWSER_PIPE_H_
