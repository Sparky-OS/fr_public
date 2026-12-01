# Stereo Werkkzeug, the KDE editor. Built on what the core's build.sh made (SWZ_CORE_DIR): the core library
# and the front library with their C headers, the drawing process (swz-draw) and the partners' server (swz-mcp).
#
#   ../build.sh /path/core                       (needs Zig 0.16)
#   cmake -S editor -B /path/editor -DSWZ_CORE_DIR=/path/core
#   cmake --build /path/editor && ctest --test-dir /path/editor
#
# Licence: BSD 2-clause, see ../LICENSE.txt. The operators are Farbrausch's.
cmake_minimum_required(VERSION 3.22)
project(stereowerkkzeug VERSION 0.9 LANGUAGES CXX)

set(QT_MIN_VERSION "6.8.0")
set(KF_MIN_VERSION "6.10.0")
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(ECM ${KF_MIN_VERSION} REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)
include(FeatureSummary)

find_package(Qt6 ${QT_MIN_VERSION} REQUIRED COMPONENTS Widgets Network Svg)
find_package(SharedMimeInfo 1.3 REQUIRED)
# The 3D area: a surface of its own below the window, declared to the compositor through the edition's
# declaration library (libstereo-declare, MIT). Qt's private header gives the window's wl_surface.
find_package(Qt6 ${QT_MIN_VERSION} REQUIRED COMPONENTS GuiPrivate)
find_package(PkgConfig REQUIRED)
pkg_check_modules(StereoDeclare REQUIRED IMPORTED_TARGET stereo-declare>=1.8.0)
pkg_check_modules(WaylandClient REQUIRED IMPORTED_TARGET wayland-client)
# the viewporter's protocol file: without wayland-protocols, pkg_get_variable alone gives an empty folder and the
# build stops later at "No rule to make target '/stable/viewporter/viewporter.xml'" (row 1012)
pkg_check_modules(WaylandProtocols REQUIRED wayland-protocols)
pkg_get_variable(WAYLAND_PROTOCOLS_DIR wayland-protocols pkgdatadir)
find_program(WAYLAND_SCANNER wayland-scanner REQUIRED)
enable_language(C)
set(VIEWPORTER_XML ${WAYLAND_PROTOCOLS_DIR}/stable/viewporter/viewporter.xml)
add_custom_command(OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/wayland-viewporter-client-protocol.h ${CMAKE_CURRENT_BINARY_DIR}/wayland-viewporter-protocol.c
    COMMAND ${WAYLAND_SCANNER} client-header ${VIEWPORTER_XML} ${CMAKE_CURRENT_BINARY_DIR}/wayland-viewporter-client-protocol.h
    COMMAND ${WAYLAND_SCANNER} private-code ${VIEWPORTER_XML} ${CMAKE_CURRENT_BINARY_DIR}/wayland-viewporter-protocol.c
    DEPENDS ${VIEWPORTER_XML} VERBATIM)
# A project's stereo photograph is read by the edition's shared readers (stereo-layer, GPL-2.0-or-later): every
# packing the specifications list, one policy for every program. 1.17.4 makes the two eyes of a picture with its
# depth map the person's way for every depth layout; 1.17.5 writes a JPEG's own stereo mark into the file without
# compressing the picture again (Stereo::Picture::saveCorrection). The editor has no copy of either.
find_package(StereoLayer 1.17.5 REQUIRED)
find_package(KF6 ${KF_MIN_VERSION} REQUIRED COMPONENTS CoreAddons Config ConfigWidgets I18n KIO WidgetsAddons XmlGui)

set(SWZ_CORE_DIR "" CACHE PATH "The folder the core's build.sh wrote: libstereo_werkkzeug.a, libswz_fonts.a, libswz_front.a, their headers, swz-draw, swz-mcp, wz")
foreach(part libstereo_werkkzeug.a libswz_fonts.a libswz_front.a stereo_werkkzeug.h stereo_werkkzeug_front.h swz-draw swz-fit swz-mcp wz)
    if(NOT EXISTS "${SWZ_CORE_DIR}/${part}")
        message(FATAL_ERROR "SWZ_CORE_DIR (${SWZ_CORE_DIR}) has no ${part}: run ../build.sh first and name its output folder with -DSWZ_CORE_DIR=")
    endif()
endforeach()
add_library(swz_core STATIC IMPORTED)
set_target_properties(swz_core PROPERTIES IMPORTED_LOCATION "${SWZ_CORE_DIR}/libstereo_werkkzeug.a" INTERFACE_INCLUDE_DIRECTORIES "${SWZ_CORE_DIR}")
# FreeType, HarfBuzz and the edition's Text renderer, compiled by the core's build for the core (the same
# sources for every target, so that a text draws the same bytes everywhere); the core's library asks for them
add_library(swz_fonts STATIC IMPORTED)
set_target_properties(swz_fonts PROPERTIES IMPORTED_LOCATION "${SWZ_CORE_DIR}/libswz_fonts.a")
add_library(swz_front STATIC IMPORTED)
set_target_properties(swz_front PROPERTIES IMPORTED_LOCATION "${SWZ_CORE_DIR}/libswz_front.a" INTERFACE_INCLUDE_DIRECTORIES "${SWZ_CORE_DIR}")

configure_file(src/config-stereowerkkzeug.h.in config-stereowerkkzeug.h @ONLY)

# everything but main(), so that the proofs drive the same window the person gets
add_library(swzeditor STATIC
    src/compareview.cpp
    src/core.cpp
    src/document.cpp
    src/drawing.cpp
    src/fitoptions.cpp
    src/fitrun.cpp
    src/fittool.cpp
    src/fonts.cpp
    src/glyphbrowser.cpp
    src/journalview.cpp
    src/mainwindow.cpp
    src/mainwindow_stereo.cpp
    src/photograph.cpp
    src/stereoarea.cpp
    src/stereopanel.cpp
    ${CMAKE_CURRENT_BINARY_DIR}/wayland-viewporter-protocol.c
    ${CMAKE_CURRENT_BINARY_DIR}/wayland-viewporter-client-protocol.h
    src/oppalette.cpp
    src/pagecanvas.cpp
    src/parampanel.cpp
    src/partnershub.cpp
    src/pictureview.cpp
    src/preview.cpp
    src/settingsdialog.cpp
)
# The small starting projects are kept as text a person can read and change (examples/*.txt); the core's own
# command packs each into the project file the editor opens. They travel inside the program, with its icon.
set(SWZ_EXAMPLES noise-surface brick-wall metal-plate)
set(example_files)
foreach(example ${SWZ_EXAMPLES})
    add_custom_command(OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/examples/${example}.k
        COMMAND ${CMAKE_COMMAND} -E make_directory ${CMAKE_CURRENT_BINARY_DIR}/examples
        COMMAND ${SWZ_CORE_DIR}/wz pack ${CMAKE_CURRENT_SOURCE_DIR}/examples/${example}.txt ${CMAKE_CURRENT_BINARY_DIR}/examples/${example}.k
        DEPENDS examples/${example}.txt ${SWZ_CORE_DIR}/wz VERBATIM)
    list(APPEND example_files ${CMAKE_CURRENT_BINARY_DIR}/examples/${example}.k)
endforeach()
qt_add_resources(swzeditor "swzeditor_examples" PREFIX "/stereowerkkzeug/examples" BASE ${CMAKE_CURRENT_BINARY_DIR}/examples FILES ${example_files})
qt_add_resources(swzeditor "swzeditor_icon" PREFIX "/stereowerkkzeug" BASE data FILES data/stereowerkkzeug.svg)
# the menu file travels inside the program, so that the window is whole wherever it is started from
qt_add_resources(swzeditor "swzeditor_ui" PREFIX "/kxmlgui5/stereowerkkzeug" BASE src FILES src/stereowerkkzeugui.rc)
target_include_directories(swzeditor PUBLIC src ${CMAKE_CURRENT_BINARY_DIR})
target_compile_definitions(swzeditor PUBLIC TRANSLATION_DOMAIN="stereowerkkzeug")
target_link_libraries(swzeditor PUBLIC
    Qt6::Widgets Qt6::Network Qt6::Svg
    KF6::CoreAddons KF6::ConfigCore KF6::ConfigGui KF6::ConfigWidgets KF6::I18n KF6::KIOCore KF6::WidgetsAddons KF6::XmlGui
    Qt6::GuiPrivate PkgConfig::StereoDeclare PkgConfig::WaylandClient Stereo::Layer
    swz_front swz_core swz_fonts)

# libcpp-abort.cpp goes into each program itself: the core's archive asks for it after the editor's own archive was read
add_executable(stereowerkkzeug src/main.cpp src/libcpp-abort.cpp)
target_link_libraries(stereowerkkzeug PRIVATE swzeditor)

install(TARGETS stereowerkkzeug ${KDE_INSTALL_TARGETS_DEFAULT_ARGS})
install(FILES data/org.sparkylinux.sparkystereo.werkkzeug.desktop DESTINATION ${KDE_INSTALL_APPDIR})
install(FILES data/org.sparkylinux.sparkystereo.werkkzeug.metainfo.xml DESTINATION ${KDE_INSTALL_METAINFODIR})
# the program's own icon, and the type of werkkzeug3's project files
install(FILES data/stereowerkkzeug.svg DESTINATION ${KDE_INSTALL_ICONDIR}/hicolor/scalable/apps)
install(FILES data/stereowerkkzeug.xml DESTINATION ${KDE_INSTALL_MIMEDIR})
update_xdg_mimetypes(${KDE_INSTALL_MIMEDIR})
# the starting projects as the text they are kept in, for a person who wants to read one
install(FILES examples/noise-surface.txt examples/brick-wall.txt examples/metal-plate.txt DESTINATION ${KDE_INSTALL_DATADIR}/stereowerkkzeug/examples)
# the drawing process of the preview, found beside the editor's own helpers
install(PROGRAMS "${SWZ_CORE_DIR}/swz-draw" DESTINATION ${KDE_INSTALL_LIBEXECDIR}/stereowerkkzeug)
# the Fit tool's process, and the fitter it starts: the fitter (swz-p2p) is built apart by ../fitter/pixels/build.sh,
# which needs FreeType's and HarfBuzz's sources; name its program with -DSWZ_FITTER=. Without it the editor is
# built whole and the Fit tool says that the fitter is not installed.
install(PROGRAMS "${SWZ_CORE_DIR}/swz-fit" DESTINATION ${KDE_INSTALL_LIBEXECDIR}/stereowerkkzeug)
set(SWZ_FITTER "" CACHE FILEPATH "The fitter program that ../fitter/pixels/build.sh made (p2p); installed as swz-p2p beside swz-fit")
if(SWZ_FITTER)
    if(NOT EXISTS "${SWZ_FITTER}")
        message(FATAL_ERROR "SWZ_FITTER (${SWZ_FITTER}) is not there")
    endif()
    install(PROGRAMS "${SWZ_FITTER}" DESTINATION ${KDE_INSTALL_LIBEXECDIR}/stereowerkkzeug RENAME swz-p2p)
endif()
# the partners' server an assistant starts, and the core's command
install(PROGRAMS "${SWZ_CORE_DIR}/swz-mcp" "${SWZ_CORE_DIR}/wz" DESTINATION ${KDE_INSTALL_BINDIR})
# the three programs' manual pages, in English: wz writes them from the table that also says their help in the
# person's language (src/help.zig)
set(SWZ_MANPAGES "")
foreach(page wz swz-mcp stereowerkkzeug)
    add_custom_command(OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/${page}.1
        COMMAND sh -c "\"$0\" help --manual \"$1\" > \"$2\"" ${SWZ_CORE_DIR}/wz ${page} ${CMAKE_CURRENT_BINARY_DIR}/${page}.1
        DEPENDS ${SWZ_CORE_DIR}/wz VERBATIM)
    list(APPEND SWZ_MANPAGES ${CMAKE_CURRENT_BINARY_DIR}/${page}.1)
endforeach()
add_custom_target(manpages ALL DEPENDS ${SWZ_MANPAGES})
install(FILES ${SWZ_MANPAGES} DESTINATION ${KDE_INSTALL_MANDIR}/man1)
install(FILES ../LICENSE.txt ../maths/musl/COPYRIGHT DESTINATION ${KDE_INSTALL_DATADIR}/stereowerkkzeug/licences)
# the licences of the libraries the Text operator draws through, compiled into the core: FreeType (the FreeType
# License), HarfBuzz, SheenBidi, plutovg, plutosvg, libpng, zlib and Brotli; the core's build put them there
install(DIRECTORY "${SWZ_CORE_DIR}/licences/" DESTINATION ${KDE_INSTALL_DATADIR}/stereowerkkzeug/licences)

ki18n_install(po)

# the drawing process beside the editor in the build tree, where the editor looks first
add_custom_command(TARGET stereowerkkzeug POST_BUILD COMMAND ${CMAKE_COMMAND} -E copy_if_different "${SWZ_CORE_DIR}/swz-draw" "$<TARGET_FILE_DIR:stereowerkkzeug>/swz-draw")
add_custom_command(TARGET stereowerkkzeug POST_BUILD COMMAND ${CMAKE_COMMAND} -E copy_if_different "${SWZ_CORE_DIR}/swz-fit" "$<TARGET_FILE_DIR:stereowerkkzeug>/swz-fit")
if(SWZ_FITTER)
    add_custom_command(TARGET stereowerkkzeug POST_BUILD COMMAND ${CMAKE_COMMAND} -E copy_if_different "${SWZ_FITTER}" "$<TARGET_FILE_DIR:stereowerkkzeug>/swz-p2p")
endif()

include(CTest)
if(BUILD_TESTING)
    add_subdirectory(tests)
endif()

feature_summary(WHAT ALL INCLUDE_QUIET_PACKAGES FATAL_ON_MISSING_REQUIRED_PACKAGES)
