from launch import LaunchDescription
from launch_ros.actions import Node


def generate_launch_description():
    return LaunchDescription(
        [
            Node(
                package="p2_synthetic_fast_livo_source",
                executable="synthetic_fast_livo_source_node",
                name="synthetic_fast_livo_source_node",
                output="screen",
                parameters=[
                    {
                        "frame_id": "camera_init",
                        "child_frame_id": "aft_mapped",
                        "publish_rate_hz": 5.0,
                        "linear_speed_mps": 0.08,
                    }
                ],
            )
        ]
    )
