# Piko

> Alternative desktop client for Yapin' built with Flutter.

## Alpha builds

Piko is currently in early alpha. It may contain many bugs, unfinished
features, or unexpected behavior. Use the daily macOS and Windows builds at
your own discretion. New builds are published as [GitHub pre-releases](https://github.com/ilyeshdz/piko/releases).

## Sign-in

Sign-in opens a native authentication WebView window on macOS (`WKWebView`),
Windows (`WebView2`), and Linux (`WebKitGTK`). It loads Yapin' directly so
email, username, Google sign-in, bot checks, and 2FA (`aal2`) work natively in
an ephemeral session. Piko checks that the snapshot originates from an allowed
Yapin HTTPS origin before capturing the session and closing the window.

### Platform prerequisites

- **macOS**: Uses built-in WebKit; no extra setup required.
- **Windows**: Requires the Microsoft Edge WebView2 Runtime (included with
  Windows 11 and most Windows 10 systems). The WebView2 SDK is fetched
  automatically by CMake during build.
- **Linux**: Requires WebKitGTK development libraries at build time:
  `libwebkit2gtk-4.1-dev` on Debian/Ubuntu or `webkit2gtk4.1-devel` on Fedora.
