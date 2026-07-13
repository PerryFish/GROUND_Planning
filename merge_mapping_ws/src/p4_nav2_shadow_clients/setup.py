from setuptools import setup

package_name = "p4_nav2_shadow_clients"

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
    description="Readonly Nav2 shadow action clients and observers for P4 validation.",
    license="Apache-2.0",
    entry_points={
        "console_scripts": [
            "compute_path_to_pose_client_node = p4_nav2_shadow_clients.compute_path_to_pose_client_node:main",
            "navigate_to_pose_client_node = p4_nav2_shadow_clients.navigate_to_pose_client_node:main",
            "nav2_shadow_observer_node = p4_nav2_shadow_clients.nav2_shadow_observer_node:main",
        ],
    },
)
