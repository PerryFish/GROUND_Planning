cmake_minimum_required(VERSION 3.8)
project(sophus_compat)

find_package(ament_cmake REQUIRED)
find_package(Eigen3 REQUIRED)

add_library(Sophus INTERFACE)
add_library(Sophus::Sophus ALIAS Sophus)
target_include_directories(Sophus INTERFACE
  $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
  $<INSTALL_INTERFACE:include>
  ${EIGEN3_INCLUDE_DIR}
)

install(DIRECTORY include/
  DESTINATION include
)

install(TARGETS Sophus
  EXPORT SophusTargets
)

install(EXPORT SophusTargets
  NAMESPACE Sophus::
  DESTINATION share/Sophus/cmake
)

include(CMakePackageConfigHelpers)
write_basic_package_version_file(
  "${CMAKE_CURRENT_BINARY_DIR}/SophusConfigVersion.cmake"
  VERSION 0.0.1
  COMPATIBILITY AnyNewerVersion
)

configure_package_config_file(
  "${CMAKE_CURRENT_SOURCE_DIR}/cmake/SophusConfig.cmake.in"
  "${CMAKE_CURRENT_BINARY_DIR}/SophusConfig.cmake"
  INSTALL_DESTINATION share/Sophus/cmake
)

install(FILES
  "${CMAKE_CURRENT_BINARY_DIR}/SophusConfig.cmake"
  "${CMAKE_CURRENT_BINARY_DIR}/SophusConfigVersion.cmake"
  DESTINATION share/Sophus/cmake
)

ament_package()
