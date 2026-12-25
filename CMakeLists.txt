cmake_minimum_required(VERSION 3.20)
project(DirtTownModInstaller VERSION 1.0.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# Static MSVC runtime (/MT) for zero external VC++ Redistributable dependencies.
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

# Generate C++ byte array header from canonical catalog.json so both EXE and unit tests share one source of truth.
set(CATALOG_JSON_PATH "${CMAKE_CURRENT_SOURCE_DIR}/catalog.json")
set(GENERATED_DIR "${CMAKE_CURRENT_BINARY_DIR}/generated")
set(EMBEDDED_CATALOG_HEADER "${GENERATED_DIR}/embedded_catalog.h")
file(MAKE_DIRECTORY "${GENERATED_DIR}")

file(READ "${CATALOG_JSON_PATH}" CATALOG_HEX HEX)
string(REGEX REPLACE "([0-9a-f][0-9a-f])" "0x\\1," CATALOG_BYTES "${CATALOG_HEX}")
file(WRITE "${EMBEDDED_CATALOG_HEADER}"
"#pragma once\n"
"#include <cstddef>\n"
"namespace dtinst {\n"
"inline constexpr unsigned char kEmbeddedCatalogBytes[] = { ${CATALOG_BYTES} 0x00 };\n"
"inline constexpr std::size_t kEmbeddedCatalogSize = sizeof(kEmbeddedCatalogBytes) - 1;\n"
"} // namespace dtinst\n"
)
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${CATALOG_JSON_PATH}")

add_library(dtinst_core STATIC
    src/util.cpp
    src/sha256.cpp
    src/json.cpp
    src/vdf.cpp
    src/zip.cpp
    src/net.cpp
    src/catalog.cpp
    src/paths.cpp
    src/i18n.cpp
    src/engine.cpp
    src/cli.cpp
)

target_include_directories(dtinst_core PUBLIC
    "${CMAKE_CURRENT_SOURCE_DIR}/src"
    "${GENERATED_DIR}"
)

target_compile_definitions(dtinst_core PUBLIC
    WIN32_LEAN_AND_MEAN
    NOMINMAX
    UNICODE
    _UNICODE
    _WIN32_WINNT=0x0A00
    NTDDI_VERSION=0x0A000000
)

if(MSVC)
    target_compile_options(dtinst_core PRIVATE /W4 /WX /utf-8 /permissive- /EHsc)
endif()

target_link_libraries(dtinst_core PUBLIC
    bcrypt
    winhttp
    advapi32
    shell32
    ole32
    uuid
    user32
    shlwapi
)

add_executable(DirtTownModInstaller WIN32
    src/gui.cpp
    src/main.cpp
    resources/app.rc
)

target_link_libraries(DirtTownModInstaller PRIVATE
    dtinst_core
    comctl32
    gdi32
    comdlg32
    uxtheme
)

if(MSVC)
    target_compile_options(DirtTownModInstaller PRIVATE /W4 /WX /utf-8 /permissive- /EHsc)
    target_link_options(DirtTownModInstaller PRIVATE /MANIFEST:NO /Brepro)
endif()

enable_testing()

add_executable(test_installer
    tests/test_installer.cpp
)

target_link_libraries(test_installer PRIVATE dtinst_core)

if(MSVC)
    target_compile_options(test_installer PRIVATE /W4 /WX /utf-8 /permissive- /EHsc)
endif()

target_compile_definitions(test_installer PRIVATE
    DTINST_EXE_PATH="$<TARGET_FILE:DirtTownModInstaller>"
)
add_dependencies(test_installer DirtTownModInstaller)

add_test(NAME test_installer COMMAND test_installer)
