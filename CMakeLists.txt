cmake_minimum_required(VERSION 3.22)

# ---- 跨平台 / 跨主机 工具链选择 (必须在 project() 之前) ----
include(${CMAKE_CURRENT_LIST_DIR}/cmake/toolchain.cmake)

# ---- 语言标准 ----
set(CMAKE_C_STANDARD 23)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS ON)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS ON)

if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE "Debug" CACHE STRING "Build type" FORCE)
endif()
set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS
    Debug Release RelWithDebInfo MinSizeRel)

# ---- 导出 compile_commands.json (供 clangd 等工具使用) ----
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

# 将其复制到仓库根目录，便于 CLI clangd / 非 VSCode 编辑器自动发现
if(CMAKE_EXPORT_COMPILE_COMMANDS AND NOT CMAKE_SOURCE_DIR STREQUAL CMAKE_BINARY_DIR)
    add_custom_target(compile_commands ALL
        ${CMAKE_COMMAND} -E copy_if_different
            ${CMAKE_BINARY_DIR}/compile_commands.json
            ${CMAKE_SOURCE_DIR}/compile_commands.json
        COMMENT "Copying compile_commands.json to source root for clangd"
    )
endif()

set(CMAKE_PROJECT_NAME ParallelCpp)

project(${CMAKE_PROJECT_NAME} LANGUAGES C CXX)

# ---- 编译选项（按构建类型/编译器分流） ----
# 不再全局加 -Os：交给 CMake 按构建类型自动选择优化级别。
#
# CMake 默认 (GNU/Clang)：
#   Debug         : -g              (无优化，便于调试)
#   Release       : -O3 -DNDEBUG    (高优化)
#   RelWithDebInfo: -O2 -g -DNDEBUG
#   MinSizeRel    : -Os -DNDEBUG
# 如需 MSVC 更激进设置或额外调优，参见下方 option。
if(MSVC)
    # 把 Release 提到 /O2 + 内联展开 + 整程序优化(/GL 需配 /LTCG 链接)
    set(CMAKE_CXX_FLAGS_RELEASE       "/O2 /Ob3 /Oi /Ot /GL /DNDEBUG" CACHE STRING "" FORCE)
    set(CMAKE_C_FLAGS_RELEASE         "/O2 /Ob3 /Oi /Ot /GL /DNDEBUG" CACHE STRING "" FORCE)
    set(CMAKE_EXE_LINKER_FLAGS_RELEASE "/LTCG" CACHE STRING "" FORCE)
    # MSVC 多进程编译：单个 cl.exe 调用内部并行编译多个 TU
    add_compile_options(/MP)
else()
    add_compile_options(-Wall -Wextra -Wpedantic)
endif()

# ---- 多线程/并行构建 ----
# Ninja 生成器：默认按 CPU 逻辑核数自动并行 (无需任何配置)
# Makefile 生成器：需 cmake --build . --parallel N (或设 CMAKE_BUILD_PARALLEL_LEVEL)
# MSVC：见上方 /MP
# CMake Presets (CMakePresets.json) 中 buildPreset 已写死 jobs 数量。

# 可选的额外高优化开关（仅作用于非 Debug 配置）
option(ENABLE_NATIVE "针对本机 CPU 优化 (-march=native, 仅 GCC/Clang)" OFF)
option(ENABLE_LTO    "链接时优化 LTO (Release / RelWithDebInfo / MinSizeRel)" OFF)

if(ENABLE_NATIVE AND NOT MSVC)
    add_compile_options($<$<NOT:$<CONFIG:Debug>>:-march=native>)
endif()

if(ENABLE_LTO)
    set(CMAKE_INTERPROCEDURAL_OPTIMIZATION_RELEASE         ON)
    set(CMAKE_INTERPROCEDURAL_OPTIMIZATION_RELWITHDEBINFO  ON)
    set(CMAKE_INTERPROCEDURAL_OPTIMIZATION_MINSIZEREL      ON)
endif()

add_executable(${CMAKE_PROJECT_NAME})

target_sources(${CMAKE_PROJECT_NAME} PRIVATE
    ${CMAKE_CURRENT_LIST_DIR}/main.cpp
)

target_include_directories(${CMAKE_PROJECT_NAME} PRIVATE
)

# ---- 第三方依赖 (双模式：默认 pacman，可选 vcpkg) ---------------------------
# find_package 对两种来源都成立，CMake 自动按搜索路径命中：
#
# [默认 / 推荐] pacman 路径 (ucrt64 ABI 一致，秒装)：
#       pacman -S mingw-w64-ucrt-x86_64-fmt
#   命令行 (无需任何 -D)：
#       cmake --preset pacman-debug      && cmake --build --preset pacman-debug
#   VSCode：在 CMake Tools 侧栏选择 "pacman-debug" preset 即可
#
# [可选] vcpkg 路径 (跨平台 / 版本锁定)：
#       cmake --preset vcpkg-debug      && cmake --build --preset vcpkg-debug
#   vcpkg 按 vcpkg.json 在 build/<preset>/vcpkg_installed/ 下安装
find_package(fmt CONFIG REQUIRED)
target_link_libraries(${CMAKE_PROJECT_NAME} PRIVATE fmt::fmt)

# ---- 生成 Intel HEX 与体积报告 (仅嵌入式交叉编译场景) ----
# 主机构建时 CMAKE_OBJCOPY / CMAKE_SIZE 通常为空，或主机 != 目标，此处跳过。
if(CMAKE_OBJCOPY AND CMAKE_SIZE
        AND NOT CMAKE_HOST_SYSTEM_NAME STREQUAL CMAKE_SYSTEM_NAME)
    add_custom_command(TARGET ${CMAKE_PROJECT_NAME} POST_BUILD
        COMMAND ${CMAKE_OBJCOPY} -O ihex
                $<TARGET_FILE:${CMAKE_PROJECT_NAME}> ${CMAKE_PROJECT_NAME}.hex
        COMMAND ${CMAKE_SIZE} $<TARGET_FILE:${CMAKE_PROJECT_NAME}>
        BYPRODUCTS ${CMAKE_PROJECT_NAME}.hex
        WORKING_DIRECTORY ${CMAKE_BINARY_DIR}
        COMMENT "Generating Intel HEX file and printing memory usage"
    )
endif()
