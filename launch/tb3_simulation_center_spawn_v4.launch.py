# Copyright (c) 2018 Intel Corporation
#
# Licensed under the Apache License, Version 2.0

"""Local Nav2 TB3 simulation launch with center spawn defaults.

This is a project-local copy of the Humble nav2_bringup
tb3_simulation_launch.py structure. The only behavioral changes are:

- spawn defaults are robot_x=1.0, robot_y=1.0, robot_z=0.01, robot_yaw=0.0
- use_rviz defaults to False so RViz is launched separately by host scripts
- headless defaults to False so Gazebo GUI is visible

The system launch in /opt/ros/humble is not modified.
"""

import os

from ament_index_python.packages import get_package_share_directory

from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument, ExecuteProcess, IncludeLaunchDescription
from launch.conditions import IfCondition
from launch.launch_description_sources import PythonLaunchDescriptionSource
from launch.substitutions import LaunchConfiguration, PythonExpression
from launch_ros.actions import Node


def env_default(name, fallback):
    return os.environ.get(name, fallback)


def generate_launch_description():
    bringup_dir = get_package_share_directory('nav2_bringup')
    launch_dir = os.path.join(bringup_dir, 'launch')

    slam = LaunchConfiguration('slam')
    namespace = LaunchConfiguration('namespace')
    use_namespace = LaunchConfiguration('use_namespace')
    map_yaml_file = LaunchConfiguration('map')
    use_sim_time = LaunchConfiguration('use_sim_time')
    params_file = LaunchConfiguration('params_file')
    slam_params_file = LaunchConfiguration('slam_params_file')
    autostart = LaunchConfiguration('autostart')
    use_composition = LaunchConfiguration('use_composition')
    use_respawn = LaunchConfiguration('use_respawn')
    rviz_config_file = LaunchConfiguration('rviz_config_file')
    use_simulator = LaunchConfiguration('use_simulator')
    use_robot_state_pub = LaunchConfiguration('use_robot_state_pub')
    use_rviz = LaunchConfiguration('use_rviz')
    headless = LaunchConfiguration('headless')
    world = LaunchConfiguration('world')

    robot_x = LaunchConfiguration('robot_x')
    robot_y = LaunchConfiguration('robot_y')
    robot_z = LaunchConfiguration('robot_z')
    robot_yaw = LaunchConfiguration('robot_yaw')
    robot_name = LaunchConfiguration('robot_name')
    robot_sdf = LaunchConfiguration('robot_sdf')

    remappings = [('/tf', 'tf'), ('/tf_static', 'tf_static')]

    declare_namespace_cmd = DeclareLaunchArgument(
        'namespace', default_value='', description='Top-level namespace')
    declare_use_namespace_cmd = DeclareLaunchArgument(
        'use_namespace', default_value='false',
        description='Whether to apply a namespace to the navigation stack')
    declare_slam_cmd = DeclareLaunchArgument(
        'slam', default_value='False', description='Whether run a SLAM')
    declare_map_yaml_cmd = DeclareLaunchArgument(
        'map',
        default_value=os.path.join(bringup_dir, 'maps', 'turtlebot3_world.yaml'),
        description='Full path to map file to load')
    declare_use_sim_time_cmd = DeclareLaunchArgument(
        'use_sim_time', default_value='true',
        description='Use simulation clock if true')
    declare_params_file_cmd = DeclareLaunchArgument(
        'params_file',
        default_value=os.path.join(bringup_dir, 'params', 'nav2_params.yaml'),
        description='Full path to the ROS2 parameters file')
    declare_slam_params_file_cmd = DeclareLaunchArgument(
        'slam_params_file',
        default_value=os.path.join(
            get_package_share_directory('slam_toolbox'),
            'config',
            'mapper_params_online_sync.yaml'),
        description='Full path to the SLAM Toolbox parameters file')
    declare_autostart_cmd = DeclareLaunchArgument(
        'autostart', default_value='true',
        description='Automatically startup the nav2 stack')
    declare_use_composition_cmd = DeclareLaunchArgument(
        'use_composition', default_value='True',
        description='Whether to use composed bringup')
    declare_use_respawn_cmd = DeclareLaunchArgument(
        'use_respawn', default_value='False',
        description='Whether to respawn if a node crashes')
    declare_rviz_config_file_cmd = DeclareLaunchArgument(
        'rviz_config_file',
        default_value=os.path.join(bringup_dir, 'rviz', 'nav2_default_view.rviz'),
        description='Full path to the RViz config file')
    declare_use_simulator_cmd = DeclareLaunchArgument(
        'use_simulator', default_value='True',
        description='Whether to start the simulator')
    declare_use_robot_state_pub_cmd = DeclareLaunchArgument(
        'use_robot_state_pub', default_value='True',
        description='Whether to start robot_state_publisher')
    declare_use_rviz_cmd = DeclareLaunchArgument(
        'use_rviz', default_value='False',
        description='Whether to start RViz from this core launch')
    declare_simulator_cmd = DeclareLaunchArgument(
        'headless', default_value='False',
        description='Whether to skip gzclient')
    declare_world_cmd = DeclareLaunchArgument(
        'world',
        default_value=os.path.join(bringup_dir, 'worlds', 'world_only.model'),
        description='Full path to world model file')
    declare_robot_name_cmd = DeclareLaunchArgument(
        'robot_name', default_value='turtlebot3_waffle',
        description='Name of the robot')
    declare_robot_sdf_cmd = DeclareLaunchArgument(
        'robot_sdf',
        default_value=os.path.join(bringup_dir, 'worlds', 'waffle.model'),
        description='Full path to robot SDF')
    declare_robot_x_cmd = DeclareLaunchArgument(
        'robot_x', default_value=env_default('GROUND_EXPLORE_ROBOT_X', '1.0'),
        description='Robot spawn X position')
    declare_robot_y_cmd = DeclareLaunchArgument(
        'robot_y', default_value=env_default('GROUND_EXPLORE_ROBOT_Y', '1.0'),
        description='Robot spawn Y position')
    declare_robot_z_cmd = DeclareLaunchArgument(
        'robot_z', default_value=env_default('GROUND_EXPLORE_ROBOT_Z', '0.01'),
        description='Robot spawn Z position')
    declare_robot_yaw_cmd = DeclareLaunchArgument(
        'robot_yaw', default_value=env_default('GROUND_EXPLORE_ROBOT_YAW', '0.0'),
        description='Robot spawn yaw')

    start_gazebo_server_cmd = ExecuteProcess(
        condition=IfCondition(use_simulator),
        cmd=['gzserver', '-s', 'libgazebo_ros_init.so',
             '-s', 'libgazebo_ros_factory.so', world],
        cwd=[launch_dir], output='screen')

    start_gazebo_client_cmd = ExecuteProcess(
        condition=IfCondition(PythonExpression(
            [use_simulator, ' and not ', headless])),
        cmd=['gzclient'], cwd=[launch_dir], output='screen')

    urdf = os.path.join(bringup_dir, 'urdf', 'turtlebot3_waffle.urdf')
    with open(urdf, 'r', encoding='utf-8') as infp:
        robot_description = infp.read()

    start_robot_state_publisher_cmd = Node(
        condition=IfCondition(use_robot_state_pub),
        package='robot_state_publisher',
        executable='robot_state_publisher',
        name='robot_state_publisher',
        namespace=namespace,
        output='screen',
        parameters=[{'use_sim_time': use_sim_time,
                     'robot_description': robot_description}],
        remappings=remappings)

    start_gazebo_spawner_cmd = Node(
        package='gazebo_ros',
        executable='spawn_entity.py',
        output='screen',
        arguments=[
            '-entity', robot_name,
            '-file', robot_sdf,
            '-robot_namespace', namespace,
            '-x', robot_x, '-y', robot_y, '-z', robot_z,
            '-R', '0.00', '-P', '0.00', '-Y', robot_yaw])

    rviz_cmd = IncludeLaunchDescription(
        PythonLaunchDescriptionSource(os.path.join(launch_dir, 'rviz_launch.py')),
        condition=IfCondition(use_rviz),
        launch_arguments={'namespace': namespace,
                          'use_namespace': use_namespace,
                          'rviz_config': rviz_config_file}.items())

    bringup_cmd = IncludeLaunchDescription(
        PythonLaunchDescriptionSource(os.path.join(launch_dir, 'bringup_launch.py')),
        launch_arguments={'namespace': namespace,
                          'use_namespace': use_namespace,
                          'slam': slam,
                          'map': map_yaml_file,
                          'use_sim_time': use_sim_time,
                          'params_file': params_file,
                          'slam_params_file': slam_params_file,
                          'autostart': autostart,
                          'use_composition': use_composition,
                          'use_respawn': use_respawn}.items())

    ld = LaunchDescription()
    for action in [
        declare_namespace_cmd,
        declare_use_namespace_cmd,
        declare_slam_cmd,
        declare_map_yaml_cmd,
        declare_use_sim_time_cmd,
        declare_params_file_cmd,
        declare_slam_params_file_cmd,
        declare_autostart_cmd,
        declare_use_composition_cmd,
        declare_rviz_config_file_cmd,
        declare_use_simulator_cmd,
        declare_use_robot_state_pub_cmd,
        declare_use_rviz_cmd,
        declare_simulator_cmd,
        declare_world_cmd,
        declare_robot_name_cmd,
        declare_robot_sdf_cmd,
        declare_use_respawn_cmd,
        declare_robot_x_cmd,
        declare_robot_y_cmd,
        declare_robot_z_cmd,
        declare_robot_yaw_cmd,
        start_gazebo_server_cmd,
        start_gazebo_client_cmd,
        start_gazebo_spawner_cmd,
        start_robot_state_publisher_cmd,
        rviz_cmd,
        bringup_cmd,
    ]:
        ld.add_action(action)

    return ld
