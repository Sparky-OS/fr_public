find_package(Qt6 ${QT_MIN_VERSION} REQUIRED COMPONENTS Test DBus)

# the window's proof: opens kkrieger.k, changes, undoes, saves, and lets a partner work under each way
# real input for the proof: KWin's fake input protocol, as the edition's proof rig speaks it
add_custom_command(OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/fake-input-client-protocol.h ${CMAKE_CURRENT_BINARY_DIR}/fake-input-protocol.c
    COMMAND ${WAYLAND_SCANNER} client-header ${CMAKE_CURRENT_SOURCE_DIR}/fake-input.xml ${CMAKE_CURRENT_BINARY_DIR}/fake-input-client-protocol.h
    COMMAND ${WAYLAND_SCANNER} private-code ${CMAKE_CURRENT_SOURCE_DIR}/fake-input.xml ${CMAKE_CURRENT_BINARY_DIR}/fake-input-protocol.c
    DEPENDS fake-input.xml VERBATIM)

add_executable(editor-proof editor-proof.cpp realinput.cpp ${CMAKE_CURRENT_BINARY_DIR}/fake-input-protocol.c ${CMAKE_CURRENT_BINARY_DIR}/fake-input-client-protocol.h ../src/libcpp-abort.cpp)
target_include_directories(editor-proof PRIVATE ${CMAKE_CURRENT_BINARY_DIR})
target_link_libraries(editor-proof PRIVATE swzeditor Qt6::Test Qt6::DBus PkgConfig::WaylandClient)
target_compile_definitions(editor-proof PRIVATE SWZ_FIXTURES="${CMAKE_CURRENT_SOURCE_DIR}/fixtures" SWZ_REFERENCE_TABLE="${CMAKE_SOURCE_DIR}/../tests/reference/kkrieger-854.tsv")
add_custom_command(TARGET editor-proof POST_BUILD COMMAND ${CMAKE_COMMAND} -E copy_if_different "${SWZ_CORE_DIR}/swz-draw" "$<TARGET_FILE_DIR:editor-proof>/swz-draw")
add_custom_command(TARGET editor-proof POST_BUILD COMMAND ${CMAKE_COMMAND} -E copy_if_different "${SWZ_CORE_DIR}/swz-fit" "$<TARGET_FILE_DIR:editor-proof>/swz-fit")

# the editor's catalogue is the one the built core prints
add_test(NAME catalogue-current COMMAND ${CMAKE_COMMAND} -DWZ=${SWZ_CORE_DIR}/wz -DCATALOGUE=${CMAKE_SOURCE_DIR}/po/core-catalogue.tsv -DINC=${CMAKE_SOURCE_DIR}/src/coremessages.inc
    -DGEN=${CMAKE_SOURCE_DIR}/tools/gen-coremessages.py -DOUT=${CMAKE_CURRENT_BINARY_DIR} -P ${CMAKE_CURRENT_SOURCE_DIR}/catalogue-current.cmake)

# the ten languages: every catalogue whole, well formed, each sentence's places kept
add_test(NAME catalogues COMMAND sh ${CMAKE_CURRENT_SOURCE_DIR}/po-check.sh ${CMAKE_SOURCE_DIR})
