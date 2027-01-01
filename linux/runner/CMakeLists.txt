cmake_minimum_required(VERSION 3.13)
project(runner LANGUAGES CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME}
  "auth_webview_bridge.cc"
  "auth_webview_bridge.h"
  "main.cc"
  "my_application.cc"
  "window_chrome.cc"
  "window_chrome.h"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the application ID.
add_definitions(-DAPPLICATION_ID="${APPLICATION_ID}")

# Add dependency libraries. Add any application-specific dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::GTK)

if(WEBKIT_FOUND)
  target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::WEBKIT)
  target_compile_definitions(${BINARY_NAME} PRIVATE PIKO_HAVE_WEBKITGTK=1)
else()
  message(WARNING "WebKitGTK development libraries (webkit2gtk-4.1 or webkit2gtk-4.0) not found; in-app Linux sign-in window will be disabled. Install libwebkit2gtk-4.1-dev (Debian/Ubuntu) or webkit2gtk4.1-devel (Fedora).")
  target_compile_definitions(${BINARY_NAME} PRIVATE PIKO_HAVE_WEBKITGTK=0)
endif()

target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")
