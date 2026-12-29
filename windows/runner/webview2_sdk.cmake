# FetchContent keeps the pinned WebView2 SDK under the application's build
# directory so builds do not require nuget.exe or extra runtime DLLs.
function(piko_fetch_webview2_sdk output version sha256 url)
  include(FetchContent)
  if(POLICY CMP0135)
    cmake_policy(SET CMP0135 NEW)
  endif()
  FetchContent_Declare(piko_webview2_sdk
      URL "${url}"
      URL_HASH "SHA256=${sha256}"
      TLS_VERIFY ON
      TIMEOUT 180
      DOWNLOAD_NAME "webview2.zip")
  FetchContent_MakeAvailable(piko_webview2_sdk)
  set(sdk_root "${piko_webview2_sdk_SOURCE_DIR}")
  foreach(path IN ITEMS
      build/native/include/WebView2.h
      build/native/x64/WebView2LoaderStatic.lib
      build/native/arm64/WebView2LoaderStatic.lib)
    if(NOT EXISTS "${sdk_root}/${path}")
      message(FATAL_ERROR "WebView2 SDK ${version} is incomplete: ${sdk_root}/${path}")
    endif()
  endforeach()
  message(STATUS "WebView2 SDK ${version}: ${sdk_root}")
  set(${output} "${sdk_root}" PARENT_SCOPE)
endfunction()

function(piko_webview2_arch output)
  if(CMAKE_VS_PLATFORM_NAME)
    set(platform "${CMAKE_VS_PLATFORM_NAME}")
  else()
    set(platform "${MSVC_CXX_ARCHITECTURE_ID}")
  endif()
  string(TOLOWER "${platform}" platform)
  if(NOT platform STREQUAL "x64" AND NOT platform STREQUAL "arm64")
    message(FATAL_ERROR "Unsupported WebView2 target architecture: '${platform}'. Expected x64 or ARM64.")
  endif()
  set(${output} "${platform}" PARENT_SCOPE)
endfunction()

piko_webview2_arch(PIKO_WEBVIEW2_ARCH)
set(PIKO_WEBVIEW2_VERSION "1.0.4258.31")
piko_fetch_webview2_sdk(
  PIKO_WEBVIEW2_SDK_DIR
  "${PIKO_WEBVIEW2_VERSION}"
  "56f7f4b8bf9aee4b8efefbbdd4f67d5f74ebd1b100ed0806da71bf76af481aa9"
  "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/${PIKO_WEBVIEW2_VERSION}/microsoft.web.webview2.${PIKO_WEBVIEW2_VERSION}.nupkg"
)

add_library(piko_webview2 STATIC IMPORTED)
set_target_properties(piko_webview2 PROPERTIES
  IMPORTED_LOCATION "${PIKO_WEBVIEW2_SDK_DIR}/build/native/${PIKO_WEBVIEW2_ARCH}/WebView2LoaderStatic.lib"
  INTERFACE_INCLUDE_DIRECTORIES "${PIKO_WEBVIEW2_SDK_DIR}/build/native/include"
)
