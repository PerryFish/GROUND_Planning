from setuptools import find_packages, setup

package_name = "ground_mapping_bridge"

setup(
    name=package_name,
    version="0.1.0",
    packages=find_packages(exclude=["test"]),
    data_files=[
        ("share/ament_index/resource_index/packages", [f"resource/{package_name}"]),
        (f"share/{package_name}", ["package.xml"]),
    ],
    install_requires=["setuptools"],
    zip_safe=True,
    maintainer="nuaa",
    maintainer_email="nuaa@example.com",
    description="Ground odometry and TF bridge for FAST-LIVO outputs.",
    license="Apache-2.0",
    entry_points={
        "console_scripts": [
            "ground_tf_bridge_node = ground_mapping_bridge.ground_tf_bridge_node:main",
        ],
    },
)
