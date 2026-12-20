#include "hand_over.h"

#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>

#include <fstream>

namespace {

// What the running copy may be told: a link, or --tray. Anything that would
// need escaping in JSON is not one of ours.
std::string MessageFrom(const std::vector<std::string>& arguments) {
  for (const std::string& raw : arguments) {
    // utils.cpp keeps the terminating NUL inside the string.
    const std::string argument(raw.c_str());
    const bool ours = argument == "--tray" ||
                      argument.rfind("com.sneg.hiemal://", 0) == 0;
    if (!ours) continue;
    for (const char c : argument) {
      if (c < 0x21 || c > 0x7e || c == '"' || c == '\\') return "";
    }
    return argument;
  }
  return "";
}

bool Exchange(SOCKET channel, int port, const std::string& line) {
  sockaddr_in address = {};
  address.sin_family = AF_INET;
  address.sin_port = htons(static_cast<u_short>(port));
  address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  DWORD patience = 2000;
  ::setsockopt(channel, SOL_SOCKET, SO_RCVTIMEO,
               reinterpret_cast<const char*>(&patience), sizeof(patience));
  if (::connect(channel, reinterpret_cast<sockaddr*>(&address),
                sizeof(address)) != 0) {
    return false;
  }
  if (::send(channel, line.data(), static_cast<int>(line.size()), 0) !=
      static_cast<int>(line.size())) {
    return false;
  }
  char answer[2] = {};
  return ::recv(channel, answer, sizeof(answer), MSG_WAITALL) == 2 &&
         answer[0] == 'o' && answer[1] == 'k';
}

}  // namespace

bool HandOverToRunningCopy(const std::vector<std::string>& arguments) {
  wchar_t folder[MAX_PATH];
  const DWORD length =
      ::GetEnvironmentVariableW(L"LOCALAPPDATA", folder, MAX_PATH);
  if (length == 0 || length >= MAX_PATH) return false;
#ifdef _DEBUG
  const std::wstring file = std::wstring(folder) + L"\\Hiemal\\instance-debug";
#else
  const std::wstring file = std::wstring(folder) + L"\\Hiemal\\instance";
#endif
  std::ifstream stream(file);
  int port = 0;
  std::string key;
  if (!(stream >> port >> key) || port <= 0 || port > 65535) return false;

  WSADATA data;
  if (::WSAStartup(MAKEWORD(2, 2), &data) != 0) return false;
  bool answered = false;
  const SOCKET channel = ::socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if (channel != INVALID_SOCKET) {
    // Windows only lets the app in use hand the focus on, and right now that
    // is this one.
    ::AllowSetForegroundWindow(ASFW_ANY);
    answered = Exchange(channel, port,
                        "{\"key\":\"" + key + "\",\"link\":\"" +
                            MessageFrom(arguments) + "\"}\n");
    ::closesocket(channel);
  }
  ::WSACleanup();
  return answered;
}