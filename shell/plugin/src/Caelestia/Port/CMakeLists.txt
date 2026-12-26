find_package(KF6Config REQUIRED)

qml_module(caelestia-port
    URI Caelestia.Port
    SOURCES
        desktopport.cpp
        desktopport.hpp
        effectsbackend.cpp
        effectsbackend.hpp
        monitorsbackend.cpp
        monitorsbackend.hpp
        monitorsport.cpp
        monitorsport.hpp
        windowsbackend.cpp
        windowsbackend.hpp
        windowsport.cpp
        windowsport.hpp
        workspacesbackend.cpp
        workspacesbackend.hpp
        workspacesport.cpp
        workspacesport.hpp
    LIBRARIES
        Qt::DBus
        Qt::Gui
        KF6::ConfigCore
        caelestia-services
)

target_include_directories(caelestia-port PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/../Services")

if(CAELESTIA_BUILD_PORT_TESTS)
    qt_add_executable(caelestia-port-test ../../../tests/port-test.cpp)
    target_include_directories(caelestia-port-test PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}")
    target_link_libraries(caelestia-port-test PRIVATE caelestia-port KF6::ConfigCore Qt6::Qml Qt6::Test caelestia-cxx-flags)
    add_test(NAME desktop-port COMMAND caelestia-port-test)
    set_tests_properties(desktop-port PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
endif()
