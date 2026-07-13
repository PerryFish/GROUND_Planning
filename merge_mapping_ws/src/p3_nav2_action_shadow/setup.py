from setuptools import setup

package_name = "p3_nav2_action_shadow"

setup(
    name=package_name,
    version="0.0.1",
    packages=[package_name],
    data_files=[
        ("share/ament_index/resource_index/packages", ["resource/" + package_name]),
        ("share/" + package_name, ["package.xml"]),
    ],
    install_requires=["setuptools"],
    zip_safe=True,
    maintainer="nuaa",
    maintainer_email="nuaa@example.com",
    description="Readonly NavigateToPose shadow action server for P3 validation.",
    license="Apache-2.0",
    entry_points={
        "console_scripts": [
            "navigate_to_pose_shadow_server_node = p3_nav2_action_shadow.navigate_to_pose_shadow_server_node:main",
        ],
    },
)
