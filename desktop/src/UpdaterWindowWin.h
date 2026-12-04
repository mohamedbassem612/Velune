#pragma once

// Native Win32 progress window for velune-updater-helper.exe.
//
// The helper used to be a Qt Widgets application. That made it depend on Qt6Widgets.dll,
// Qt6Gui.dll and the Qt platform plugin, all loaded from the very installation directory the
// helper is replacing, and a missing or mismatched DLL made the update fail before it started
// ("Qt6Widgets.dll was not found", "no Qt platform plugin could be initialized").
// This window needs only user32/gdi32/comctl32, which ship with Windows, so the helper only
// depends on Qt6Core.dll. It deliberately uses no Qt types.

#ifndef _WIN32
#error "UpdaterWindowWin.h is Windows only"
#endif

#include <windows.h>
#include <commctrl.h>

#include <string>

namespace velune_updater {

class ProgressDialog {
public:
    ProgressDialog() {
        INITCOMMONCONTROLSEX controls{};
        controls.dwSize = sizeof(controls);
        controls.dwICC = ICC_PROGRESS_CLASS;
        InitCommonControlsEx(&controls);

        NONCLIENTMETRICSW metrics{};
        metrics.cbSize = sizeof(metrics);
        if (SystemParametersInfoW(SPI_GETNONCLIENTMETRICS, sizeof(metrics), &metrics, 0))
            m_font = CreateFontIndirectW(&metrics.lfMessageFont);

        const HINSTANCE instance = GetModuleHandleW(nullptr);

        WNDCLASSEXW windowClass{};
        windowClass.cbSize = sizeof(windowClass);
        windowClass.lpfnWndProc = &ProgressDialog::windowProc;
        windowClass.hInstance = instance;
        windowClass.hCursor = LoadCursorW(nullptr, MAKEINTRESOURCEW(32512)) /* IDC_ARROW, wide-safe */;
        windowClass.hbrBackground = reinterpret_cast<HBRUSH>(static_cast<INT_PTR>(COLOR_BTNFACE + 1));
        windowClass.lpszClassName = kClassName;
        RegisterClassExW(&windowClass); // Fails harmlessly if the class is already registered.

        m_window = CreateWindowExW(WS_EX_TOPMOST, kClassName, L"Velune Update", kStyle,
                                   0, 0, 100, 100, nullptr, nullptr, instance, this);
        if (!m_window)
            return;

        m_status = CreateWindowExW(0, L"STATIC", L"", WS_CHILD | WS_VISIBLE | SS_LEFT,
                                   0, 0, 0, 0, m_window, nullptr, instance, nullptr);
        m_progress = CreateWindowExW(0, PROGRESS_CLASSW, nullptr, WS_CHILD | WS_VISIBLE,
                                     0, 0, 0, 0, m_window, nullptr, instance, nullptr);
        m_count = CreateWindowExW(0, L"STATIC", L"", WS_CHILD | WS_VISIBLE | SS_LEFT,
                                  0, 0, 0, 0, m_window, nullptr, instance, nullptr);
        m_close = CreateWindowExW(0, L"BUTTON", L"Close", WS_CHILD | WS_TABSTOP | BS_DEFPUSHBUTTON,
                                  0, 0, 0, 0, m_window,
                                  reinterpret_cast<HMENU>(static_cast<INT_PTR>(IDOK)), instance, nullptr);

        if (m_font) {
            for (HWND control : {m_status, m_progress, m_count, m_close})
                if (control)
                    SendMessageW(control, WM_SETFONT, reinterpret_cast<WPARAM>(m_font), TRUE);
        }

        setTotal(1);
        setStatus(L"Preparing update\u2026");
        center();
        ShowWindow(m_window, SW_SHOW);
        SetForegroundWindow(m_window);
        pump();
    }

    ~ProgressDialog() {
        close();
        if (m_font)
            DeleteObject(m_font);
    }

    ProgressDialog(const ProgressDialog &) = delete;
    ProgressDialog &operator=(const ProgressDialog &) = delete;

    void setStatus(const std::wstring &text) {
        m_statusText = text;
        if (m_status)
            SetWindowTextW(m_status, m_statusText.c_str());
        layout();
        pump();
    }

    void setTotal(int total) {
        if (m_progress) {
            SendMessageW(m_progress, PBM_SETRANGE32, 0, total > 1 ? total : 1);
            SendMessageW(m_progress, PBM_SETPOS, 0, 0);
        }
        setCount(0, total);
        pump();
    }

    void setProgress(int completed, int total, const std::wstring &text) {
        const int upper = total > 1 ? total : 1;
        const int value = completed < 0 ? 0 : (completed > upper ? upper : completed);
        if (m_progress) {
            SendMessageW(m_progress, PBM_SETRANGE32, 0, upper);
            SendMessageW(m_progress, PBM_SETPOS, static_cast<WPARAM>(value), 0);
        }
        setCount(value, upper);
        setStatus(text);
    }

    // Blocks until the user dismisses the window. The caller keeps its update marker in place
    // meanwhile so the application is never started against a partial installation.
    void showFailure(const std::wstring &message) {
        if (!m_window)
            return;
        m_failed = true;
        if (m_count)
            SetWindowTextW(m_count, L"Update failed");
        if (m_close)
            ShowWindow(m_close, SW_SHOW);
        setStatus(L"The update could not be completed.\n\n" + message);
        SetForegroundWindow(m_window);
        if (m_close)
            SetFocus(m_close);

        MSG msg;
        while (!m_dismissed && GetMessageW(&msg, nullptr, 0, 0) > 0) {
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
        close();
    }

    void close() {
        if (m_window) {
            DestroyWindow(m_window);
            m_window = nullptr;
        }
    }

private:
    static constexpr const wchar_t *kClassName = L"VeluneUpdaterWindow";
    static constexpr DWORD kStyle = WS_POPUP | WS_CAPTION; // No close box: not cancellable mid-update.
    static constexpr int kClientWidth = 420;
    static constexpr int kMargin = 16;

    static LRESULT CALLBACK windowProc(HWND window, UINT message, WPARAM wParam, LPARAM lParam) {
        if (message == WM_NCCREATE) {
            const auto *create = reinterpret_cast<const CREATESTRUCTW *>(lParam);
            SetWindowLongPtrW(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(create->lpCreateParams));
        }
        auto *self = reinterpret_cast<ProgressDialog *>(GetWindowLongPtrW(window, GWLP_USERDATA));
        switch (message) {
        case WM_COMMAND:
            if (self && (LOWORD(wParam) == IDOK || LOWORD(wParam) == IDCANCEL)) {
                self->m_dismissed = true;
                return 0;
            }
            break;
        case WM_CLOSE:
            if (self && self->m_failed)
                self->m_dismissed = true;
            return 0; // Never close while an update is being applied.
        default:
            break;
        }
        return DefWindowProcW(window, message, wParam, lParam);
    }

    void pump() {
        MSG message;
        while (PeekMessageW(&message, nullptr, 0, 0, PM_REMOVE)) {
            TranslateMessage(&message);
            DispatchMessageW(&message);
        }
    }

    void setCount(int completed, int total) {
        if (m_count && !m_failed) {
            const std::wstring text = std::to_wstring(completed) + L" / " +
                                      std::to_wstring(total > 1 ? total : 1) + L" files";
            SetWindowTextW(m_count, text.c_str());
        }
    }

    int statusHeight(int width) const {
        int height = 18;
        if (!m_status)
            return height;
        if (HDC context = GetDC(m_status)) {
            HGDIOBJ previous = m_font ? SelectObject(context, m_font) : nullptr;
            RECT area{0, 0, width, 0};
            DrawTextW(context, m_statusText.c_str(), -1, &area, DT_CALCRECT | DT_WORDBREAK);
            if (area.bottom > height)
                height = area.bottom;
            if (previous)
                SelectObject(context, previous);
            ReleaseDC(m_status, context);
        }
        return height;
    }

    void layout() {
        if (!m_window)
            return;
        const int width = kClientWidth - 2 * kMargin;
        const int textHeight = statusHeight(width);
        int y = kMargin;
        MoveWindow(m_status, kMargin, y, width, textHeight, TRUE);
        y += textHeight + 12;
        MoveWindow(m_progress, kMargin, y, width, 18, TRUE);
        y += 18 + 4;
        MoveWindow(m_count, kMargin, y, width, 16, TRUE);
        y += 16;
        if (m_failed) {
            y += 12;
            MoveWindow(m_close, kClientWidth - kMargin - 90, y, 90, 26, TRUE);
            y += 26;
        }
        y += kMargin;

        RECT frame{0, 0, kClientWidth, y};
        AdjustWindowRectEx(&frame, kStyle, FALSE, WS_EX_TOPMOST);
        SetWindowPos(m_window, nullptr, 0, 0, frame.right - frame.left, frame.bottom - frame.top,
                     SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
    }

    void center() {
        if (!m_window)
            return;
        RECT work{};
        SystemParametersInfoW(SPI_GETWORKAREA, 0, &work, 0);
        RECT size{};
        GetWindowRect(m_window, &size);
        const int x = work.left + ((work.right - work.left) - (size.right - size.left)) / 2;
        const int y = work.top + ((work.bottom - work.top) - (size.bottom - size.top)) / 2;
        SetWindowPos(m_window, nullptr, x, y, 0, 0, SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
    }

    HWND m_window = nullptr;
    HWND m_status = nullptr;
    HWND m_progress = nullptr;
    HWND m_count = nullptr;
    HWND m_close = nullptr;
    HFONT m_font = nullptr;
    std::wstring m_statusText;
    bool m_failed = false;
    bool m_dismissed = false;
};

} // namespace velune_updater
