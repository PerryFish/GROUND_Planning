# Install script for directory: /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/fast_livo_reprocess_ws/src/Livox-SDK2/samples

# Set the install prefix
if(NOT DEFINED CMAKE_INSTALL_PREFIX)
  set(CMAKE_INSTALL_PREFIX "/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/fast_livo_full_pipeline_recovery/v6_p9_full_pipeline_20260710_184928/livox_sdk2_install")
endif()
string(REGEX REPLACE "/$" "" CMAKE_INSTALL_PREFIX "${CMAKE_INSTALL_PREFIX}")

# Set the install configuration name.
if(NOT DEFINED CMAKE_INSTALL_CONFIG_NAME)
  if(BUILD_TYPE)
    string(REGEX REPLACE "^[^A-Za-z0-9_]+" ""
           CMAKE_INSTALL_CONFIG_NAME "${BUILD_TYPE}")
  else()
    set(CMAKE_INSTALL_CONFIG_NAME "Release")
  endif()
  message(STATUS "Install configuration: \"${CMAKE_INSTALL_CONFIG_NAME}\"")
endif()

# Set the component getting installed.
if(NOT CMAKE_INSTALL_COMPONENT)
  if(COMPONENT)
    message(STATUS "Install component: \"${COMPONENT}\"")
    set(CMAKE_INSTALL_COMPONENT "${COMPONENT}")
  else()
    set(CMAKE_INSTALL_COMPONENT)
  endif()
endif()

# Install shared libraries without execute permission?
if(NOT DEFINED CMAKE_INSTALL_SO_NO_EXE)
  set(CMAKE_INSTALL_SO_NO_EXE "1")
endif()

# Is this installation the result of a crosscompile?
if(NOT DEFINED CMAKE_CROSSCOMPILING)
  set(CMAKE_CROSSCOMPILING "FALSE")
endif()

# Set default install directory permissions.
if(NOT DEFINED CMAKE_OBJDUMP)
  set(CMAKE_OBJDUMP "/usr/bin/objdump")
endif()

if(NOT CMAKE_INSTALL_LOCAL_ONLY)
  # Include the install script for each subdirectory.
  include("/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/fast_livo_full_pipeline_recovery/v6_p9_full_pipeline_20260710_184928/livox_sdk2_build/samples/livox_lidar_quick_start/cmake_install.cmake")
  include("/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/fast_livo_full_pipeline_recovery/v6_p9_full_pipeline_20260710_184928/livox_sdk2_build/samples/multi_lidars_upgrade/cmake_install.cmake")
  include("/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/fast_livo_full_pipeline_recovery/v6_p9_full_pipeline_20260710_184928/livox_sdk2_build/samples/logger/cmake_install.cmake")
  include("/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/fast_livo_full_pipeline_recovery/v6_p9_full_pipeline_20260710_184928/livox_sdk2_build/samples/debug_point_cloud/cmake_install.cmake")
  include("/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/fast_livo_full_pipeline_recovery/v6_p9_full_pipeline_20260710_184928/livox_sdk2_build/samples/lidar_cmd_observer/cmake_install.cmake")
  include("/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/fast_livo_full_pipeline_recovery/v6_p9_full_pipeline_20260710_184928/livox_sdk2_build/samples/livox_lidar_rmc_time_sync/cmake_install.cmake")

endif()

