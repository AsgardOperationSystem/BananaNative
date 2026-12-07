# Asgard OS (AYN Thor, Linux aarch64, glibc): the Android host (android/host/CMakeLists.txt) built for Linux with the same sources.
# Ported from Peanuts Native's asgard/ (github.com/AsgardOperationSystem/peanuts-native, branch asgard-thor), which does the same for that sibling port.
# The Android code is compiled as it is, with __ANDROID__ defined, against asgard/shim: stand-in headers for the NDK APIs it uses and
# asgard/shim/*.c, which implements them on Linux (AAudio on SDL3, AMediaCodec on libavcodec, ANativeWindow over an SDL window, logging to stderr).
# The front end (asgard/banana_linux.c) is the executable: it opens the SDL window, forwards the pad to the host's launcher interface
# (nxhost_input_*), and runs nxhost_main on its own thread, as the APK's nxlaunch.c does.
#   asgard/build-thor.sh            (in Asgard's build container) -> build-thor/<GAME>/banana-linux, libnxhost.so
cmake_minimum_required(VERSION 3.22)
project(nxhost_asgard C CXX ASM)

if(NOT GAME)
  message(FATAL_ERROR "GAME is not set: -DGAME=<base game title ID> (the profiles are in dm/games)")
endif()
find_package(Python3 REQUIRED COMPONENTS Interpreter)

get_filename_component(ROOT "${CMAKE_CURRENT_SOURCE_DIR}/.." ABSOLUTE)
set(AHOST ${ROOT}/android/host)
set(HOST ${ROOT}/dm/host)
set(GFX ${ROOT}/dm/gfx)
set(TP ${ROOT}/dm/third_party)
set(GEN ${CMAKE_CURRENT_BINARY_DIR}/gen)
set(SHIM ${CMAKE_CURRENT_SOURCE_DIR}/shim)

# Mach-O assembly → ELF assembly, as android/host does
set(ASM_IN ${HOST}/entry.S ${GFX}/nvn/nvn_entry.S ${GFX}/nvn/nvn_thunks.S)
set(ASM_OUT)
foreach(s ${ASM_IN})
  get_filename_component(n ${s} NAME_WE)
  set(o ${GEN}/asm/${n}.S)
  add_custom_command(OUTPUT ${o}
    COMMAND ${Python3_EXECUTABLE} ${AHOST}/macho_asm_to_elf.py ${s} ${o}
    DEPENDS ${s} ${AHOST}/macho_asm_to_elf.py)
  list(APPEND ASM_OUT ${o})
endforeach()

# The host's sources: android/host's list
file(GLOB HOST_C CONFIGURE_DEPENDS ${HOST}/*.c)
list(REMOVE_ITEM HOST_C ${HOST}/hle_movie_avc.c)
list(APPEND HOST_C ${HOST}/plat/plat_android.c ${HOST}/plat/movie_avc_android.c ${HOST}/plat/front_android.c)
file(GLOB HOST_ANDROID_C CONFIGURE_DEPENDS ${HOST}/android/*.c)
list(APPEND HOST_C ${HOST_ANDROID_C})
# Lossless Scaling frame generation is GPL-3.0-or-later (android/host/CMakeLists.txt): on, as the APK builds it
file(GLOB GFX_C CONFIGURE_DEPENDS ${GFX}/*.c ${GFX}/nvn/*.c ${GFX}/tex/*.c ${GFX}/vk_android/*.c ${GFX}/vk_android/lsfg/*.c)
# The stand-ins for the NDK
file(GLOB SHIM_C CONFIGURE_DEPENDS ${SHIM}/*.c)

file(GLOB_RECURSE VPX_C CONFIGURE_DEPENDS ${TP}/libvpx/*.c)
add_library(vpx STATIC ${VPX_C})
target_include_directories(vpx PRIVATE ${TP}/libvpx ${TP}/libvpx/config)
target_compile_options(vpx PRIVATE -O2 -w -fPIC)
add_library(zstddec STATIC ${TP}/zstd/zstddeclib.c)
target_compile_options(zstddec PRIVATE -O2 -w -fvisibility=hidden -fPIC)

set(GAME_H ${GEN}/${GAME}/game_profile.h)
add_custom_command(OUTPUT ${GAME_H}
  COMMAND ${Python3_EXECUTABLE} ${ROOT}/dm/games/game.py header ${GAME} ${GAME_H}
  DEPENDS ${ROOT}/dm/games/${GAME}/game.tsv ${ROOT}/dm/games/game.py)

add_library(nxhost SHARED ${HOST_C} ${GFX_C} ${SHIM_C} ${ASM_OUT} ${GAME_H})
set_target_properties(nxhost PROPERTIES LINKER_LANGUAGE CXX)
# The shim's headers first, and its Bionic stand-ins in every file (shim/bionic_compat.h)
target_include_directories(nxhost BEFORE PRIVATE ${SHIM}/include ${SHIM} ${CMAKE_BINARY_DIR}/jni)   # jni: build-thor.sh fetches AOSP's jni.h there
target_include_directories(nxhost PRIVATE ${GEN}/${GAME} ${GFX}/nvn/include ${TP}/vulkan-headers/include ${TP}/libvpx ${TP}/libvpx/config
  ${TP}/stb_vorbis ${HOST})
target_compile_definitions(nxhost PRIVATE __ANDROID__=1 __ANDROID_API__=33 ASGARD_LINUX=1 _GNU_SOURCE DM_NUP_ZSTD NX_LSFG)
target_compile_options(nxhost PRIVATE -include ${SHIM}/bionic_compat.h -O1 -g -Wall -Wno-unused-function -Wno-format -fvisibility=hidden)
file(GLOB VKA_C ${GFX}/vk_android/*.c)
set_source_files_properties(${VKA_C} PROPERTIES COMPILE_OPTIONS -O2)
target_link_options(nxhost PRIVATE -Wl,-Bsymbolic -Wl,--no-undefined -Wl,--error-limit=0 -Wl,--version-script=${CMAKE_CURRENT_SOURCE_DIR}/libnxhost.map)
target_link_libraries(nxhost PRIVATE vpx zstddec SDL3 avcodec avutil m dl z pthread)

# The front end
add_executable(banana-linux ${CMAKE_CURRENT_SOURCE_DIR}/banana_linux.c)
target_include_directories(banana-linux PRIVATE ${SHIM}/include ${SHIM} ${HOST})
target_compile_options(banana-linux PRIVATE -O2 -g -Wall)
target_link_libraries(banana-linux PRIVATE nxhost SDL3 pthread)
set_target_properties(banana-linux PROPERTIES BUILD_RPATH "$ORIGIN" INSTALL_RPATH "$ORIGIN")
