add_library(liberty_game STATIC
  src/drivetrain.cpp
  src/follow_camera.cpp
  src/player_controller.cpp
  src/tire_model.cpp
  src/vehicle_controller.cpp
)

add_library(liberty::game ALIAS liberty_game)

target_include_directories(liberty_game PUBLIC
  ${CMAKE_CURRENT_SOURCE_DIR}/include
)

target_link_libraries(liberty_game PUBLIC liberty::physics)
