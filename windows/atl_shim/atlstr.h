// shortcut: minimal CW2A/CA2W conversion shim for plugins that include
// <atlstr.h> but only use string conversion. Remove when ATL is installed
// (VS component VC.ATL) or those plugins are upgraded off ATL.
#pragma once

#include <string>
#include <windows.h>

class CW2A {
 public:
  CW2A(const wchar_t* wide, UINT code_page = CP_ACP) : value_(Convert(wide, code_page)) {
    m_psz = value_.data();
  }
  operator const char*() const { return value_.c_str(); }
  char* m_psz = nullptr;

 private:
  static std::string Convert(const wchar_t* wide, UINT code_page) {
    if (wide == nullptr || wide[0] == L'\0') return std::string();
    const int size = WideCharToMultiByte(static_cast<UINT>(code_page), 0, wide, -1, nullptr, 0,
                                         nullptr, nullptr);
    if (size <= 0) return std::string();
    std::string result(static_cast<size_t>(size - 1), '\0');
    WideCharToMultiByte(static_cast<UINT>(code_page), 0, wide, -1, result.data(), size, nullptr,
                        nullptr);
    return result;
  }
  std::string value_;
};

class CA2W {
 public:
  CA2W(const char* narrow, UINT code_page = CP_ACP) : value_(Convert(narrow, code_page)) {
    m_psz = value_.data();
  }
  operator const wchar_t*() const { return value_.c_str(); }
  wchar_t* m_psz = nullptr;

 private:
  static std::wstring Convert(const char* narrow, UINT code_page) {
    if (narrow == nullptr || narrow[0] == '\0') return std::wstring();
    const int size = MultiByteToWideChar(static_cast<UINT>(code_page), 0, narrow, -1, nullptr, 0);
    if (size <= 0) return std::wstring();
    std::wstring result(static_cast<size_t>(size - 1), L'\0');
    MultiByteToWideChar(static_cast<UINT>(code_page), 0, narrow, -1, result.data(), size);
    return result;
  }
  std::wstring value_;
};
