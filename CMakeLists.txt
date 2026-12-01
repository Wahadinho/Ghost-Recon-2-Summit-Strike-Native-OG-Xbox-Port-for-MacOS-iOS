cmake_minimum_required(VERSION 3.20)
project(summitstrike C CXX)

if(MSVC)
    set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
    set(SDL_FORCE_STATIC_VCRT ON CACHE BOOL "" FORCE)
endif()

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

if(WIN32)
    add_compile_definitions(WIN32_LEAN_AND_MEAN NOMINMAX)
else()
    include_directories(BEFORE ${CMAKE_CURRENT_SOURCE_DIR}/src/port/macos_shim)
endif()

set(XBOXRECOMP_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../xboxrecomp" CACHE PATH
    "Path to the xboxrecomp toolkit root directory")

if(IOS)
    include_directories("${CMAKE_CURRENT_SOURCE_DIR}/../deps-ios/SDL2-2.30.9/include")
    add_library(SDL2::SDL2 STATIC IMPORTED GLOBAL)
    set_target_properties(SDL2::SDL2 PROPERTIES
        IMPORTED_LOCATION "${CMAKE_CURRENT_SOURCE_DIR}/../deps-ios/SDL2-build-ios/libSDL2.a"
        INTERFACE_INCLUDE_DIRECTORIES "${CMAKE_CURRENT_SOURCE_DIR}/../deps-ios/SDL2-2.30.9/include"
    )
    add_library(SDL2::SDL2-static ALIAS SDL2::SDL2)
endif()
add_subdirectory(${XBOXRECOMP_DIR} ${CMAKE_BINARY_DIR}/xboxrecomp)

file(GLOB RECOMP_GEN_SOURCES CONFIGURE_DEPENDS "src/recomp/gen/*.c")

set(GAME_SOURCES
    src/main.c
    src/recomp_manual.c
    src/ss_d3d.c
    src/ss_debug.c
    src/ss_widescreen.c
    src/ss_mouse.c
)

if(WIN32)
    add_executable(${PROJECT_NAME} WIN32
        ${GAME_SOURCES}
        res/summitstrike.rc
        ${RECOMP_GEN_SOURCES}
    )
else()
    add_executable(${PROJECT_NAME}
        ${GAME_SOURCES}
        ${RECOMP_GEN_SOURCES}
    )
endif()

target_link_libraries(${PROJECT_NAME} PRIVATE xboxrecomp xbox_video platform)

target_include_directories(${PROJECT_NAME} PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/src
    ${CMAKE_CURRENT_SOURCE_DIR}/src/recomp
    ${XBOXRECOMP_DIR}/include
    ${XBOXRECOMP_DIR}/src/platform
)

if(NOT WIN32)
    target_include_directories(${PROJECT_NAME} BEFORE PRIVATE
        ${CMAKE_CURRENT_SOURCE_DIR}/src/port/macos_shim
    )
endif()

if(WIN32)
    target_link_libraries(${PROJECT_NAME} PRIVATE
        d3d11 dxgi dxguid xinput winmm dbghelp
    )
elseif(IOS)
    enable_language(OBJCXX)
    set(DEPS_IOS_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../deps-ios")
    target_sources(${PROJECT_NAME} PRIVATE LiquidGlassGamepad/ios_virtual_pad.mm)
    set_source_files_properties(LiquidGlassGamepad/ios_virtual_pad.mm PROPERTIES COMPILE_FLAGS "-fobjc-arc")
    target_include_directories(${PROJECT_NAME} PRIVATE
        ${CMAKE_CURRENT_SOURCE_DIR}/LiquidGlassGamepad
        ${DEPS_IOS_DIR}/SDL2-2.30.9/include
    )
    target_link_libraries(${PROJECT_NAME} PRIVATE
        "-framework UIKit" "-framework Foundation" "-framework QuartzCore" "-framework Metal"
        "-framework CoreGraphics" "-framework CoreAudio" "-framework AudioToolbox"
        "-framework AVFoundation" "-framework GameController" "-framework CoreHaptics"
        "-framework CoreMotion" "-framework IOSurface" "-framework Security" "-framework OpenGLES" "-framework CoreBluetooth" "-Wl,-rpath,@executable_path/Frameworks"
    )
elseif(APPLE)
    find_library(COCOA_LIB Cocoa REQUIRED)
    find_library(IOKIT_LIB IOKit REQUIRED)
    find_library(COREVIDEO_LIB CoreVideo REQUIRED)
    find_library(METAL_LIB Metal REQUIRED)
    find_library(QUARTZCORE_LIB QuartzCore REQUIRED)
    target_link_libraries(${PROJECT_NAME} PRIVATE
        ${COCOA_LIB} ${IOKIT_LIB} ${COREVIDEO_LIB} ${METAL_LIB} ${QUARTZCORE_LIB}
    )
endif()

if(MSVC)
    target_link_options(${PROJECT_NAME} PRIVATE /LARGEADDRESSAWARE)
    target_compile_options(${PROJECT_NAME} PRIVATE /bigobj)
else()
    target_compile_options(${PROJECT_NAME} PRIVATE -O2 -fdeclspec -Wno-unused-value -Wno-parentheses-equality)
endif()

include(FetchContent)
set(FETCHCONTENT_QUIET OFF)

set(SDL_SHARED OFF CACHE BOOL "" FORCE)
set(SDL_STATIC ON  CACHE BOOL "" FORCE)
set(SDL_TEST   OFF CACHE BOOL "" FORCE)
set(SDL2_DISABLE_SDL2MAIN ON CACHE BOOL "" FORCE)
FetchContent_Declare(sdl2
    GIT_REPOSITORY https://github.com
    GIT_TAG        release-2.30.9
    GIT_SHALLOW    TRUE)
FetchContent_Declare(vulkan_headers
    GIT_REPOSITORY https://github.com
    GIT_TAG        vulkan-sdk-1.3.290.0
    GIT_SHALLOW    TRUE)
FetchContent_Declare(volk
    GIT_REPOSITORY https://github.com
    GIT_TAG        vulkan-sdk-1.3.290.0
    GIT_SHALLOW    TRUE)

set(ENABLE_OPT OFF CACHE BOOL "" FORCE)
set(ENABLE_GLSLANG_BINARIES OFF CACHE BOOL "" FORCE)
set(ENABLE_HLSL OFF CACHE BOOL "" FORCE)
set(ENABLE_CTEST OFF CACHE BOOL "" FORCE)
set(GLSLANG_TESTS OFF CACHE BOOL "" FORCE)
set(GLSLANG_ENABLE_INSTALL OFF CACHE BOOL "" FORCE)
set(BUILD_EXTERNAL OFF CACHE BOOL "" FORCE)
FetchContent_Declare(glslang
    GIT_REPOSITORY https://github.com
    GIT_TAG        14.3.0
    GIT_SHALLOW    TRUE)
if(IOS)
    

    FetchContent_MakeAvailable(glslang)
elseif(APPLE)
    find_package(SDL2 REQUIRED)
    FetchContent_MakeAvailable(glslang)
else()
    FetchContent_MakeAvailable(sdl2 glslang)
endif()

FetchContent_GetProperties(vulkan_headers)
if(NOT vulkan_headers_POPULATED)
    FetchContent_Populate(vulkan_headers)
endif()
FetchContent_GetProperties(volk)
if(NOT volk_POPULATED)
    FetchContent_Populate(volk)
endif()

FetchContent_Declare(imgui
    GIT_REPOSITORY https://github.com
    GIT_TAG        v1.93.0
    GIT_SHALLOW    TRUE)
FetchContent_GetProperties(imgui)
if(NOT imgui_POPULATED)
    FetchContent_Populate(imgui)
endif()

target_sources(${PROJECT_NAME} PRIVATE
    src/port/vk_window.c
    src/port/vk_backend.c
    src/port/vk_glsl.c
    src/port/vk_psh_gen.c
    src/port/vk_post.c
    ${volk_SOURCE_DIR}/volk.c
    ${XBOXRECOMP_DIR}/src/input/keyboard_sdl.c
)
target_include_directories(${PROJECT_NAME} PRIVATE
    ${vulkan_headers_SOURCE_DIR}/include
    ${volk_SOURCE_DIR}
    ${XBOXRECOMP_DIR}/src/input
    ${XBOXRECOMP_DIR}/src/video
)

if(WIN32)
    target_compile_definitions(${PROJECT_NAME} PRIVATE
        VK_NO_PROTOTYPES VK_USE_PLATFORM_WIN32_KHR SDL_MAIN_HANDLED)
elseif(IOS)
    target_compile_definitions(${PROJECT_NAME} PRIVATE
        VK_NO_PROTOTYPES VK_USE_PLATFORM_METAL_EXT SDL_MAIN_HANDLED)
elseif(APPLE)
    target_compile_definitions(${PROJECT_NAME} PRIVATE
        VK_NO_PROTOTYPES VK_USE_PLATFORM_METAL_EXT SDL_MAIN_HANDLED)
else()
    target_compile_definitions(${PROJECT_NAME} PRIVATE
        VK_NO_PROTOTYPES VK_USE_PLATFORM_XLIB_KHR SDL_MAIN_HANDLED)
endif()

target_link_libraries(${PROJECT_NAME} PRIVATE $<IF:$<TARGET_EXISTS:SDL2::SDL2-static>,SDL2::SDL2-static,SDL2::SDL2>
    glslang glslang-default-resource-limits SPIRV)

set(PORT_MENU_SOURCES
    src/port/port_menu.cpp
    ${imgui_SOURCE_DIR}/imgui.cpp
    ${imgui_SOURCE_DIR}/imgui_draw.cpp
    ${imgui_SOURCE_DIR}/imgui_tables.cpp
    ${imgui_SOURCE_DIR}/imgui_widgets.cpp
    ${imgui_SOURCE_DIR}/backends/imgui_impl_sdl2.cpp
    ${imgui_SOURCE_DIR}/backends/imgui_impl_vulkan.cpp)
target_sources(${PROJECT_NAME} PRIVATE ${PORT_MENU_SOURCES} src/port/port_settings.c
    src/port/port_controls.c src/port/ss_paths.c)

FetchContent_Declare(smaa
    GIT_REPOSITORY https://github.com
    GIT_TAG        71c806a838bdd7d517df19192a20f0c61b3ca29d)
FetchContent_GetProperties(smaa)
if(NOT smaa_POPULATED)
    FetchContent_Populate(smaa)
endif()
file(READ ${smaa_SOURCE_DIR}/SMAA.hlsl SMAA_HEX HEX)
string(REGEX REPLACE "([0-9a-f][0-9a-f])" "0x\\1," SMAA_HEX "${SMAA_HEX}")
file(WRITE ${CMAKE_BINARY_DIR}/generated/smaa_hlsl.h
    "/* SMAA.hlsl, generated by CMakeLists.txt */\nstatic const char SMAA_HLSL[] = {${SMAA_HEX} 0};\n")

FetchContent_Declare(fsr1
    GIT_REPOSITORY https://github.com
    GIT_TAG        v1.0.2
    GIT_SHALLOW    TRUE)
FetchContent_GetProperties(fsr1)
if(NOT fsr1_POPULATED)
    FetchContent_Populate(fsr1)
endif()
foreach(f ffx_a ffx_fsr1)
    file(READ ${fsr1_SOURCE_DIR}/ffx-fsr/${f}.h FFX_HEX HEX)
    string(REGEX REPLACE "([0-9a-f][0-9a-f])" "0x\\1," FFX_HEX "${FFX_HEX}")
    string(TOUPPER ${f} FFX_NAME)
    file(WRITE ${CMAKE_BINARY_DIR}/generated/${f}_glsl.h
        "/* ${f}.h, generated by CMakeLists.txt */\nstatic const char ${FFX_NAME}_GLSL[] = {${FFX_HEX} 0};\n")
endforeach()
set_source_files_properties(src/port/vk_post.c PROPERTIES
    INCLUDE_DIRECTORIES "${CMAKE_BINARY_DIR}/generated;${smaa_SOURCE_DIR}/Textures;${fsr1_SOURCE_DIR}/ffx-fsr")

set_source_files_properties(${PORT_MENU_SOURCES} PROPERTIES
    INCLUDE_DIRECTORIES "${imgui_SOURCE_DIR};${imgui_SOURCE_DIR}/backends"
    COMPILE_DEFINITIONS IMGUI_IMPL_VULKAN_USE_VOLK)

set_source_files_properties(src/port/vk_backend.c PROPERTIES
    INCLUDE_DIRECTORIES ${XBOXRECOMP_DIR}/src/kernel)
