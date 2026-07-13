from setuptools import find_packages, setup

package_name = "ground_3d_projection"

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
    description="Derived 2D OccupancyGrid projection from bimodal 3D map topics.",
    license="Apache-2.0",
    entry_points={
        "console_scripts": [
            "ground_3d_projection_node = ground_3d_projection.ground_3d_projection_node:main",
        ],
    },
)
