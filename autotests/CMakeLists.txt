# SPDX-FileCopyrightText: 2026 Nicolas Fella <nicolas.fella@gmx.de>
# SPDX-License-Identifier: BSD-2-Clause

find_package(Qt6 ${QT_MIN_VERSION} CONFIG REQUIRED COMPONENTS QuickTest Test)

include(ECMAddTests)

add_test(
    NAME batteryutils_test
    COMMAND $<TARGET_FILE:${QT_CMAKE_EXPORT_NAMESPACE}::qmltestrunner> -import ${CMAKE_BINARY_DIR}/bin -input ${CMAKE_CURRENT_SOURCE_DIR}/tst_batteryutils.qml
)
set_tests_properties(batteryutils_test PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;LANGUAGE=en_US")

# kcmshell6 < 6.27.0 doesn't know the --smoke-test param, so skip this test for
# now.
# TODO: Drop this when KF6_MIN_VERSION >= 6.27.0
if(KF6KCMUtils_VERSION VERSION_GREATER_EQUAL "6.27.0")
    add_test(NAME kcm_smoketest COMMAND kcmshell6 --smoke-test kcm_bluetooth)
    set_tests_properties(kcm_smoketest PROPERTIES
        ENVIRONMENT_MODIFICATION QT_PLUGIN_PATH=path_list_prepend:${CMAKE_BINARY_DIR}/bin
    )
endif()

ecm_add_test(devicemonitortest.cpp
    TEST_NAME devicemonitortest
    LINK_LIBRARIES
        Qt::DBus
        Qt::Test
        KF6::BluezQt
        KF6::ConfigCore
        KF6::CoreAddons
        KF6::DBusAddons
)
target_compile_definitions(devicemonitortest PRIVATE KDED_PLUGIN_PATH="$<TARGET_FILE:kded_bluedevil>")
add_dependencies(devicemonitortest kded_bluedevil)
