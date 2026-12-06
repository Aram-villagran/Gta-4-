find_package(SDL3 CONFIG REQUIRED)

add_executable(liberty_sandbox main.cpp block01_demo.cpp camera_stress.cpp
                               lane_demo.cpp physics_demo.cpp scene_demo.cpp
                               signal_demo.cpp traffic_demo.cpp
                               vehicle_demo.cpp)
target_link_libraries(liberty_sandbox PRIVATE liberty::core liberty::physics
                                                liberty::game SDL3::SDL3)
