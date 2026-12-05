find_package(SDL3 CONFIG REQUIRED)

add_executable(liberty_sandbox main.cpp camera_stress.cpp physics_demo.cpp
                               scene_demo.cpp vehicle_demo.cpp)
target_link_libraries(liberty_sandbox PRIVATE liberty::core liberty::physics
                                                liberty::game SDL3::SDL3)
