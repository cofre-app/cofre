cmake_minimum_required(VERSION 3.14)
project(bridge LANGUAGES CXX)

# The program the browser starts to reach Cofre (see main.cpp).
add_executable(cofre_bridge WIN32 "main.cpp" "bridge.rc")
apply_standard_settings(cofre_bridge)
target_compile_definitions(cofre_bridge PRIVATE "NOMINMAX")
target_link_libraries(cofre_bridge PRIVATE "advapi32.lib")
