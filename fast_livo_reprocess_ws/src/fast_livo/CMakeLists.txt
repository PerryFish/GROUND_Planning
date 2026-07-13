cmake_minimum_required(VERSION 3.10)
project(fast_livo)

set(CMAKE_BUILD_TYPE "Release")
message(STATUS "Build Type: ${CMAKE_BUILD_TYPE}")

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -pthread -fexceptions")
set(CMAKE_CXX_FLAGS_DEBUG "${CMAKE_CXX_FLAGS_DEBUG} -O0 -g")

message(STATUS "Current CPU architecture: ${CMAKE_SYSTEM_PROCESSOR}")
if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(arm|aarch64|ARM|AARCH64)")
  if(CMAKE_SYSTEM_PROCESSOR MATCHES "aarch64")
    set(CMAKE_CXX_FLAGS_RELEASE "${CMAKE_CXX_FLAGS_RELEASE} -O3 -mcpu=native -mtune=native -ffast-math")
  else()
    set(CMAKE_CXX_FLAGS_RELEASE "${CMAKE_CXX_FLAGS_RELEASE} -O3 -mcpu=native -mtune=native -mfpu=neon -ffast-math")
  endif()
  add_definitions(-DARM_ARCH)
else()
  set(CMAKE_CXX_FLAGS_RELEASE "${CMAKE_CXX_FLAGS_RELEASE} -O3 -march=native -mtune=native -funroll-loops")
  add_definitions(-DX86_ARCH)
endif()

add_definitions(-DROOT_DIR=\"${CMAKE_CURRENT_SOURCE_DIR}/\")

include(ProcessorCount)
ProcessorCount(N)
if(N GREATER 4)
  math(EXPR PROC_NUM "4")
  add_definitions(-DMP_EN -DMP_PROC_NUM=${PROC_NUM})
elseif(N GREATER 1)
  math(EXPR PROC_NUM "${N}")
  add_definitions(-DMP_EN -DMP_PROC_NUM=${PROC_NUM})
else()
  add_definitions(-DMP_PROC_NUM=1)
endif()

find_package(OpenMP QUIET)
if(OpenMP_CXX_FOUND)
  add_compile_options(${OpenMP_CXX_FLAGS})
endif()

find_package(mimalloc QUIET)

find_package(ament_cmake REQUIRED)
find_package(rclcpp REQUIRED)
find_package(rclpy REQUIRED)
find_package(rcpputils REQUIRED)
find_package(geometry_msgs REQUIRED)
find_package(nav_msgs REQUIRED)
find_package(sensor_msgs REQUIRED)
find_package(std_msgs REQUIRED)
find_package(visualization_msgs REQUIRED)
find_package(pcl_ros REQUIRED)
find_package(pcl_conversions REQUIRED)
find_package(tf2 REQUIRED)
find_package(tf2_ros REQUIRED)
find_package(tf2_geometry_msgs REQUIRED)
find_package(message_filters REQUIRED)
find_package(eigen3_cmake_module QUIET)
find_package(Eigen3 REQUIRED)
find_package(PCL REQUIRED)
find_package(OpenCV REQUIRED)
find_package(Sophus REQUIRED)
find_package(Boost REQUIRED COMPONENTS thread)
find_package(cv_bridge REQUIRED)
find_package(image_transport REQUIRED)
find_package(vikit_common REQUIRED)
find_package(vikit_ros REQUIRED)
find_package(livox_ros_driver2 REQUIRED)

find_library(ZMQ_LIB zmq)
if(NOT ZMQ_LIB)
  message(FATAL_ERROR "libzmq not found. Please install libzmq3-dev.")
endif()

find_library(VIKIT_ROS_LIB vikit_ros
  HINTS ${vikit_ros_DIR}/../../../lib
)
if(NOT VIKIT_ROS_LIB)
  message(FATAL_ERROR "libvikit_ros not found. Please build/source vikit_ros first.")
endif()

find_library(VIKIT_COMMON_LIB vikit_common
  HINTS ${vikit_common_DIR}/../../../lib
)
if(NOT VIKIT_COMMON_LIB)
  message(FATAL_ERROR "libvikit_common not found. Please build/source vikit_common first.")
endif()

set(Sophus_TARGETS)
if(TARGET Sophus::Sophus)
  list(APPEND Sophus_TARGETS Sophus::Sophus)
endif()

include_directories(
  include
  /usr/local/include
  ${EIGEN3_INCLUDE_DIR}
  ${PCL_INCLUDE_DIRS}
  ${OpenCV_INCLUDE_DIRS}
  ${Sophus_INCLUDE_DIRS}
  ${vikit_ros_INCLUDE_DIRS}
)

link_directories(
  /usr/local/lib
)

set(ROS_DEPS
  rclcpp
  rclpy
  rcpputils
  geometry_msgs
  nav_msgs
  sensor_msgs
  std_msgs
  visualization_msgs
  pcl_ros
  pcl_conversions
  tf2
  tf2_ros
  tf2_geometry_msgs
  message_filters
  cv_bridge
  image_transport
  vikit_common
  vikit_ros
  livox_ros_driver2
)

set(CORE_LIBS
  ${PCL_LIBRARIES}
  ${OpenCV_LIBRARIES}
  ${Sophus_TARGETS}
  ${Boost_LIBRARIES}
  ${VIKIT_ROS_LIB}
  ${VIKIT_COMMON_LIB}
  g2o_core g2o_stuff g2o_types_sba g2o_types_slam3d g2o_solver_eigen
)
if(OpenMP_CXX_FOUND)
  list(APPEND CORE_LIBS OpenMP::OpenMP_CXX)
endif()

function(configure_ros2_target target_name)
  ament_target_dependencies(${target_name} ${ROS_DEPS})
  target_link_libraries(${target_name} ${ARGN})
endfunction()

add_library(vio src/vio.cpp src/frame.cpp src/visual_point.cpp)
add_library(lio src/voxel_map.cpp)
add_library(pre src/preprocess.cpp)
add_library(imu_proc src/IMU_Processing.cpp)
add_library(laser_mapping src/LIVMapper.cpp src/ESDFMapPublisher.cpp)
add_library(basic_edges src/BasicEdges.cpp)
add_library(g2o_types src/G2oTypes_Core.cpp)
add_library(gnss_optimizer src/GNSSOptimizer.cpp)
add_library(loop_closure_optimizer src/LoopClosureOptimizer.cpp)
add_library(orb_vocabulary src/ORBVocabulary.cpp)
add_library(optimizer_interface src/Optimizer_SimpleInterface.cpp)
add_library(pose_graph_optimizer src/PoseGraphOptimizer.cpp)
add_library(loop_detector src/loop_detector.cpp)
add_library(relocalization_mgr src/relocalization_manager.cpp)
add_library(scan_context_pp src/scan_context_plusplus.cpp)

foreach(lib_target
    vio lio pre imu_proc laser_mapping basic_edges g2o_types gnss_optimizer
    loop_closure_optimizer orb_vocabulary optimizer_interface pose_graph_optimizer
    loop_detector relocalization_mgr scan_context_pp)
  configure_ros2_target(${lib_target} ${CORE_LIBS})
endforeach()

target_link_libraries(loop_detector orb_vocabulary ${OpenCV_LIBRARIES})
target_link_libraries(pose_graph_optimizer
  basic_edges g2o_types gnss_optimizer loop_closure_optimizer ${CORE_LIBS})

set(FASTLIVO_COMPONENTS
  laser_mapping
  vio
  lio
  pre
  imu_proc
  basic_edges
  g2o_types
  gnss_optimizer
  loop_closure_optimizer
  orb_vocabulary
  optimizer_interface
  pose_graph_optimizer
  loop_detector
  relocalization_mgr
  scan_context_pp
)

add_executable(fastlivo_mapping src/main.cpp)
configure_ros2_target(fastlivo_mapping ${FASTLIVO_COMPONENTS} ${CORE_LIBS})

add_executable(dual_camera_system
  src/dual_camera_integration.cpp
  src/down_cam_processor.cpp
  src/foundation_client.cpp
)
configure_ros2_target(dual_camera_system ${FASTLIVO_COMPONENTS} ${CORE_LIBS} ${ZMQ_LIB})

if(EXISTS ${CMAKE_CURRENT_SOURCE_DIR}/src/down_cam_disparity_test.cpp)
  add_executable(down_cam_disparity_test
    src/down_cam_disparity_test.cpp
    src/down_cam_processor.cpp
    src/foundation_client.cpp
  )
  configure_ros2_target(down_cam_disparity_test ${FASTLIVO_COMPONENTS} ${CORE_LIBS} ${ZMQ_LIB})
endif()

if(mimalloc_FOUND)
  target_link_libraries(fastlivo_mapping mimalloc)
endif()

install(TARGETS
  fastlivo_mapping
  dual_camera_system
  DESTINATION lib/${PROJECT_NAME}
)

install(
  DIRECTORY config launch rviz_cfg
  DESTINATION share/${PROJECT_NAME}
)

ament_export_dependencies(${ROS_DEPS})
ament_package()

