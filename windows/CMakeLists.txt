cmake_minimum_required(VERSION 3.24)
project(BlocFugeur3D LANGUAGES C)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)

# Le cœur est le blocfugeur.dll déjà produit. Ce client ne recompile pas les .c.
set(BF_DLL "${CMAKE_CURRENT_SOURCE_DIR}/../core/build/blocfugeur.dll")
if(NOT EXISTS "${BF_DLL}")
    message(FATAL_ERROR "blocfugeur.dll absent (${BF_DLL}). Compiler d'abord : make -C core shared CC=x86_64-w64-mingw32-gcc")
endif()

find_program(BF_OBJDUMP NAMES x86_64-w64-mingw32-objdump objdump REQUIRED)
find_program(BF_DLLTOOL NAMES x86_64-w64-mingw32-dlltool dlltool REQUIRED)

set(BF_DEF "${CMAKE_CURRENT_BINARY_DIR}/blocfugeur.def")
set(BF_IMPLIB "${CMAKE_CURRENT_BINARY_DIR}/libblocfugeur.dll.a")

execute_process(
    COMMAND ${CMAKE_COMMAND} -E env
        BF_DLL=${BF_DLL}
        BF_DEF=${BF_DEF}
        BF_OBJDUMP=${BF_OBJDUMP}
        python3 -c "
import os, subprocess
dll, defpath, objdump = os.environ['BF_DLL'], os.environ['BF_DEF'], os.environ['BF_OBJDUMP']
text = subprocess.check_output([objdump, '-p', dll], text=True)
names, on = [], False
for line in text.splitlines():
    if '[Ordinal/Name Pointer] Table' in line:
        on = True
        continue
    if not on:
        continue
    if not line.strip():
        break
    parts = line.split()
    if len(parts) >= 2 and parts[0].startswith('['):
        names.append(parts[-1])
if not names:
    raise SystemExit('table d export vide')
with open(defpath, 'w', encoding='ascii') as f:
    f.write('LIBRARY blocfugeur.dll\\nEXPORTS\\n')
    for n in names:
        f.write(n + '\\n')
print(len(names))
"
    RESULT_VARIABLE BF_DEF_RC
    OUTPUT_VARIABLE BF_EXPORT_COUNT
    ERROR_VARIABLE BF_DEF_ERR
    COMMAND_ERROR_IS_FATAL ANY)
if(NOT BF_DEF_RC EQUAL 0)
    message(FATAL_ERROR "echec de la table d'export: ${BF_DEF_ERR}")
endif()

execute_process(
    COMMAND ${BF_DLLTOOL} -d ${BF_DEF} -l ${BF_IMPLIB} -D blocfugeur.dll -m i386:x86-64
    COMMAND_ERROR_IS_FATAL ANY)

add_library(blocfugeur SHARED IMPORTED)
set_target_properties(blocfugeur PROPERTIES
    IMPORTED_LOCATION "${BF_DLL}"
    IMPORTED_IMPLIB "${BF_IMPLIB}")

add_executable(BlocFugeur3D WIN32
    src/main.c
    src/renderer_d3d11.c
    src/hud.c
    src/audio_win.c
    src/audio_dev_win.c
    src/pad_win.c
    src/paths_win.c
    src/font_win.c
    src/music_file_win.c
    src/voice_win.c
    src/creatif_win.c
    src/speech_qc_win.c
    src/secret_win.c
    src/intro_win.c
    src/wav_pcm.c
    src/sfx_win.c
    creatif/bf_commentateur.c
    creatif/bf_succes.c
    creatif/bf_creatif.c
    creatif/textes_qc.c)

target_include_directories(BlocFugeur3D PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/../core/include
    ${CMAKE_CURRENT_SOURCE_DIR}/src
    ${CMAKE_CURRENT_SOURCE_DIR}/creatif)

if(NOT MSVC)
    set_source_files_properties(src/font_win.c src/intro_win.c PROPERTIES COMPILE_FLAGS "-Wno-unused-function")
endif()

if(MSVC)
    target_compile_options(BlocFugeur3D PRIVATE /W3 /utf-8 /DUNICODE /D_UNICODE)
    target_compile_definitions(BlocFugeur3D PRIVATE _CRT_SECURE_NO_WARNINGS)
else()
    target_compile_options(BlocFugeur3D PRIVATE -Wall -Wextra -Werror)
    target_link_options(BlocFugeur3D PRIVATE -municode -static-libgcc)
endif()

# XAudio2 et XInput sont chargés par LoadLibrary : pas d'import xaudio2_8 / xinput1_4.
# Media Foundation et SAPI : DLL système Windows, chargées pour musique fichiers et voix.
target_link_libraries(BlocFugeur3D PRIVATE
    blocfugeur d3d11 dxgi d3dcompiler gdi32 user32 ole32
    mfplat mfreadwrite mfuuid sapi winmm uuid)

set_target_properties(BlocFugeur3D PROPERTIES
    RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin")

# Windows charge blocfugeur.dll à côté de l'exécutable. Copie du DLL existant.
add_custom_command(TARGET BlocFugeur3D POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
        "${BF_DLL}"
        "$<TARGET_FILE_DIR:BlocFugeur3D>"
    COMMAND ${CMAKE_COMMAND} -E make_directory
        "$<TARGET_FILE_DIR:BlocFugeur3D>/fonts"
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
        "${CMAKE_CURRENT_SOURCE_DIR}/fonts/LiberationSans-Regular.ttf"
        "$<TARGET_FILE_DIR:BlocFugeur3D>/LiberationSans-Regular.ttf"
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
        "${CMAKE_CURRENT_SOURCE_DIR}/fonts/LiberationSans-Bold.ttf"
        "$<TARGET_FILE_DIR:BlocFugeur3D>/LiberationSans-Bold.ttf"
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
        "${CMAKE_CURRENT_SOURCE_DIR}/fonts/LiberationSans-Regular.ttf"
        "$<TARGET_FILE_DIR:BlocFugeur3D>/fonts/LiberationSans-Regular.ttf"
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
        "${CMAKE_CURRENT_SOURCE_DIR}/fonts/LiberationSans-Bold.ttf"
        "$<TARGET_FILE_DIR:BlocFugeur3D>/fonts/LiberationSans-Bold.ttf"
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
        "${CMAKE_CURRENT_SOURCE_DIR}/fonts/LICENSE-Liberation.txt"
        "$<TARGET_FILE_DIR:BlocFugeur3D>/LICENSE-Liberation.txt"
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
        "${CMAKE_CURRENT_SOURCE_DIR}/fonts/OFL.txt"
        "$<TARGET_FILE_DIR:BlocFugeur3D>/fonts/OFL.txt"
    COMMAND ${CMAKE_COMMAND} -E make_directory
        "$<TARGET_FILE_DIR:BlocFugeur3D>/sounds"
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
        "${CMAKE_CURRENT_SOURCE_DIR}/../macos/sounds/intro-guitar-note.wav"
        "$<TARGET_FILE_DIR:BlocFugeur3D>/sounds/intro-guitar-note.wav"
    COMMAND ${CMAKE_COMMAND} -E make_directory
        "$<TARGET_FILE_DIR:BlocFugeur3D>/assets/audio/sfx/commun"
    COMMAND ${CMAKE_COMMAND} -E make_directory
        "$<TARGET_FILE_DIR:BlocFugeur3D>/assets/audio/sfx/blocs"
    COMMAND ${CMAKE_COMMAND} -E make_directory
        "$<TARGET_FILE_DIR:BlocFugeur3D>/voices"
    COMMAND ${CMAKE_COMMAND} -E copy_directory
        "${CMAKE_CURRENT_SOURCE_DIR}/../assets/audio/sfx"
        "$<TARGET_FILE_DIR:BlocFugeur3D>/assets/audio/sfx"
    COMMAND ${CMAKE_COMMAND} -E copy_directory
        "${CMAKE_CURRENT_SOURCE_DIR}/../macos/voices"
        "$<TARGET_FILE_DIR:BlocFugeur3D>/voices"
    VERBATIM)

# Musique fichier à côté de l'exe : music/ et music-v4/, sous-dossiers conservés.
# Défaut strict. Développement : BF_ALLOW_MISSING_MUSIC=1 ou -DBF_ALLOW_MISSING_MUSIC=ON.
if(NOT DEFINED BF_ALLOW_MISSING_MUSIC)
    if(DEFINED ENV{BF_ALLOW_MISSING_MUSIC} AND NOT "$ENV{BF_ALLOW_MISSING_MUSIC}" STREQUAL "" AND NOT "$ENV{BF_ALLOW_MISSING_MUSIC}" STREQUAL "0")
        set(BF_ALLOW_MISSING_MUSIC ON)
    else()
        set(BF_ALLOW_MISSING_MUSIC OFF)
    endif()
endif()
set(BF_MUSIC_COPY_ARGS "")
if(BF_ALLOW_MISSING_MUSIC)
    set(BF_MUSIC_COPY_ARGS --allow-missing-music)
endif()
add_custom_command(TARGET BlocFugeur3D POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E env
        BF_ROOT=${CMAKE_CURRENT_SOURCE_DIR}/..
        BF_DEST=$<TARGET_FILE_DIR:BlocFugeur3D>
        python3 ${CMAKE_CURRENT_SOURCE_DIR}/copy_music_win.py ${BF_MUSIC_COPY_ARGS}
    VERBATIM)

string(STRIP "${BF_EXPORT_COUNT}" BF_EXPORT_COUNT)
message(STATUS "Bloc Fugère 3D : client lie ${BF_EXPORT_COUNT} exports, sans reconstruire la DLL")
