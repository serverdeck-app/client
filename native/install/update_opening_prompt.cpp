#include "update_opening_prompt.h"

#ifdef SERVERDECK_LEGACY_MIGRATION_HELPER
// The migration setup rejects automatic handoffs before acquiring authority.
namespace sd::install {
bool PromptGuiOpeningFailure(const std::wstring&, bool, const std::function<bool()>&, const wchar_t*) { return false; }
}
#else
#include <windows.h>
#include <commctrl.h>

#pragma comment(linker, "/manifestdependency:\"type='win32' name='Microsoft.Windows.Common-Controls' version='6.0.0.0' processorArchitecture='*' publicKeyToken='6595b64144ccf1df' language='*'\"")

namespace sd::install {
namespace {
HRESULT CALLBACK PollSession(HWND window, UINT notification, WPARAM, LPARAM, LONG_PTR context) {
  const auto& allowed = *reinterpret_cast<const std::function<bool()>*>(context);
  if ((notification == TDN_TIMER || notification == TDN_CREATED) && !allowed())
    PostMessageW(window, TDM_CLICK_BUTTON, IDCANCEL, 0);
  return S_OK;
}
}
bool PromptGuiOpeningFailure(const std::wstring& message, bool retry, const std::function<bool()>& sameSession,
    const wchar_t* retryLabel) {
  return RunOpeningPrompt(sameSession, [&](const std::function<bool()>& allowed) {
    const TASKDIALOG_BUTTON retryButton{IDRETRY, retryLabel};
    TASKDIALOGCONFIG dialog{};
    dialog.cbSize = sizeof(dialog);
    dialog.dwFlags = TDF_CALLBACK_TIMER | TDF_ALLOW_DIALOG_CANCELLATION;
    dialog.dwCommonButtons = TDCBF_CANCEL_BUTTON;
    dialog.pszWindowTitle = L"ServerDeck — открытие";
    dialog.pszMainIcon = TD_ERROR_ICON;
    dialog.pszContent = message.c_str();
    dialog.cButtons = retry ? 1 : 0;
    dialog.pButtons = retry ? &retryButton : nullptr;
    dialog.pfCallback = PollSession;
    dialog.lpCallbackData = reinterpret_cast<LONG_PTR>(&allowed);
    int choice = IDCANCEL;
    return SUCCEEDED(TaskDialogIndirect(&dialog, &choice, nullptr, nullptr)) && retry && choice == IDRETRY;
  });
}
}
#endif
