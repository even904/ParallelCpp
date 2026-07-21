# cmake/toolchain.cmake
# ----------------------------------------------------------------------------
# 跨主机 / 跨平台 工具链自动选择模块
#
# 用法：在主 CMakeLists.txt 的 project() 之前 include(cmake/toolchain.cmake)
#       即可让 CMake 据此启用 C / C++ 语言并选中编译器。
#
# 命令行可覆盖变量（-D）：
#   TOOLCHAIN_HOST_OS  : windows | linux | macos            (默认自动识别主机)
#   TOOLCHAIN_ROOT     : 编译器安装根目录 (其下应含 bin/)    (默认按平台推断)
#   TOOLCHAIN_C        : C   编译器可执行文件名              (默认 gcc / clang)
#   TOOLCHAIN_CXX      : C++ 编译器可执行文件名              (默认 g++ / clang++)
#   MSYS2_ROOT         : Windows 上 MSYS2 安装根目录         (默认 C:/msys64)
#   MSYS2_ENV          : ucrt64 | mingw64 | clang64 | clangarm64
#                                                            (默认 ucrt64)
# ----------------------------------------------------------------------------
include_guard(GLOBAL)

# --- 1. 识别主机平台 ---------------------------------------------------------
if(NOT DEFINED TOOLCHAIN_HOST_OS)
    if(CMAKE_HOST_SYSTEM_NAME STREQUAL "Windows")
        set(TOOLCHAIN_HOST_OS "windows")
    elseif(CMAKE_HOST_SYSTEM_NAME STREQUAL "Linux")
        set(TOOLCHAIN_HOST_OS "linux")
    elseif(CMAKE_HOST_SYSTEM_NAME STREQUAL "Darwin")
        set(TOOLCHAIN_HOST_OS "macos")
    else()
        set(TOOLCHAIN_HOST_OS "${CMAKE_HOST_SYSTEM_NAME}")
    endif()
endif()
set(TOOLCHAIN_HOST_OS "${TOOLCHAIN_HOST_OS}" CACHE STRING "Host operating system")

# --- 2. 根据平台确定默认编译器名与默认根目录 ---------------------------------
if(TOOLCHAIN_HOST_OS STREQUAL "windows")
    set(MSYS2_ROOT "C:/msys64" CACHE PATH "MSYS2 installation root")
    set(MSYS2_ENV  "ucrt64"    CACHE STRING "MSYS2 sub-environment")
    set_property(CACHE MSYS2_ENV PROPERTY STRINGS ucrt64 mingw64 clang64 clangarm64)

    if(NOT DEFINED TOOLCHAIN_ROOT)
        set(TOOLCHAIN_ROOT "${MSYS2_ROOT}/${MSYS2_ENV}")
    endif()

    if(MSYS2_ENV MATCHES "^clang")
        set(_DEFAULT_C   clang)
        set(_DEFAULT_CXX clang++)
    else()
        set(_DEFAULT_C   gcc)
        set(_DEFAULT_CXX g++)
    endif()
elseif(TOOLCHAIN_HOST_OS STREQUAL "macos")
    set(_DEFAULT_C   clang)
    set(_DEFAULT_CXX clang++)
else()
    set(_DEFAULT_C   gcc)
    set(_DEFAULT_CXX g++)
endif()

if(NOT DEFINED TOOLCHAIN_C)
    set(TOOLCHAIN_C "${_DEFAULT_C}")
endif()
if(NOT DEFINED TOOLCHAIN_CXX)
    set(TOOLCHAIN_CXX "${_DEFAULT_CXX}")
endif()
set(TOOLCHAIN_ROOT "${TOOLCHAIN_ROOT}" CACHE PATH "Toolchain root (contains bin/)")
set(TOOLCHAIN_C    "${TOOLCHAIN_C}"    CACHE STRING "C compiler name")
set(TOOLCHAIN_CXX  "${TOOLCHAIN_CXX}"  CACHE STRING "C++ compiler name")

# --- 3. 在 TOOLCHAIN_ROOT/bin 下查找编译器，回退到系统 PATH -------------------
# 必须在 project() 之前以 CACHE FILEPATH 形式写出，CMake 才会据此启用语言。
if(NOT CMAKE_C_COMPILER)
    find_program(_TC_FIND_C ${TOOLCHAIN_C}
        HINTS "${TOOLCHAIN_ROOT}/bin" "${TOOLCHAIN_ROOT}"
        NO_DEFAULT_PATH)
    if(NOT _TC_FIND_C)
        find_program(_TC_FIND_C ${TOOLCHAIN_C})
    endif()
    if(_TC_FIND_C)
        set(CMAKE_C_COMPILER "${_TC_FIND_C}" CACHE FILEPATH "C compiler")
    endif()
    unset(_TC_FIND_C CACHE)
endif()

if(NOT CMAKE_CXX_COMPILER)
    find_program(_TC_FIND_CXX ${TOOLCHAIN_CXX}
        HINTS "${TOOLCHAIN_ROOT}/bin" "${TOOLCHAIN_ROOT}"
        NO_DEFAULT_PATH)
    if(NOT _TC_FIND_CXX)
        find_program(_TC_FIND_CXX ${TOOLCHAIN_CXX})
    endif()
    if(_TC_FIND_CXX)
        set(CMAKE_CXX_COMPILER "${_TC_FIND_CXX}" CACHE FILEPATH "C++ compiler")
    endif()
    unset(_TC_FIND_CXX CACHE)
endif()

# --- 4. 输出诊断信息 ---------------------------------------------------------
message(STATUS "==== toolchain.cmake ====")
message(STATUS "  Host OS         : ${TOOLCHAIN_HOST_OS}")
if(TOOLCHAIN_HOST_OS STREQUAL "windows")
    message(STATUS "  MSYS2 root      : ${MSYS2_ROOT}")
    message(STATUS "  MSYS2 env       : ${MSYS2_ENV}")
endif()
message(STATUS "  Toolchain root  : ${TOOLCHAIN_ROOT}")
message(STATUS "  C   compiler    : ${CMAKE_C_COMPILER}")
message(STATUS "  C++ compiler    : ${CMAKE_CXX_COMPILER}")

if(NOT CMAKE_C_COMPILER OR NOT CMAKE_CXX_COMPILER)
    message(FATAL_ERROR
        "[toolchain] 未找到 C/C++ 编译器。\n"
        "请用 -DTOOLCHAIN_ROOT=<含 bin/ 的目录> 指定，或\n"
        "  -DMSYS2_ENV=ucrt64|mingw64|clang64 选择 MSYS2 子环境。")
endif()

# --- 5. vcpkg triplet 自动选择 (兼容 vcpkg.cmake 链式加载) -------------------
# 当本文件被 vcpkg.cmake 通过 VCPKG_CHAINLOAD_TOOLCHAIN_FILE 链式加载时，
# 下面设置的 VCPKG_TARGET_TRIPLET 会被 vcpkg 尊重。
# 普通构建 (无 vcpkg) 时该变量只是个无害的 CACHE 变量。
#
# 默认 Windows triplet 是 x64-windows (MSVC 运行时)，与 MSYS2 不兼容；
# 必须切换到 mingw 系列：
#   ucrt64 / mingw64 / clang64 -> x64-mingw-dynamic
#   clangarm64                 -> arm64-mingw-dynamic
if(TOOLCHAIN_HOST_OS STREQUAL "windows")
    if(MSYS2_ENV STREQUAL "clangarm64")
        set(_DEFAULT_TRIPLET "arm64-mingw-dynamic")
    else()
        set(_DEFAULT_TRIPLET "x64-mingw-dynamic")
    endif()
    if(NOT DEFINED VCPKG_TARGET_TRIPLET)
        set(VCPKG_TARGET_TRIPLET "${_DEFAULT_TRIPLET}" CACHE STRING "vcpkg triplet")
    endif()
    unset(_DEFAULT_TRIPLET)
    message(STATUS "  vcpkg triplet   : ${VCPKG_TARGET_TRIPLET}  (用 -DVCPKG_TARGET_TRIPLET=... 覆盖)")
endif()

# --- 6. vcpkg 使用提示 -------------------------------------------------------
# 仅在用户已设置 VCPKG_ROOT 环境变量但未用 vcpkg toolchain 时给出提示。
if(DEFINED ENV{VCPKG_ROOT} AND NOT DEFINED VCPKG_INSTALLED_DIR AND NOT DEFINED _VCPKG_TOOLCHAIN_INCL)
    if(EXISTS "$ENV{VCPKG_ROOT}/scripts/buildsystems/vcpkg.cmake")
        message(STATUS "  [hint] 检测到 VCPKG_ROOT=$ENV{VCPKG_ROOT}")
        message(STATUS "         如需启用 vcpkg 包管理，请改用：")
        message(STATUS "         cmake -DCMAKE_TOOLCHAIN_FILE=$ENV{VCPKG_ROOT}/scripts/buildsystems/vcpkg.cmake")
        message(STATUS "               -DVCPKG_CHAINLOAD_TOOLCHAIN_FILE=${CMAKE_CURRENT_LIST_FILE}")
        message(STATUS "               -DVCPKG_TARGET_TRIPLET=${VCPKG_TARGET_TRIPLET}")
        message(STATUS "               -DVCPKG_HOST_TRIPLET=${VCPKG_TARGET_TRIPLET}")
        message(STATUS "               -S . -B build/Debug -G Ninja")
        message(STATUS "         (triplet 必须命令行显式指定，chainload 时已太晚被 vcpkg 读取)")
    endif()
endif()
